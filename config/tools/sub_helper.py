"""
sub_helper.py — Fast, keyless, zero-dependency subtitle search & download for mpv
Uses OpenSubtitles REST API (exact 64-bit file hash + smart title/episode fallback).
Requires only Python 3 standard library — ideal for portable / GitHub setups.

Usage:
  python sub_helper.py auto <video_path> [lang3]                    (Windows)
  python3 sub_helper.py auto <video_path> [lang3]                   (Linux)
  python sub_helper.py search <video_path> [lang3] [custom_query]
  python sub_helper.py download <index> <video_path>
"""
import gzip
import hashlib
import io
import json
import os
import re
import struct
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path
try:
    import requests
except ImportError:
    requests = None

USER_AGENT = "VLSub 0.10.2"
API_BASE = "https://rest.opensubtitles.org/search"
CINEMETA_BASE = "https://v3-cinemeta.strem.io/catalog"
STREMIO_OSV3_BASE = "https://opensubtitles-v3.strem.io/subtitles"
SUBDL_API_BASE = "https://api.subdl.com/api/v1/subtitles"
SUBDL_DL_BASE = "https://dl.subdl.com"

# ISO-639-2B (OpenSubtitles) -> ISO-639-1 uppercase (SubDL)
LANG3_TO_SUBDL = {
    "eng": "EN", "spa": "ES", "spl": "ES", "hin": "HI", "fre": "FR",
    "ger": "DE", "por": "PT", "pob": "BR_PT", "ita": "IT", "jpn": "JA",
    "kor": "KO", "chi": "ZH", "zht": "ZH_BG", "ara": "AR", "rus": "RU",
    "tur": "TR", "pol": "PL", "dut": "NL", "ind": "ID", "vie": "VI",
    "tha": "TH", "swe": "SV", "ukr": "UK", "rum": "RO", "cze": "CS",
    "gre": "EL", "heb": "HE", "hun": "HU", "fin": "FI", "nor": "NO",
    "dan": "DA", "ben": "BN", "tam": "TA", "tel": "TE", "urd": "UR",
    "may": "MS", "per": "FA",
}

# ISO-639-2 (OpenSubtitles 3-letter) -> standard ISO-639-1 / BCP-47 tag for saved subtitle filenames
LANG3_TO_ISO1 = {
    "eng": "en", "spa": "es", "spl": "es-419", "hin": "hi",
    "fre": "fr", "fra": "fr", "ger": "de", "deu": "de",
    "por": "pt", "pob": "pt-BR", "ita": "it", "jpn": "ja",
    "kor": "ko", "chi": "zh", "zho": "zh", "zht": "zh-TW",
    "ara": "ar", "rus": "ru", "tur": "tr", "pol": "pl",
    "dut": "nl", "nld": "nl", "ind": "id", "vie": "vi",
    "tha": "th", "swe": "sv", "ukr": "uk", "rum": "ro", "ron": "ro",
    "cze": "cs", "ces": "cs", "gre": "el", "ell": "el",
    "heb": "he", "hun": "hu", "fin": "fi", "nor": "no", "nob": "nb",
    "dan": "da", "ben": "bn", "tam": "ta", "tel": "te", "urd": "ur",
    "may": "ms", "msa": "ms", "per": "fa", "fas": "fa",
    "slo": "sk", "slk": "sk", "bul": "bg", "srp": "sr", "hrv": "hr",
    "slv": "sl", "mac": "mk", "mkd": "mk", "cat": "ca",
    "baq": "eu", "eus": "eu", "glg": "gl", "fil": "fil", "tgl": "tl",
}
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
    "en": "eng", "eng": "eng", "english": "eng",
    "es": "spa", "spa": "spa", "spanish": "spa", "es-es": "spa", "es-419": "spl", "es-la": "spl", "spl": "spl", "latino": "spl",
    "hi": "hin", "hin": "hin", "hindi": "hin",
    "fr": "fre", "fra": "fre", "fre": "fre", "french": "fre",
    "de": "ger", "deu": "ger", "ger": "ger", "german": "ger",
    "pt": "por", "por": "por", "portuguese": "por", "pt-br": "pob", "pob": "pob", "brazilian": "pob",
    "it": "ita", "ita": "ita", "italian": "ita",
    "ja": "jpn", "jp": "jpn", "jpn": "jpn", "japanese": "jpn",
    "ko": "kor", "kr": "kor", "kor": "kor", "korean": "kor",
    "zh": "chi", "zho": "chi", "chi": "chi", "chinese": "chi", "zh-cn": "chi", "zh-tw": "zht", "zht": "zht",
    "ar": "ara", "ara": "ara", "arabic": "ara",
    "ru": "rus", "rus": "rus", "russian": "rus",
    "tr": "tur", "tur": "tur", "turkish": "tur",
    "pl": "pol", "pol": "pol", "polish": "pol",
    "nl": "dut", "nld": "dut", "dut": "dut", "dutch": "dut",
    "id": "ind", "ind": "ind", "indonesian": "ind",
    "vi": "vie", "vie": "vie", "vietnamese": "vie",
    "th": "tha", "tha": "tha", "thai": "tha",
    "sv": "swe", "swe": "swe", "swedish": "swe",
    "uk": "ukr", "ukr": "ukr", "ukrainian": "ukr",
    "ro": "rum", "ron": "rum", "rum": "rum", "romanian": "rum",
    "cs": "cze", "ces": "cze", "cze": "cze", "czech": "cze",
    "el": "gre", "ell": "gre", "gre": "gre", "greek": "gre",
    "he": "heb", "heb": "heb", "hebrew": "heb",
    "hu": "hun", "hun": "hun", "hungarian": "hun",
    "fi": "fin", "fin": "fin", "finnish": "fin",
    "no": "nor", "nb": "nor", "nor": "nor", "norwegian": "nor",
    "da": "dan", "dan": "dan", "danish": "dan",
    "bn": "ben", "ben": "ben", "bengali": "ben",
    "ta": "tam", "tam": "tam", "tamil": "tam",
    "te": "tel", "tel": "tel", "telugu": "tel",
    "ur": "urd", "urd": "urd", "urdu": "urd",
    "ms": "may", "msa": "may", "may": "may", "malay": "may",
    "fa": "per", "fas": "per", "per": "per", "persian": "per", "farsi": "per",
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


def _is_retryable_http_error(exc: Exception) -> bool:
    if requests is not None:
        if isinstance(exc, requests.HTTPError) and exc.response is not None:
            return exc.response.status_code in (429, 500, 502, 503, 504)
        if isinstance(exc, (requests.Timeout, requests.ConnectionError)):
            return True
    if isinstance(exc, urllib.error.HTTPError):
        return exc.code in (429, 500, 502, 503, 504)
    if isinstance(exc, (urllib.error.URLError, TimeoutError)):
        return True
    return False


def http_get(url: str, timeout: int = 12, retries: int = 2) -> bytes:
    last_exc = None
    for attempt in range(retries + 1):
        try:
            if requests is not None:
                resp = requests.get(url, headers={"User-Agent": USER_AGENT}, timeout=timeout)
                resp.raise_for_status()
                return resp.content
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read()
        except Exception as exc:
            last_exc = exc
            if attempt < retries and _is_retryable_http_error(exc):
                time.sleep(0.8 * (attempt + 1))
                continue
            raise
    raise last_exc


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


GENERIC_FOLDERS = {
    "downloads", "videos", "desktop", "documents", "movies", "anime",
    "shows", "tv", "series", "media", "temp", "tmp", "home",
}


def format_http_error(exc: Exception) -> str:
    msg = str(exc)
    if requests is not None and isinstance(exc, requests.HTTPError) and exc.response is not None:
        code = exc.response.status_code
        if code == 429:
            return "OpenSubtitles rate limit (HTTP 429)"
        if code >= 500:
            return f"OpenSubtitles server error (HTTP {code})"
        return f"OpenSubtitles HTTP {code}"
    if isinstance(exc, urllib.error.HTTPError):
        if exc.code == 429:
            return "OpenSubtitles rate limit (HTTP 429)"
        if exc.code >= 500:
            return f"OpenSubtitles server error (HTTP {exc.code})"
        return f"OpenSubtitles HTTP {exc.code}"
    low = msg.lower()
    if "timed out" in low or "timeout" in low:
        return "OpenSubtitles timed out"
    if "name or service not known" in low or "getaddrinfo" in low or "temporary failure" in low:
        return "No internet connection (DNS failed)"
    return msg[:80] or "Network error"


def parse_media_name(filename: str, is_path: bool = True):
    """Extract clean query, optional year, season, episode, and release tokens."""
    stem = Path(filename).stem if is_path else filename.strip()
    raw_lower = stem.lower()

    # Release tags for scoring match quality
    tags = set()
    for t in ("2160p", "1080p", "720p", "bluray", "bdrip", "remux", "web-dl", "webdl",
              "webrip", "hdtv", "x265", "h265", "hevc", "x264", "h264", "imax"):
        if t in raw_lower:
            tags.add(t)

    # Strip bracketed group tags like [SubsPlease] or [YTS.MX]
    clean = re.sub(r"\[[^\]]*\]", " ", stem)
    # Strip leading/trailing website domain tags like "www.Site.to - "
    clean = re.sub(
        r"^(?:www\.)?[A-Za-z0-9-]+\.(?:com|net|org|to|cc|gg|bz|mx|tv|me|io|xyz|club|site|pro|hd)\b[\s\-–—_]*",
        "", clean, flags=re.IGNORECASE,
    )
    clean = re.sub(
        r"[\s\-–—_]+(?:www\.)?[A-Za-z0-9-]+\.(?:com|net|org|to|cc|gg|bz|mx|tv|me|io|xyz|club|site|pro|hd)$",
        "", clean, flags=re.IGNORECASE,
    )
    clean = re.sub(r"[._]+", " ", clean)
    clean = re.sub(r"\s+", " ", clean).strip()

    # Strip common streaming-site leading prefixes (word-bounded so real titles like "Watchmen" / "Free Guy" stay intact)
    clean = re.sub(
        r"^(?:(?:watch|stream|download)(?:\s+(?:free|online|full|hd|movies?|episodes?))*|"
        r"free\s+(?:watch|stream|download|online|movies?)|"
        r"full\s+movies?(?:\s+online)?)\b[\s:–—-]+",
        "", clean, flags=re.IGNORECASE,
    )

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

    # Year (1920..2035), including optional surrounding parentheses like "(2021)".
    # Pick the last plausible release year before any codec/quality marker that still
    # leaves a non-empty title prefix (so "Blade Runner 2049 2017", "1917 2019", and
    # "2001 A Space Odyssey 1968" keep the title numbers intact).
    q_match = re.search(
        r"\b(2160p|1080p|720p|480p|bluray|bdrip|brrip|webrip|web[\s-]?dl|hdtv|remux|"
        r"10bit|8bit|x264|x265|h[\s.]?264|h[\s.]?265|hevc|av1|ddp|aac|dts|truehd|atmos|hdr|dv)\b",
        clean, flags=re.IGNORECASE,
    )
    year_search_end = q_match.start() if q_match else len(clean)
    ym = None
    for cand in re.finditer(r"\(?\b((?:19|20)\d{2})\b\)?", clean[:year_search_end]):
        yr_num = int(cand.group(1))
        if 1920 <= yr_num <= 2035 and clean[:cand.start()].strip(" -_–—("):
            ym = cand
    if ym:
        year = ym.group(1)
        clean = clean[:ym.start()]

    # Cut off remaining codec/quality and streaming-site garbage
    clean = re.sub(
        r"\b(2160p|1080p|720p|480p|bluray|bdrip|brrip|webrip|web[\s-]?dl|hdtv|remux|"
        r"10bit|8bit|x264|x265|h[\s.]?264|h[\s.]?265|hevc|av1|ddp|aac|dts|truehd|atmos|hdr|dv|"
        r"full\s+movies?|movies?\s+online|watch\s+online|watch\s+free|online\s+free|free\s+online|"
        r"free\s+hd|full\s+hd|hd\s+online|online\s+hd|free\s+streaming|stream\s+online|free\s+download|"
        r"english\s+sub(?:titled|s)?|eng\s+sub(?:s)?|hindi\s+dubbed|dual\s+audio)\b.*$",
        "", clean, flags=re.IGNORECASE,
    )
    clean = re.sub(r"\([^)]*\)", " ", clean)
    clean = re.sub(r"\s+", " ", clean).strip(" -_–—")

    # Trim trailing standalone rip/streaming tags (loop so e.g. "... Online HD" strips both)
    while True:
        trimmed = re.sub(
            r"[\s\-–—]+\b(?:online|hd|fhd|uhd|cam|hdcam|hdts|telesync|dvdrip|dvdscr|screener)\b$",
            "", clean, flags=re.IGNORECASE,
        ).strip(" -_–—")
        if trimmed == clean or not trimmed:
            break
        clean = trimmed

    if not clean:
        clean = stem
    return clean, year, season, episode, tags


def search_stremio_osv3(title: str, year, season, episode, tags: set, lang3: str = "eng"):
    """Keyless JSON fallback via Cinemeta IMDb lookup + Stremio OpenSubtitles v3."""
    if not title:
        return [], False
    kind = "series" if (season is not None and episode is not None) else "movie"
    try:
        q = urllib.parse.quote(title)
        meta_raw = http_get(f"{CINEMETA_BASE}/{kind}/top/search={q}.json", timeout=8, retries=1)
        metas = json.loads(meta_raw.decode("utf-8", errors="replace")).get("metas") or []
    except Exception:
        return [], False

    imdb_id = None
    title_low = title.lower()
    for m in metas[:6]:
        if not isinstance(m, dict):
            continue
        mid = str(m.get("id") or "")
        if not mid.startswith("tt"):
            continue
        m_yr = str(m.get("releaseInfo") or "")
        m_name = str(m.get("name") or "").lower()
        if year and year in m_yr:
            imdb_id = mid
            break
        if m_name == title_low and not imdb_id:
            imdb_id = mid
    if not imdb_id:
        for m in metas[:3]:
            mid = str(m.get("id") or "") if isinstance(m, dict) else ""
            if mid.startswith("tt"):
                imdb_id = mid
                break
    if not imdb_id:
        return [], True

    sub_id = f"{imdb_id}:{season}:{episode}" if kind == "series" else imdb_id
    try:
        sub_raw = http_get(f"{STREMIO_OSV3_BASE}/{kind}/{sub_id}.json", timeout=10, retries=1)
        subs = json.loads(sub_raw.decode("utf-8", errors="replace")).get("subtitles") or []
    except Exception:
        return [], False

    ranked = []
    seen_urls = set()
    for it in subs:
        if not isinstance(it, dict):
            continue
        if str(it.get("lang") or "").lower() != lang3.lower():
            continue
        dl = it.get("url")
        if not dl or dl in seen_urls:
            continue
        seen_urls.add(dl)
        fname = str(it.get("subtitleFileName") or it.get("movieReleaseName") or f"{title}.srt")
        ext = Path(fname).suffix.lstrip(".").lower() or "srt"
        if ext not in ("srt", "ass", "ssa", "vtt", "sub"):
            ext = "srt"
        rel_lower = (fname + " " + str(it.get("movieReleaseName") or "")).lower()
        score = 50
        for t in tags:
            if t in rel_lower:
                score += 45
        if "hi" not in rel_lower and "sdh" not in rel_lower:
            score += 15
        display = fname if len(fname) <= 72 else fname[:69] + "..."
        ranked.append({
            "score": score,
            "hash_match": False,
            "downloads": 0,
            "format": ext,
            "filename": fname,
            "url": dl,
            "label": f"[OSv3] {display}",
        })
    ranked.sort(key=lambda x: x["score"], reverse=True)
    return ranked[:15], True


def search_subdl(title: str, year, season, episode, tags: set, lang3: str = "eng"):
    """Optional fallback via SubDL REST API when SUBDL_API_KEY env var is configured."""
    api_key = os.environ.get("SUBDL_API_KEY", "").strip()
    if not api_key or not title:
        return [], False
    params = {
        "api_key": api_key,
        "film_name": title,
        "languages": LANG3_TO_SUBDL.get(lang3, "EN"),
        "subs_per_page": "15",
    }
    if year and season is None and episode is None:
        params["year"] = str(year)
    if season is not None:
        params["season_number"] = str(season)
        params["type"] = "tv"
    if episode is not None:
        params["episode_number"] = str(episode)
    url = f"{SUBDL_API_BASE}?{urllib.parse.urlencode(params)}"
    try:
        raw = http_get(url, timeout=10, retries=1)
        data = json.loads(raw.decode("utf-8", errors="replace"))
        subs = data.get("subtitles") or []
    except Exception:
        return [], False

    ranked = []
    for it in subs:
        if not isinstance(it, dict):
            continue
        rel_url = str(it.get("url") or "")
        if not rel_url:
            continue
        dl = rel_url if rel_url.startswith("http") else (SUBDL_DL_BASE + rel_url)
        fname = str(it.get("release_name") or it.get("name") or f"{title}.srt")
        is_hi = bool(it.get("hi"))
        rel_lower = fname.lower()
        score = 40 + (0 if is_hi else 15)
        for t in tags:
            if t in rel_lower:
                score += 45
        hi_tag = " [HI]" if is_hi else ""
        display = fname if len(fname) <= 72 else fname[:69] + "..."
        ranked.append({
            "score": score,
            "hash_match": False,
            "downloads": 0,
            "format": "srt",
            "filename": fname,
            "url": dl,
            "label": f"[SubDL]{hi_tag} {display}",
        })
    ranked.sort(key=lambda x: x["score"], reverse=True)
    return ranked[:15], True


def search_opensubtitles(video_path: str, lang3: str = "eng", custom_query: str = None):
    vp = Path(video_path)
    results_map = {}
    any_success = False
    last_error = None

    def fetch_and_add(url: str, hash_matched: bool = False):
        nonlocal any_success, last_error
        try:
            raw = http_get(url)
            data = json.loads(raw.decode("utf-8", errors="replace"))
            any_success = True
            add_items(data, hash_matched=hash_matched)
        except Exception as exc:
            last_error = format_http_error(exc)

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

    def query_by_parsed(title, year, season, episode):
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
        fetch_and_add(f"{API_BASE}/" + "/".join(parts), hash_matched=False)

        # Retry without year if nothing found
        if not results_map and year:
            parts_no_yr = [p for p in parts if not p.startswith("query-")]
            parts_no_yr.append("query-" + urllib.parse.quote_plus(title.lower()))
            parts_no_yr.sort()
            fetch_and_add(f"{API_BASE}/" + "/".join(parts_no_yr), hash_matched=False)
        return q

    if custom_query and custom_query.strip():
        title, year, season, episode, tags = parse_media_name(custom_query.strip(), is_path=False)
        used_query = query_by_parsed(title, year, season, episode)
    else:
        # 1. Exact file hash search (best possible sync)
        if vp.exists():
            fhash, fsize = compute_os_hash(vp)
            if fhash and fsize:
                url = f"{API_BASE}/moviebytesize-{fsize}/moviehash-{fhash}/sublanguageid-{lang3}"
                fetch_and_add(url, hash_matched=True)

        # 2. Parsed title (+ season/episode) query search
        title, year, season, episode, tags = parse_media_name(vp.name, is_path=True)
        used_query = query_by_parsed(title, year, season, episode)

        # 3. Fallback to parent folder name if file search came up empty (e.g. "Movie (2016)/video.mp4")
        if not results_map and vp.parent and vp.parent.name:
            p_name = vp.parent.name
            if p_name.lower() not in GENERIC_FOLDERS and p_name.lower() != Path.home().name.lower():
                p_title, p_year, p_season, p_ep, p_tags = parse_media_name(p_name, is_path=False)
                if p_title and p_title.lower() != title.lower():
                    tags |= p_tags
                    year = year or p_year
                    query_by_parsed(p_title, p_year, p_season, p_ep)
                    if results_map:
                        used_query = f"{p_title} {p_year}".strip() if p_year else p_title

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

    # Secondary keyless fallback (Cinemeta + Stremio OpenSubtitles v3) when primary fails or is empty
    if not ranked:
        fb_items, fb_ok = search_stremio_osv3(title, year, season, episode, tags, lang3=lang3)
        if fb_ok:
            any_success = True
        if fb_items:
            ranked = fb_items

    # Optional tertiary fallback (SubDL) if user configured SUBDL_API_KEY
    if not ranked:
        sd_items, sd_ok = search_subdl(title, year, season, episode, tags, lang3=lang3)
        if sd_ok:
            any_success = True
        if sd_items:
            ranked = sd_items

    api_error = None if (ranked or any_success) else (last_error or "OpenSubtitles unreachable")
    return ranked[:15], used_query, api_error


def download_and_save(item: dict, video_path: str, lang3: str) -> str:
    raw = http_get(item["url"], timeout=15)
    ext = item.get("format", "srt") or "srt"
    # Handle .gz (OpenSubtitles REST), .zip (SubDL), or plain UTF-8 text (OSv3)
    if raw[:2] == b"\x1f\x8b":
        content = gzip.decompress(raw)
    elif raw[:4] == b"PK\x03\x04":
        content = b""
        with zipfile.ZipFile(io.BytesIO(raw)) as zf:
            sub_entries = [
                info for info in zf.infolist()
                if not info.is_dir() and Path(info.filename).suffix.lstrip(".").lower() in ("srt", "ass", "ssa", "vtt", "sub")
            ]
            if not sub_entries:
                raise RuntimeError("Subtitle archive contained no subtitle files")
            best = max(sub_entries, key=lambda info: info.file_size)
            ext = Path(best.filename).suffix.lstrip(".").lower() or ext
            content = zf.read(best)
    else:
        content = raw
    if not content or len(content) < 20:
        raise RuntimeError("Downloaded subtitle was empty")

    vp = Path(video_path)
    lang_code = LANG3_TO_ISO1.get((lang3 or "eng").lower(), (lang3 or "en")[:2].lower())
    out_name = f"{vp.stem}.{lang_code}.{ext}"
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


def _search_cache_path(video_path: str) -> Path:
    norm = os.path.normcase(os.path.normpath(str(video_path or "")))
    digest = hashlib.sha256(norm.encode("utf-8", errors="ignore")).hexdigest()[:16]
    return CACHE_DIR / f"search_{digest}.json"


def _prune_search_caches(max_files: int = 10):
    try:
        files = sorted(
            CACHE_DIR.glob("search_*.json"),
            key=lambda p: p.stat().st_mtime,
            reverse=True,
        )
        for old in files[max_files:]:
            try:
                old.unlink()
            except Exception:
                pass
    except Exception:
        pass


def _write_json_atomic(path: Path, payload: dict):
    tmp = path.with_name(f"{path.name}.{os.getpid()}.tmp")
    tmp.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp, path)


def cmd_search(video_path: str, lang_arg: str = "eng", custom_query: str = None):
    langs = resolve_langs(lang_arg)
    items, used_lang, used_query, api_error = [], langs[0], "", None
    for code in langs:
        items, q, err = search_opensubtitles(video_path, code, custom_query=custom_query)
        used_query = q or used_query
        api_error = err
        if items:
            used_lang = code
            api_error = None
            break
    if not items and api_error:
        emit({"ok": False, "error": api_error, "api_error": True, "query": used_query})
        return
    payload = {"video_path": video_path, "lang3": used_lang, "items": items}
    _write_json_atomic(_search_cache_path(video_path), payload)
    _prune_search_caches(10)
    try:
        _write_json_atomic(SEARCH_CACHE, payload)
    except Exception:
        pass
    emit({
        "ok": True,
        "lang": used_lang,
        "query": used_query,
        "count": len(items),
        "results": [{"index": i, "label": it["label"], "hash_match": it["hash_match"]} for i, it in enumerate(items)],
    })


def cmd_download(index: int, video_path: str):
    cache_file = _search_cache_path(video_path)
    if not cache_file.exists():
        cache_file = SEARCH_CACHE
    if not cache_file.exists():
        emit({"ok": False, "error": "Search expired; please search again"})
        return
    cached = json.loads(cache_file.read_text(encoding="utf-8"))
    items = cached.get("items", [])
    if index < 0 or index >= len(items):
        emit({"ok": False, "error": "Invalid selection"})
        return
    saved = download_and_save(items[index], video_path, cached.get("lang3", "eng"))
    emit({"ok": True, "path": saved, "name": Path(saved).name})


def cmd_auto(video_path: str, lang_arg: str = "eng"):
    langs = resolve_langs(lang_arg)
    items, used_lang, used_query, api_error = [], langs[0], "", None
    for code in langs:
        items, q, err = search_opensubtitles(video_path, code)
        used_query = q or used_query
        api_error = err
        if items:
            used_lang = code
            api_error = None
            break
    if not items:
        if api_error:
            emit({"ok": False, "error": api_error, "api_error": True, "query": used_query})
        else:
            emit({"ok": False, "error": f'No subtitles found for "{used_query}"', "query": used_query})
        return
    last_err = "Download failed"
    for it in items[:4]:
        try:
            saved = download_and_save(it, video_path, used_lang)
            emit({
                "ok": True,
                "lang": used_lang,
                "query": used_query,
                "path": saved,
                "name": Path(saved).name,
                "hash_match": it["hash_match"],
                "source_name": it["filename"],
            })
            return
        except Exception as e:
            last_err = str(e)
    emit({"ok": False, "error": last_err, "query": used_query})


if __name__ == "__main__":
    try:
        if len(sys.argv) < 3:
            emit({"ok": False, "error": "Invalid arguments"})
            sys.exit(1)
        action = sys.argv[1]
        if action == "search":
            cmd_search(
                sys.argv[2],
                sys.argv[3] if len(sys.argv) > 3 else "eng",
                sys.argv[4] if len(sys.argv) > 4 else None,
            )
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
