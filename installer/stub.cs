// Muninn Setup - unpacks the installer and the app files, then opens the installer window.
// Created by Joel Michael (jmguardianx@gmail.com)
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;

[assembly: AssemblyTitle("Muninn Setup")]
[assembly: AssemblyDescription("Installs Muninn - Fetch anything. Shrink everything.")]
[assembly: AssemblyCompany("Joel Michael")]
[assembly: AssemblyProduct("Muninn")]
[assembly: AssemblyCopyright("Joel Michael")]
[assembly: AssemblyVersion("2.2.0.0")]
[assembly: AssemblyFileVersion("2.2.0.0")]

static class MuninnSetup
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int MessageBoxW(IntPtr hWnd, string text, string caption, uint type);

    [STAThread]
    static int Main(string[] args)
    {
        try
        {
            Assembly me = Assembly.GetExecutingAssembly();
            string self = me.Location;
            bool uninstall = Path.GetFileName(self).IndexOf("uninstall", StringComparison.OrdinalIgnoreCase) >= 0;
            foreach (string a in args) if (a.Equals("/uninstall", StringComparison.OrdinalIgnoreCase)) uninstall = true;

            string work = Path.Combine(Path.GetTempPath(), "MuninnSetup_" + Guid.NewGuid().ToString("N").Substring(0, 8));
            Directory.CreateDirectory(work);
            foreach (string name in me.GetManifestResourceNames())
            {
                if (!name.StartsWith("payload/")) continue;
                string rel = name.Substring(8).Replace('/', Path.DirectorySeparatorChar);
                string file = Path.Combine(work, rel);
                string parent = Path.GetDirectoryName(file);
                if (!string.IsNullOrEmpty(parent) && !Directory.Exists(parent)) Directory.CreateDirectory(parent);
                using (Stream src = me.GetManifestResourceStream(name))
                using (FileStream dst = File.Create(file))
                {
                    byte[] buf = new byte[81920];
                    int n;
                    while ((n = src.Read(buf, 0, buf.Length)) > 0) dst.Write(buf, 0, n);
                }
            }

            string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe");
            if (!File.Exists(ps)) ps = "powershell.exe";
            string psArgs = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + Path.Combine(work, "installer.ps1") + "\""
                          + " -Payload \"" + work + "\" -SetupExe \"" + self + "\"" + (uninstall ? " -Uninstall" : "");
            ProcessStartInfo psi = new ProcessStartInfo(ps, psArgs);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WorkingDirectory = work;
            Process.Start(psi);
            return 0;
        }
        catch (Exception ex)
        {
            MessageBoxW(IntPtr.Zero, "Muninn Setup could not start:\n\n" + ex.Message, "Muninn Setup", 0x10);
            return 1;
        }
    }
}
