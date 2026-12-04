// What PlayLift Setup does, without any user interface:
//   1. download PlayLift from this release and check it against the release's SHA256SUMS.txt;
//   2. optionally download the official Veyra 2.2.3 package for the GPU vendor (pinned URL and
//      SHA-256) and take only its GPU component folders (runtime, runtime_local);
//   3. unpack into the install folder, add shortcuts and an Apps & features entry.
// PlayLift's engine is Veyra 2.2.3, so the GPU components come from that exact release.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Win32;

namespace PlayLiftSetup
{
    sealed class GpuPackage
    {
        public string Vendor;
        public string Label;
        public string Url;
        public string Sha256;
        public long Bytes;
    }

    static class Release
    {
        public const string Repo = "imfeys/playlift-ps5-upscaler";
        public const string AppName = "PlayLift";
        public const string ExeName = "PlayLift.exe";
        public const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\PlayLift";

        public static string Version
        {
            get
            {
                var v = Assembly.GetExecutingAssembly().GetName().Version;
                return v.Major + "." + v.Minor + "." + v.Build;
            }
        }
        public static string AppZip => "PlayLift-" + Version + "-win64.zip";
        public static string BaseUrl => "https://github.com/" + Repo + "/releases/download/playlift-v" + Version + "/";

        // The official Veyra release PlayLift's engine matches, with the checksums from
        // its SHA256SUMS.txt (Likely7/Veyra-NRVideo, v2.2.3).
        public static readonly GpuPackage Nvidia = new GpuPackage
        {
            Vendor = "NVIDIA",
            Label = "NVIDIA GeForce (RTX / GTX)",
            Url = "https://github.com/Likely7/Veyra-NRVideo/releases/download/v2.2.3/Veyra-2.2.3-NVIDIA-win64-portable.zip",
            Sha256 = "b002e3d9379bad47551c904dc43b86facf6b4a1759aacff577c7f3fd634c93e2",
            Bytes = 755023446,
        };
        public static readonly GpuPackage Amd = new GpuPackage
        {
            Vendor = "AMD",
            Label = "AMD Radeon or Intel Arc",
            Url = "https://github.com/Likely7/Veyra-NRVideo/releases/download/v2.2.3/Veyra-2.2.3-AMD-win64-portable.zip",
            Sha256 = "5b8e80c5f19fbb062b40a4bb8b602c9f726218b663e2533b4df4a1e3085e545f",
            Bytes = 956930963,
        };

        public static string DefaultFolder =>
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", AppName);
    }

    sealed class InstallOptions
    {
        public string Folder;
        public GpuPackage Gpu;          // null: keep what is there / skip
        public bool DesktopShortcut;
    }

    struct Step
    {
        public string Text;
        public double Fraction;         // 0..1 of the whole install
        public Step(string text, double fraction) { Text = text; Fraction = fraction; }
    }

    static class Installer
    {
        static readonly HttpClient Http = CreateClient();

        static HttpClient CreateClient()
        {
            ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072 | (SecurityProtocolType)12288; // TLS 1.2 | 1.3
            var client = new HttpClient(new HttpClientHandler { AllowAutoRedirect = true }) { Timeout = Timeout.InfiniteTimeSpan };
            client.DefaultRequestHeaders.UserAgent.ParseAdd("PlayLift-Setup/" + Release.Version);
            return client;
        }

        public static string DetectVendor()
        {
            try
            {
                using (var searcher = new System.Management.ManagementObjectSearcher("SELECT Name FROM Win32_VideoController"))
                {
                    var names = searcher.Get().Cast<System.Management.ManagementObject>()
                        .Select(o => (o["Name"] as string) ?? "").ToList();
                    if (names.Any(n => n.IndexOf("NVIDIA", StringComparison.OrdinalIgnoreCase) >= 0)) return "NVIDIA";
                    if (names.Any(n => n.IndexOf("AMD", StringComparison.OrdinalIgnoreCase) >= 0
                                    || n.IndexOf("Radeon", StringComparison.OrdinalIgnoreCase) >= 0
                                    || n.IndexOf("Intel", StringComparison.OrdinalIgnoreCase) >= 0)) return "AMD";
                }
            }
            catch { }
            return "NVIDIA";
        }

        public static bool HasGpuComponents(string folder) =>
            Directory.Exists(Path.Combine(folder, "runtime")) &&
            Directory.EnumerateFiles(Path.Combine(folder, "runtime"), "*", SearchOption.AllDirectories).Any();

        public static bool PlayLiftRunning() => Process.GetProcessesByName("PlayLift").Length > 0;

        public static async Task Install(InstallOptions o, IProgress<Step> progress, CancellationToken ct)
        {
            var temp = Path.Combine(Path.GetTempPath(), "PlayLiftSetup");
            Directory.CreateDirectory(temp);
            Directory.CreateDirectory(o.Folder);

            // --- downloads ---------------------------------------------------------------
            double appEnd = o.Gpu == null ? 0.7 : 0.15, gpuEnd = 0.75;
            progress.Report(new Step("Checking the PlayLift release…", 0));
            var sums = await Http.GetStringAsync(Release.BaseUrl + "SHA256SUMS.txt");
            var appHash = ParseSums(sums, Release.AppZip)
                ?? throw new InvalidOperationException("The release has no checksum for " + Release.AppZip + ".");
            var appZip = await Download(Release.BaseUrl + Release.AppZip, Path.Combine(temp, Release.AppZip), appHash, 0,
                "Downloading PlayLift", progress, 0, appEnd, ct);

            string gpuZip = null;
            if (o.Gpu != null)
            {
                gpuZip = await Download(o.Gpu.Url, Path.Combine(temp, Path.GetFileName(new Uri(o.Gpu.Url).LocalPath)), o.Gpu.Sha256,
                    o.Gpu.Bytes, "Downloading " + o.Gpu.Vendor + " GPU components (official Veyra 2.2.3)", progress, appEnd, gpuEnd, ct);
            }

            // --- unpack --------------------------------------------------------------------
            double unpackStart = o.Gpu == null ? appEnd : gpuEnd;
            progress.Report(new Step("Installing PlayLift…", unpackStart));
            // Old interface files would linger next to the new ones; start that folder clean.
            var qml = Path.Combine(o.Folder, "qml", "Veyra");
            if (Directory.Exists(qml)) Directory.Delete(qml, true);
            Extract(appZip, o.Folder, StripFirstFolder, progress, unpackStart, o.Gpu == null ? 0.95 : 0.83, "Installing PlayLift", ct);
            if (gpuZip != null)
                Extract(gpuZip, o.Folder, GpuComponentPath, progress, 0.83, 0.95, "Installing GPU components", ct);

            // --- integrate -----------------------------------------------------------------
            progress.Report(new Step("Adding shortcuts…", 0.96));
            var self = Assembly.GetExecutingAssembly().Location;
            var setupCopy = Path.Combine(o.Folder, "PlayLift-Setup.exe");
            if (!string.Equals(Path.GetFullPath(self), Path.GetFullPath(setupCopy), StringComparison.OrdinalIgnoreCase))
                File.Copy(self, setupCopy, true);
            var exe = Path.Combine(o.Folder, Release.ExeName);
            CreateShortcut(Path.Combine(StartMenuFolder(), "PlayLift.lnk"), exe, o.Folder);
            if (o.DesktopShortcut)
                CreateShortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "PlayLift.lnk"), exe, o.Folder);
            Register(o.Folder, setupCopy, exe);

            foreach (var f in new[] { appZip, gpuZip }.Where(f => f != null))
                try { File.Delete(f); } catch { }
            progress.Report(new Step("PlayLift is installed.", 1));
        }

        static string StartMenuFolder() =>
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs));

        // --- downloads -------------------------------------------------------------------
        static string ParseSums(string text, string name)
        {
            foreach (var line in text.Split('\n'))
            {
                var parts = line.Trim().Split(new[] { ' ', '\t', '*' }, StringSplitOptions.RemoveEmptyEntries);
                if (parts.Length == 2 && parts[1] == name && parts[0].Length == 64) return parts[0].ToLowerInvariant();
            }
            return null;
        }

        static string Hex(byte[] bytes) => string.Concat(bytes.Select(b => b.ToString("x2")));

        static string FileHash(string path)
        {
            using (var sha = SHA256.Create())
            using (var f = File.OpenRead(path))
                return Hex(sha.ComputeHash(f));
        }

        static async Task<string> Download(string url, string target, string sha256, long expectedBytes, string label,
            IProgress<Step> progress, double from, double to, CancellationToken ct)
        {
            // A finished download from an earlier attempt is reused when it still checks out.
            if (File.Exists(target))
            {
                progress.Report(new Step(label + " (checking an earlier download…)", from));
                if (FileHash(target) == sha256) return target;
                File.Delete(target);
            }
            var partial = target + ".part";
            using (var response = await Http.GetAsync(url, HttpCompletionOption.ResponseHeadersRead, ct))
            {
                response.EnsureSuccessStatusCode();
                long total = response.Content.Headers.ContentLength ?? expectedBytes;
                using (var input = await response.Content.ReadAsStreamAsync())
                using (var output = new FileStream(partial, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20))
                using (var sha = SHA256.Create())
                {
                    var buffer = new byte[1 << 20];
                    long done = 0;
                    var clock = Stopwatch.StartNew();
                    long lastReport = 0;
                    int read;
                    while ((read = await input.ReadAsync(buffer, 0, buffer.Length, ct)) > 0)
                    {
                        sha.TransformBlock(buffer, 0, read, null, 0);
                        await output.WriteAsync(buffer, 0, read, ct);
                        done += read;
                        if (clock.ElapsedMilliseconds - lastReport > 150)
                        {
                            lastReport = clock.ElapsedMilliseconds;
                            double f = total > 0 ? (double)done / total : 0;
                            double mbps = done / 1048576.0 / Math.Max(0.001, clock.Elapsed.TotalSeconds);
                            progress.Report(new Step(string.Format("{0}… {1:N0} / {2:N0} MB · {3:N1} MB/s", label,
                                done / 1048576.0, total / 1048576.0, mbps), from + (to - from) * f));
                        }
                    }
                    sha.TransformFinalBlock(new byte[0], 0, 0);
                    if (Hex(sha.Hash) != sha256)
                        throw new InvalidDataException("The download of " + Path.GetFileName(target) +
                            " does not match its published checksum, so it was not installed. Please try again.");
                }
            }
            if (File.Exists(target)) File.Delete(target);
            File.Move(partial, target);
            return target;
        }

        // --- unpacking ------------------------------------------------------------------
        // PlayLift-x.y.z-win64.zip holds one top folder (PlayLift/...).
        static string StripFirstFolder(string entry)
        {
            int slash = entry.IndexOf('/');
            return slash < 0 ? null : entry.Substring(slash + 1);
        }

        // From the official package keep only .../versions/<v>/runtime[_local]/...
        static string GpuComponentPath(string entry)
        {
            var parts = entry.Split('/');
            for (int i = 2; i < parts.Length - 1; ++i)
                if (parts[i - 2] == "versions" && (parts[i] == "runtime" || parts[i] == "runtime_local"))
                    return string.Join("/", parts.Skip(i));
            return null;
        }

        static void Extract(string zip, string folder, Func<string, string> map, IProgress<Step> progress,
            double from, double to, string label, CancellationToken ct)
        {
            var root = Path.GetFullPath(folder).TrimEnd('\\') + "\\";
            using (var archive = ZipFile.OpenRead(zip))
            {
                var entries = archive.Entries
                    .Select(e => new { Entry = e, Path = map(e.FullName.Replace('\\', '/')) })
                    .Where(x => !string.IsNullOrEmpty(x.Path) && !x.Path.EndsWith("/"))
                    .ToList();
                long total = Math.Max(1, entries.Sum(x => x.Entry.Length)), done = 0;
                foreach (var x in entries)
                {
                    ct.ThrowIfCancellationRequested();
                    var target = Path.GetFullPath(Path.Combine(root, x.Path.Replace('/', '\\')));
                    if (!target.StartsWith(root, StringComparison.OrdinalIgnoreCase))
                        throw new InvalidDataException("Unsafe path in archive: " + x.Entry.FullName);
                    Directory.CreateDirectory(Path.GetDirectoryName(target));
                    x.Entry.ExtractToFile(target, true);
                    done += x.Entry.Length;
                    progress.Report(new Step(label + "…", from + (to - from) * done / total));
                }
            }
        }

        // --- Windows integration --------------------------------------------------------
        static void CreateShortcut(string path, string target, string workingDirectory)
        {
            var shellType = Type.GetTypeFromProgID("WScript.Shell");
            var shell = Activator.CreateInstance(shellType);
            try
            {
                var link = shellType.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { path });
                var t = link.GetType();
                t.InvokeMember("TargetPath", BindingFlags.SetProperty, null, link, new object[] { target });
                t.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, link, new object[] { workingDirectory });
                t.InvokeMember("IconLocation", BindingFlags.SetProperty, null, link, new object[] { target + ",0" });
                t.InvokeMember("Description", BindingFlags.SetProperty, null, link, new object[] { "PlayLift: PS5 Remote Play and capture card upscaler" });
                t.InvokeMember("Save", BindingFlags.InvokeMethod, null, link, null);
            }
            finally { System.Runtime.InteropServices.Marshal.FinalReleaseComObject(shell); }
        }

        static void Register(string folder, string setup, string exe)
        {
            using (var key = Registry.CurrentUser.CreateSubKey(Release.UninstallKey))
            {
                key.SetValue("DisplayName", "PlayLift");
                key.SetValue("DisplayVersion", Release.Version);
                key.SetValue("Publisher", "PlayLift");
                key.SetValue("DisplayIcon", exe);
                key.SetValue("InstallLocation", folder);
                key.SetValue("URLInfoAbout", "https://github.com/" + Release.Repo);
                key.SetValue("UninstallString", "\"" + setup + "\" /uninstall");
                key.SetValue("NoModify", 1, RegistryValueKind.DWord);
                key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                long bytes = new DirectoryInfo(folder).EnumerateFiles("*", SearchOption.AllDirectories).Sum(f => f.Length);
                key.SetValue("EstimatedSize", (int)Math.Min(int.MaxValue, bytes / 1024), RegistryValueKind.DWord);
            }
        }

        public static string InstalledFolder()
        {
            using (var key = Registry.CurrentUser.OpenSubKey(Release.UninstallKey))
                return key?.GetValue("InstallLocation") as string;
        }

        // Removes PlayLift's folder (program files, GPU components, and the settings and presets
        // it keeps in runtime_local), its shortcuts and its registry entry. PS5 pairings live in
        // the user's LocalAppData and are kept.
        public static void Uninstall(string folder)
        {
            foreach (var link in new[] {
                Path.Combine(StartMenuFolder(), "PlayLift.lnk"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "PlayLift.lnk") })
                try { if (File.Exists(link)) File.Delete(link); } catch { }
            Registry.CurrentUser.DeleteSubKeyTree(Release.UninstallKey, false);
            if (string.IsNullOrEmpty(folder) || !Directory.Exists(folder)) return;
            if (!File.Exists(Path.Combine(folder, Release.ExeName)))
                throw new InvalidOperationException("The PlayLift folder was not recognised, so nothing was deleted: " + folder);
            var self = Path.GetFullPath(Assembly.GetExecutingAssembly().Location);
            foreach (var entry in Directory.EnumerateFileSystemEntries(folder))
            {
                if (string.Equals(Path.GetFullPath(entry), self, StringComparison.OrdinalIgnoreCase)) continue;
                if (Directory.Exists(entry)) Directory.Delete(entry, true); else File.Delete(entry);
            }
            // The running setup cannot delete itself; a hidden shell removes the folder once it exits.
            Process.Start(new ProcessStartInfo("cmd.exe",
                "/c ping -n 3 127.0.0.1 >nul & rmdir /s /q \"" + folder + "\"")
            { CreateNoWindow = true, UseShellExecute = false, WindowStyle = ProcessWindowStyle.Hidden });
        }
    }
}
