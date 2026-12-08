using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Text;

class MpvLauncher
{
    const string PipeName = "mpv-single";

    [DllImport("user32.dll")]
    static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    static extern bool IsIconic(IntPtr hWnd);

    const int SW_RESTORE = 9;

    static string JsonEscape(string s)
    {
        var sb = new StringBuilder(s.Length + 8);
        sb.Append('"');
        foreach (char c in s)
        {
            switch (c)
            {
                case '\\': sb.Append("\\\\"); break;
                case '"':  sb.Append("\\\""); break;
                case '\b': sb.Append("\\b");  break;
                case '\f': sb.Append("\\f");  break;
                case '\n': sb.Append("\\n");  break;
                case '\r': sb.Append("\\r");  break;
                case '\t': sb.Append("\\t");  break;
                default:
                    if (c < 0x20) sb.AppendFormat("\\u{0:x4}", (int)c);
                    else sb.Append(c);
                    break;
            }
        }
        sb.Append('"');
        return sb.ToString();
    }

    static bool TrySendToExisting(List<string> files)
    {
        try
        {
            using (var client = new NamedPipeClientStream(".", PipeName, PipeDirection.Out))
            {
                client.Connect(150);
                using (var writer = new StreamWriter(client, new UTF8Encoding(false)))
                {
                    writer.AutoFlush = true;
                    writer.WriteLine("{\"command\":[\"set_property\",\"window-minimized\",false]}");
                    for (int i = 0; i < files.Count; i++)
                    {
                        string mode = (i == 0) ? "replace" : "append";
                        writer.WriteLine("{\"command\":[\"loadfile\"," + JsonEscape(files[i]) + ",\"" + mode + "\"]}");
                    }
                    if (files.Count > 0)
                    {
                        writer.WriteLine("{\"command\":[\"set_property\",\"pause\",false]}");
                    }
                }
            }
            BringExistingToFront();
            return true;
        }
        catch
        {
            return false;
        }
    }

    static void BringExistingToFront()
    {
        try
        {
            foreach (var p in Process.GetProcessesByName("mpv"))
            {
                if (p.MainWindowHandle != IntPtr.Zero)
                {
                    if (IsIconic(p.MainWindowHandle))
                        ShowWindow(p.MainWindowHandle, SW_RESTORE);
                    SetForegroundWindow(p.MainWindowHandle);
                    break;
                }
            }
        }
        catch { }
    }

    static string QuoteArg(string a)
    {
        if (string.IsNullOrEmpty(a)) return "\"\"";
        if (a.IndexOfAny(new[] { ' ', '\t', '"' }) < 0) return a;
        return "\"" + a.Replace("\"", "\\\"") + "\"";
    }

    [STAThread]
    static void Main(string[] args)
    {
        string baseDir = AppDomain.CurrentDomain.BaseDirectory;
        string mpvExe = Path.Combine(baseDir, "mpv.exe");
        if (!File.Exists(mpvExe)) return;

        bool forceNew = false;
        bool afterDoubleDash = false;
        var files = new List<string>();
        var passthrough = new List<string>();

        foreach (var arg in args)
        {
            if (!afterDoubleDash && arg == "--new-window")
            {
                forceNew = true;
                continue;
            }
            passthrough.Add(arg);
            if (!afterDoubleDash && arg == "--")
            {
                afterDoubleDash = true;
                continue;
            }
            if (afterDoubleDash || !arg.StartsWith("-"))
            {
                files.Add(arg);
            }
        }

        // Only reuse existing instance when launching files or opening app with no special CLI flags
        bool hasCliFlags = false;
        foreach (var a in passthrough)
        {
            if (a == "--") break;
            if (a.StartsWith("-")) { hasCliFlags = true; break; }
        }

        if (!forceNew && !hasCliFlags && TrySendToExisting(files))
        {
            return;
        }

        var psi = new ProcessStartInfo
        {
            FileName = mpvExe,
            Arguments = string.Join(" ", passthrough.ConvertAll(QuoteArg).ToArray()),
            UseShellExecute = false,
            WorkingDirectory = Environment.CurrentDirectory
        };
        Process.Start(psi);
    }
}
