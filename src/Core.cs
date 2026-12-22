using System;
using System.Collections.Concurrent;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace Muninn
{
    public class Job : INotifyPropertyChanged
    {
        public event PropertyChangedEventHandler PropertyChanged;
        private void Notify(string p) { var h = PropertyChanged; if (h != null) h(this, new PropertyChangedEventArgs(p)); }

        private string _title = "";
        private string _status = "Queued";
        private string _progress = "";

        public string Url { get; set; }
        public string Quality { get; set; }
        public string OutDir { get; set; }
        public string[] Args { get; set; }
        public double[] SectionLengths { get; set; }
        public string OutputFile { get; set; }
        public string ListFile { get; set; }
        public bool AudioOnly { get; set; }
        public int VideoKbps { get; set; }
        public int AudioKbps { get; set; }
        public int Retries { get; set; }
        public string Kind { get; set; }
        public double Duration { get; set; }
        public string SourceFile { get; set; }
        public double SourceSize { get; set; }

        public string Title    { get { return _title; }    set { _title = value;    Notify("Title"); } }
        public string Status   { get { return _status; }   set { _status = value;   Notify("Status"); } }
        public string Progress { get { return _progress; } set { _progress = value; Notify("Progress"); } }
    }

    public class CmpFile : INotifyPropertyChanged
    {
        public event PropertyChangedEventHandler PropertyChanged;
        private string _info = "";
        public string Path { get; set; }
        public string Name { get; set; }
        public string Info { get { return _info; } set { _info = value; var h = PropertyChanged; if (h != null) h(this, new PropertyChangedEventArgs("Info")); } }
        public double Duration { get; set; }
        public int Height { get; set; }
        public double Fps { get; set; }
        public double Size { get; set; }
        public string AudioCodec { get; set; }
    }

    public class SiteTile
    {
        public string Name { get; set; }
        public string Caption { get; set; }
        public object Icon { get; set; }
        public object Color { get; set; }
    }

    public class Runner
    {
        public ConcurrentQueue<string> Lines = new ConcurrentQueue<string>();
        private Process _proc;
        private readonly object _lock = new object();
        private volatile bool _done;
        private int _killed;
        private int _exitCode = -1;

        public bool Done { get { return _done; } }
        public int ExitCode { get { return _exitCode; } }

        public void Start(string exe, string[] args, string workDir, string pathPrefix)
        {
            var psi = new ProcessStartInfo(exe, JoinArgs(args));
            psi.UseShellExecute = false;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError = true;
            psi.CreateNoWindow = true;
            psi.StandardOutputEncoding = Encoding.UTF8;
            psi.StandardErrorEncoding = Encoding.UTF8;
            psi.WorkingDirectory = workDir;
            psi.EnvironmentVariables["PYTHONIOENCODING"] = "utf-8";
            psi.EnvironmentVariables["PYTHONUTF8"] = "1";
            string oldPath = psi.EnvironmentVariables["PATH"];
            psi.EnvironmentVariables["PATH"] = pathPrefix + ";" + (oldPath ?? "");

            var p = new Process();
            p.StartInfo = psi;
            p.OutputDataReceived += (s, e) => { if (e.Data != null) Lines.Enqueue(e.Data); };
            p.ErrorDataReceived  += (s, e) => { if (e.Data != null) Lines.Enqueue(e.Data); };
            p.Start();
            try { p.PriorityClass = ProcessPriorityClass.BelowNormal; } catch { }
            p.BeginOutputReadLine();
            p.BeginErrorReadLine();

            lock (_lock) { _proc = p; }

            var t = new Thread(() =>
            {
                try
                {
                    p.WaitForExit();
                    _exitCode = p.ExitCode;
                }
                catch
                {
                    _exitCode = -1;
                }
                finally
                {
                    lock (_lock) { _proc = null; }
                    try { p.Dispose(); } catch { }
                    _done = true;
                }
            });
            t.IsBackground = true;
            t.Start();
        }

        public void Kill()
        {
            if (Interlocked.Exchange(ref _killed, 1) != 0) return;
            int pid = -1;
            lock (_lock)
            {
                try
                {
                    if (_proc == null || _proc.HasExited) return;
                    pid = _proc.Id;
                }
                catch { return; }
            }
            if (pid <= 0) return;
            try
            {
                var psi = new ProcessStartInfo("taskkill", "/T /F /PID " + pid);
                psi.CreateNoWindow = true;
                psi.UseShellExecute = false;
                using (var tk = Process.Start(psi))
                {
                    if (tk != null) tk.WaitForExit(3000);
                }
            }
            catch { }
        }

        public static string Quote(string a)
        {
            if (a == null) a = "";
            if (a.Length > 0 && a.IndexOfAny(new char[] { ' ', '\t', '"' }) < 0) return a;
            var sb = new StringBuilder("\"");
            int bs = 0;
            foreach (char c in a)
            {
                if (c == '\\') { bs++; continue; }
                if (c == '"') { sb.Append('\\', bs * 2 + 1); sb.Append('"'); bs = 0; continue; }
                sb.Append('\\', bs); bs = 0; sb.Append(c);
            }
            sb.Append('\\', bs * 2);
            sb.Append('"');
            return sb.ToString();
        }

        public static string JoinArgs(string[] args)
        {
            if (args == null) return "";
            var parts = new string[args.Length];
            for (int i = 0; i < args.Length; i++) parts[i] = Quote(args[i]);
            return string.Join(" ", parts);
        }

        public static string Capture(string exe, string args, int timeoutMs)
        {
            try
            {
                var psi = new ProcessStartInfo(exe, args);
                psi.UseShellExecute = false;
                psi.RedirectStandardOutput = true;
                psi.RedirectStandardError = true;
                psi.CreateNoWindow = true;
                using (var p = Process.Start(psi))
                {
                    try { p.PriorityClass = ProcessPriorityClass.BelowNormal; } catch { }
                    var o = p.StandardOutput.ReadToEndAsync();
                    var e = p.StandardError.ReadToEndAsync();
                    if (!p.WaitForExit(timeoutMs)) { try { p.Kill(); } catch { } return null; }
                    return o.Result + e.Result;
                }
            }
            catch { return null; }
        }
    }

    public static class Native
    {
        [DllImport("kernel32.dll")] private static extern IntPtr GetConsoleWindow();
        [DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
        [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
        public static void SetDarkTitle(IntPtr hwnd, bool dark)
        {
            try { int v = dark ? 1 : 0; if (DwmSetWindowAttribute(hwnd, 20, ref v, 4) != 0) DwmSetWindowAttribute(hwnd, 19, ref v, 4); } catch { }
        }
        [DllImport("shell32.dll")] private static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string appId);
        public static void SetAppId(string id) { try { SetCurrentProcessExplicitAppUserModelID(id); } catch { } }
        public static void HideConsole()
        {
            try { IntPtr h = GetConsoleWindow(); if (h != IntPtr.Zero) ShowWindow(h, 0); } catch { }
        }
    }
}
