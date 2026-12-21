"""
sub_helper.py — Fast, keyless, zero-dependency subtitle search & download for mpv
Uses OpenSubtitles REST API (exact 64-bit file hash + smart title/episode fallback).
Requires only Python 3 standard library — ideal for portable / GitHub setups.

Usage:
  python sub_helper.py auto <video_path> [lang3]       (Windows)
  python3 sub_helper.py auto <video_path> [lang3]      (Linux)
  python sub_helper.py search <video_path> [lang3]
  python sub_helper.py download <index> <video_path>
"""
import gzip
import json
import os
import re
import struct
import sys
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path
try:
    import requests
except ImportError:
    requests = None

USER_AGENT = "VLSub 0.10.2"
API_BASE = "https://rest.opensubtitles.org/search"
CACHE_DIR = Path(tempfile.gettempdir()) / "mpv_sub_helper"
CACHE_DIR.mkdir(parents=True, exist_ok=True)
SEARCH_CACHE = CACHE_DIR / "last_search.json"
if sys.platform == "win32":
    FALLBACK_SUB_DIR = Path(os.environ.get("APPDATA", "")) / "mpv" / "subtitles"
else:
    _XDG_CONFIG = os.environ.get("XDG_CONFIG_HOME")
    _CONFIG_ROOT = Path(_XDG_CONFIG) if _XDG_CONFIG else (Path.home() / ".config")
    FALLBACK_SUB_DIR = _CONFIG_ROOT / "mpv" / "subtitles"

# Map ISO-639-1 / ISO-639-2T / regional codes -> OpenSubtitles sublanguageid (ISO-639-2B)
LANG_MAP = {
    "en": "eng", "eng": "eng",
    "es": "spa", "spa": "spa", "es-es": "spa", "es-419": "spl", "es-la": "spl", "spl": "spl",
    "hi": "hin", "hin": "hin",
    "fr": "fre", "fra": "fre", "fre": "fre",
    "de": "ger", "deu": "ger", "ger": "ger",
    "pt": "por", "por": "por", "pt-br": "pob", "pob": "pob",
    "it": "ita", "ita": "ita",
    "ja": "jpn", "jp": "jpn", "jpn": "jpn",
    "ko": "kor", "kr": "kor", "kor": "kor",
    "zh": "chi", "zho": "chi", "chi": "chi", "zh-cn": "chi", "zh-tw": "zht", "zht": "zht",
    "ar": "ara", "ara": "ara",
    "ru": "rus", "rus": "rus",
    "tr": "tur", "tur": "tur",
    "pl": "pol", "pol": "pol",
    "nl": "dut", "nld": "dut", "dut": "dut",
    "id": "ind", "ind": "ind",
    "vi": "vie", "vie": "vie",
    "th": "tha", "tha": "tha",
    "sv": "swe", "swe": "swe",
    "uk": "ukr", "ukr": "ukr",
    "ro": "rum", "ron": "rum", "rum": "rum",
    "cs": "cze", "ces": "cze", "cze": "cze",
    "el": "gre", "ell": "gre", "gre": "gre",
    "he": "heb", "heb": "heb",
    "hu": "hun", "hun": "hun",
    "fi": "fin", "fin": "fin",
    "no": "nor", "nb": "nor", "nor": "nor",
    "da": "dan", "dan": "dan",
    "bn": "ben", "ben": "ben",
    "ta": "tam", "tam": "tam",
    "te": "tel", "tel": "tel",
    "ur": "urd", "urd": "urd",
    "ms": "may", "msa": "may", "may": "may",
    "fa": "per", "fas": "per", "per": "per",
}


def resolve_langs(lang_arg: str):
    """Turn a comma-separated slang string (e.g. 'spa,es,eng') into unique OpenSubtitles IDs."""
    out = []
    for raw in (lang_arg or "eng").split(","):
        k = raw.strip().lower().replace("_", "-")
        if not k:
            continue
        code = LANG_MAP.get(k) or LANG_MAP.get(k.split("-")[0]) or (k if len(k) == 3 else None)
        if code and code not in out:
            out.append(code)
    return out or ["eng"]


def emit(obj):
    print(json.dumps(obj, ensure_ascii=False))


def http_get(url: str, timeout: int = 12) -> bytes:
    if requests is not None:
        resp = requests.get(url, headers={"User-Agent": USER_AGENT}, timeout=timeout)
        resp.raise_for_status()
        return resp.content
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def compute_os_hash(filepath: Path):
    """Standard OpenSubtitles 64-bit file hash (first + last 64KB + filesize)."""
    try:
        filesize = filepath.stat().st_size
        if filesize < 65536 * 2:
            return None, filesize
        fmt = "<q"
        bytesize = struct.calcsize(fmt)
        h = filesize
        with filepath.open("rb") as f:
            for _ in range(65536 // bytesize):
                (val,) = struct.unpack(fmt, f.read(bytesize))
                h = (h + val) & 0xFFFFFFFFFFFFFFFF
            f.seek(max(0, filesize - 65536), os.SEEK_SET)
            for _ in range(65536 // bytesize):
                (val,) = struct.unpack(fmt, f.read(bytesize))
                h = (h + val) & 0xFFFFFFFFFFFFFFFF
        return f"{h:016x}", filesize
    except Exception:
        return None, None


def parse_media_name(filename: str):
    """Extract clean query, optional year, season, episode, and release tokens."""
    stem = Path(filename).stem
    raw_lower = stem.lower()

    # Release tags for scoring match quality
    tags = set()
    for t in ("2160p", "1080p", "720p", "bluray", "bdrip", "remux", "web-dl", "webdl",
              "webrip", "hdtv", "x265", "h265", "hevc", "x264", "h264", "imax"):
        if t in raw_lower:
            tags.add(t)

    # Strip bracketed group tags like [SubsPlease] or [YTS.MX]
    clean = re.sub(r"\[[^\]]*\]", " ", stem)
    clean = re.sub(r"[._]+", " ", clean)

    season, episode, year = None, None, None

    # S01E04 pattern
    m = re.search(r"\bS(\d{1,2})[\s._-]*E(\d{1,3})\b", clean, re.IGNORECASE)
    if m:
        season, episode = int(m.group(1)), int(m.group(2))
        clean = clean[:m.start()]
    else:
        # 1x04 pattern
        m = re.search(r"\b(\d{1,2})x(\d{1,3})\b", clean, re.IGNORECASE)
        if m:
            season, episode = int(m.group(1)), int(m.group(2))
            clean = clean[:m.start()]
        else:
            # Anime " - 04" pattern
            m = re.search(r"\s+-\s+(\d{1,3})(?:\s|$|\()", clean)
            if m:
                episode = int(m.group(1))
                clean = clean[:m.start()]

    # Year (1920..2039)
    ym = re.search(r"\b((?:19|20)\d{2})\b", clean)
    if ym:
        year = ym.group(1)
        clean = clean[:ym.start()]

    # Cut off remaining codec/quality garbage
    clean = re.sub(
        r"\b(2160p|1080p|720p|480p|bluray|bdrip|brrip|webrip|web[\s-]?dl|hdtv|remux|"
        r"10bit|8bit|x264|x265|h[\s.]?264|h[\s.]?265|hevc|av1|ddp|aac|dts|truehd|atmos|hdr|dv)\b.*$",
        "", clean, flags=re.IGNORECASE
    )
    clean = re.sub(r"\([^)]*\)", " ", clean)
    clean = re.sub(r"\s+", " ", clean).strip(" -_")
    if not clean:
        clean = stem
    return clean, year, season, episode, tags


def search_opensubtitles(video_path: str, lang3: str = "eng"):
    vp = Path(video_path)
    results_map = {}

    def add_items(raw_items, hash_matched=False):
        if not isinstance(raw_items, list):
            return
        for it in raw_items:
            if not isinstance(it, dict):
                continue
            dl = it.get("SubDownloadLink")
            sid = str(it.get("IDSubtitleFile") or dl or "")
            if not dl or not sid:
                continue
            fmt = str(it.get("SubFormat") or "srt").lower()
            if fmt not in ("srt", "ass", "ssa", "vtt", "sub"):
                continue
            if sid not in results_map:
                it["_hash_match"] = hash_matched
                results_map[sid] = it
            elif hash_matched:
                results_map[sid]["_hash_match"] = True

    # 1. Exact file hash search (best possible sync)
    if vp.exists():
        fhash, fsize = compute_os_hash(vp)
        if fhash and fsize:
            try:
                url = f"{API_BASE}/moviebytesize-{fsize}/moviehash-{fhash}/sublanguageid-{lang3}"
                add_items(json.loads(http_get(url).decode("utf-8", errors="replace")), hash_matched=True)
            except Exception:
                pass

    # 2. Parsed title (+ season/episode) query search
    title, year, season, episode, tags = parse_media_name(vp.name)
    parts = []
    if episode is not None:
        parts.append(f"episode-{episode}")
    q = title
    if year and season is None and episode is None:
        q = f"{title} {year}"
    parts.append("query-" + urllib.parse.quote_plus(q.lower()))
    if season is not None:
        parts.append(f"season-{season}")
    parts.append(f"sublanguageid-{lang3}")
    # OpenSubtitles REST expects path segments sorted alphabetically
    parts.sort()
    try:
        url = f"{API_BASE}/" + "/".join(parts)
        add_items(json.loads(http_get(url).decode("utf-8", errors="replace")), hash_matched=False)
    except Exception:
        pass

    # Retry without year if nothing found
    if not results_map and year:
        try:
            url = f"{API_BASE}/query-{urllib.parse.quote_plus(title.lower())}/sublanguageid-{lang3}"
            add_items(json.loads(http_get(url).decode("utf-8", errors="replace")), hash_matched=False)
        except Exception:
            pass

    # Score & rank
    ranked = []
    for it in results_map.values():
        fname = str(it.get("SubFileName") or it.get("MovieReleaseName") or "Subtitle.srt")
        rel = str(it.get("MovieReleaseName") or fname)
        rel_lower = (fname + " " + rel).lower()
        dls = int(str(it.get("SubDownloadsCnt") or "0").replace(",", "") or 0)
        is_hi = str(it.get("SubHearingImpaired") or "0") == "1"
        is_hash = bool(it.get("_hash_match"))

        score = 0
        if is_hash:
            score += 1000
        if year and str(it.get("MovieYear") or "") == year:
            score += 120
        for t in tags:
            if t in rel_lower:
                score += 45
        if not is_hi:
            score += 20
        # Popularity tiebreaker (log-like capped bonus)
        score += min(100, dls // 1000)

        badge = "★ Exact Sync" if is_hash else f"{dls:,} dls"
        hi_tag = " [HI]" if is_hi else ""
        display = fname if len(fname) <= 72 else fname[:69] + "..."
        ranked.append({
            "score": score,
            "hash_match": is_hash,
            "downloads": dls,
            "format": str(it.get("SubFormat") or "srt").lower(),
            "filename": fname,
            "url": it.get("SubDownloadLink"),
            "label": f"[{badge}]{hi_tag} {display}",
        })

    ranked.sort(key=lambda x: (x["score"], x["downloads"]), reverse=True)
    return ranked[:15]


def download_and_save(item: dict, video_path: str, lang3: str) -> str:
    raw = http_get(item["url"], timeout=15)
    # OpenSubtitles links are .gz compressed
    if raw[:2] == b"\x1f\x8b":
        content = gzip.decompress(raw)
    else:
        content = raw
    if not content or len(content) < 20:
        raise RuntimeError("Downloaded subtitle was empty")

    vp = Path(video_path)
    ext = item.get("format", "srt") or "srt"
    lang2 = lang3[:2]
    out_name = f"{vp.stem}.{lang2}.{ext}"
    target = vp.parent / out_name
    try:
        if vp.parent.exists():
            target.write_bytes(content)
            return str(target)
    except Exception:
        pass
    FALLBACK_SUB_DIR.mkdir(parents=True, exist_ok=True)
    fallback = FALLBACK_SUB_DIR / out_name
    fallback.write_bytes(content)
    return str(fallback)


def cmd_search(video_path: str, lang_arg: str = "eng"):
    langs = resolve_langs(lang_arg)
    items, used_lang = [], langs[0]
    for code in langs:
        items = search_opensubtitles(video_path, code)
        if items:
            used_lang = code
            break
    SEARCH_CACHE.write_text(
        json.dumps({"video_path": video_path, "lang3": used_lang, "items": items}, ensure_ascii=False),
        encoding="utf-8",
    )
    emit({
        "ok": True,
        "lang": used_lang,
        "count": len(items),
        "results": [{"index": i, "label": it["label"], "hash_match": it["hash_match"]} for i, it in enumerate(items)],
    })


def cmd_download(index: int, video_path: str):
    if not SEARCH_CACHE.exists():
        emit({"ok": False, "error": "Search expired; please search again"})
        return
    cached = json.loads(SEARCH_CACHE.read_text(encoding="utf-8"))
    items = cached.get("items", [])
    if index < 0 or index >= len(items):
        emit({"ok": False, "error": "Invalid selection"})
        return
    saved = download_and_save(items[index], video_path, cached.get("lang3", "eng"))
    emit({"ok": True, "path": saved, "name": Path(saved).name})


def cmd_auto(video_path: str, lang_arg: str = "eng"):
    langs = resolve_langs(lang_arg)
    items, used_lang = [], langs[0]
    for code in langs:
        items = search_opensubtitles(video_path, code)
        if items:
            used_lang = code
            break
    if not items:
        emit({"ok": False, "error": "No matching subtitles found"})
        return
    last_err = "Download failed"
    for it in items[:4]:
        try:
            saved = download_and_save(it, video_path, used_lang)
            emit({
                "ok": True,
                "lang": used_lang,
                "path": saved,
                "name": Path(saved).name,
                "hash_match": it["hash_match"],
                "source_name": it["filename"],
            })
            return
        except Exception as e:
            last_err = str(e)
    emit({"ok": False, "error": last_err})


if __name__ == "__main__":
    try:
        if len(sys.argv) < 3:
            emit({"ok": False, "error": "Invalid arguments"})
            sys.exit(1)
        action = sys.argv[1]
        if action == "search":
            cmd_search(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "eng")
        elif action == "auto":
            cmd_auto(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "eng")
        elif action == "download":
            cmd_download(int(sys.argv[2]), sys.argv[3])
        else:
            emit({"ok": False, "error": f"Unknown action: {action}"})
            sys.exit(1)
    except Exception as e:
        emit({"ok": False, "error": str(e)})
        sys.exit(0)
