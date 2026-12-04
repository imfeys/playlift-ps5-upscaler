// The setup window: where to install, which GPU components to fetch, then progress.
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

namespace PlayLiftSetup
{
    sealed class SetupForm : Form
    {
        static readonly Color Bg = Color.FromArgb(0x0B, 0x0F, 0x19);
        static readonly Color Card = Color.FromArgb(0x12, 0x1A, 0x2A);
        static readonly Color Text1 = Color.FromArgb(0xEE, 0xF2, 0xFA);
        static readonly Color Text2 = Color.FromArgb(0xA9, 0xB4, 0xC8);
        static readonly Color Lime = Color.FromArgb(0xB4, 0xF3, 0x4D);
        static readonly Color Ink = Color.FromArgb(0x0E, 0x1A, 0x00);

        readonly TextBox folderBox = new TextBox();
        readonly RadioButton gpuNvidia = new RadioButton();
        readonly RadioButton gpuAmd = new RadioButton();
        readonly RadioButton gpuKeep = new RadioButton();
        readonly RadioButton gpuSkip = new RadioButton();
        readonly CheckBox desktop = new CheckBox();
        readonly CheckBox launch = new CheckBox();
        readonly ProgressBar bar = new ProgressBar();
        readonly Label status = new Label();
        readonly Button installButton = new Button();
        readonly Button cancelButton = new Button();
        readonly Panel options = new Panel();
        CancellationTokenSource cts;
        bool busy;

        public SetupForm()
        {
            Text = "PlayLift Setup " + Release.Version;
            Icon = LoadIcon();
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            AutoScaleMode = AutoScaleMode.Dpi;
            AutoScaleDimensions = new SizeF(96, 96);
            ClientSize = new Size(560, 540);
            BackColor = Bg;
            ForeColor = Text1;
            Font = new Font("Segoe UI", 9.75f);

            // --- header -------------------------------------------------------------------
            var logo = new PictureBox { Image = Icon.ToBitmap(), SizeMode = PictureBoxSizeMode.Zoom, Bounds = new Rectangle(24, 22, 44, 44) };
            var title = new Label { Text = "PlayLift", Font = new Font("Segoe UI Semibold", 18f), AutoSize = true, Location = new Point(78, 18), ForeColor = Text1 };
            var subtitle = new Label { Text = "PS5 Remote Play & capture card upscaler · version " + Release.Version, AutoSize = true, Location = new Point(81, 50), ForeColor = Text2, UseMnemonic = false };
            Controls.AddRange(new Control[] { logo, title, subtitle });

            // --- options ----------------------------------------------------------------------
            options.Bounds = new Rectangle(24, 86, 512, 330);
            options.BackColor = Card;
            Controls.Add(options);
            int y = 16;
            options.Controls.Add(Heading("Install folder", y)); y += 26;
            folderBox.Bounds = new Rectangle(16, y, 390, 26);
            folderBox.BackColor = Bg; folderBox.ForeColor = Text1; folderBox.BorderStyle = BorderStyle.FixedSingle;
            folderBox.Text = Installer.InstalledFolder() ?? Release.DefaultFolder;
            var browse = FlatButton("Browse…", new Rectangle(414, y - 1, 82, 28), false);
            browse.Click += (s, e) => { if (!busy) Browse(); };
            options.Controls.Add(folderBox); options.Controls.Add(browse);
            y += 44;

            options.Controls.Add(Heading("GPU components", y)); y += 24;
            var note = new Label
            {
                Text = "DLSS, RTX Video, NR and frame generation need NVIDIA / AMD runtime files that PlayLift cannot " +
                       "ship. Setup downloads them from the official Veyra 2.2.3 release (720 MB for NVIDIA, 910 MB for AMD) and checks the file.",
                Bounds = new Rectangle(16, y, 480, 52), ForeColor = Text2
            };
            options.Controls.Add(note); y += 56;
            AddRadio(gpuNvidia, "Download for " + Release.Nvidia.Label, ref y);
            AddRadio(gpuAmd, "Download for " + Release.Amd.Label, ref y);
            AddRadio(gpuKeep, "Keep the GPU components already installed", ref y);
            AddRadio(gpuSkip, "Skip for now (PlayLift runs, GPU effects stay off)", ref y);
            y += 10;
            desktop.Text = "Desktop shortcut"; desktop.Checked = true;
            desktop.Bounds = new Rectangle(16, y, 200, 24); desktop.ForeColor = Text1;
            launch.Text = "Start PlayLift when done"; launch.Checked = true;
            launch.Bounds = new Rectangle(230, y, 240, 24); launch.ForeColor = Text1;
            options.Controls.Add(desktop); options.Controls.Add(launch);
            UpdateGpuChoice();
            folderBox.TextChanged += (s, e) => UpdateGpuChoice();

            // --- progress and buttons ----------------------------------------------------------
            status.Bounds = new Rectangle(24, 428, 512, 40);
            status.ForeColor = Text2;
            status.Text = "PlayLift installs for your Windows account only; no administrator rights are needed.";
            bar.Bounds = new Rectangle(24, 470, 512, 8);
            bar.Maximum = 1000;
            installButton.Text = "Install";
            Style(installButton, new Rectangle(330, 492, 100, 34), true);
            installButton.Click += async (s, e) => { if (!busy) await Run(); };
            cancelButton.Text = "Cancel";
            Style(cancelButton, new Rectangle(436, 492, 100, 34), false);
            cancelButton.Click += (s, e) => { if (busy) cts?.Cancel(); else Close(); };
            Controls.AddRange(new Control[] { status, bar, installButton, cancelButton });
            AcceptButton = installButton;
            ActiveControl = installButton;
        }

        static Icon LoadIcon()
        {
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("playlift.ico"))
                return s != null ? new Icon(s, 48, 48) : SystemIcons.Application;
        }

        static Label Heading(string text, int y) =>
            new Label { Text = text, Font = new Font("Segoe UI Semibold", 10.5f), AutoSize = true, Location = new Point(14, y), ForeColor = Text1 };

        void AddRadio(RadioButton r, string text, ref int y)
        {
            r.Text = text;
            r.Bounds = new Rectangle(16, y, 480, 24);
            r.ForeColor = Text1;
            options.Controls.Add(r);
            y += 26;
        }

        static Button FlatButton(string text, Rectangle bounds, bool primary)
        {
            var b = new Button { Text = text };
            Style(b, bounds, primary);
            return b;
        }

        static void Style(Button b, Rectangle bounds, bool primary)
        {
            b.Bounds = bounds;
            b.FlatStyle = FlatStyle.Flat;
            b.FlatAppearance.BorderSize = primary ? 0 : 1;
            b.FlatAppearance.BorderColor = Color.FromArgb(0x2A, 0x36, 0x4E);
            b.BackColor = primary ? Lime : Color.FromArgb(0x18, 0x22, 0x36);
            b.ForeColor = primary ? Ink : Text1;
            b.Font = new Font("Segoe UI Semibold", 9.75f);
            b.Cursor = Cursors.Hand;
        }

        string TargetFolder()
        {
            var path = folderBox.Text.Trim();
            if (string.IsNullOrEmpty(path)) return null;
            try { path = Path.GetFullPath(path); } catch { return null; }
            return path;
        }

        void UpdateGpuChoice()
        {
            var folder = TargetFolder();
            bool have = folder != null && Directory.Exists(folder) && Installer.HasGpuComponents(folder);
            gpuKeep.Enabled = have;
            gpuKeep.Visible = have;
            if (have) { gpuKeep.Checked = true; return; }
            if (gpuKeep.Checked || (!gpuNvidia.Checked && !gpuAmd.Checked && !gpuSkip.Checked))
                (Installer.DetectVendor() == "AMD" ? gpuAmd : gpuNvidia).Checked = true;
        }

        void Browse()
        {
            using (var dialog = new FolderBrowserDialog { Description = "Choose where to install PlayLift", ShowNewFolderButton = true })
            {
                if (dialog.ShowDialog(this) != DialogResult.OK) return;
                var chosen = dialog.SelectedPath;
                // Uninstall removes the install folder, so PlayLift always gets a folder of its own.
                if (!string.Equals(Path.GetFileName(chosen.TrimEnd('\\')), "PlayLift", StringComparison.OrdinalIgnoreCase))
                    chosen = Path.Combine(chosen, "PlayLift");
                folderBox.Text = chosen;
            }
        }

        async System.Threading.Tasks.Task Run()
        {
            var folder = TargetFolder();
            if (folder == null) { Fail("Choose a valid install folder."); return; }
            if (Directory.Exists(folder) && Directory.EnumerateFileSystemEntries(folder).GetEnumerator().MoveNext()
                && !File.Exists(Path.Combine(folder, Release.ExeName)))
            {
                Fail("That folder already has other files in it. Choose an empty folder or one named PlayLift.");
                return;
            }
            if (Installer.PlayLiftRunning()) { Fail("Close PlayLift first, then run Setup again."); return; }
            var options = new InstallOptions
            {
                Folder = folder,
                Gpu = gpuNvidia.Checked ? Release.Nvidia : gpuAmd.Checked ? Release.Amd : null,
                DesktopShortcut = desktop.Checked,
            };
            try
            {
                var drive = new DriveInfo(Path.GetPathRoot(folder));
                long need = options.Gpu != null ? 3L << 30 : 1L << 30;
                if (drive.AvailableFreeSpace < need)
                { Fail(string.Format("Not enough free space on {0} (about {1} GB needed).", drive.Name, need >> 30)); return; }
            }
            catch { }

            busy = true;
            cts = new CancellationTokenSource();
            SetLocked(true);
            status.ForeColor = Text2;
            // Progress reports arrive posted; one landing after the install ends must not hide the result.
            var progress = new Progress<Step>(s => { if (!busy) return; status.Text = s.Text; bar.Value = (int)Math.Round(Math.Max(0, Math.Min(1, s.Fraction)) * 1000); });
            try
            {
                await Installer.Install(options, progress, cts.Token);
                busy = false;
                status.ForeColor = Lime;
                status.Text = "PlayLift is installed. Find it in the Start menu" + (options.DesktopShortcut ? " or on your desktop." : ".");
                cancelButton.Text = "Close";
                installButton.Text = "Installed";
                bar.Value = bar.Maximum;
                if (launch.Checked)
                {
                    Process.Start(new ProcessStartInfo(Path.Combine(folder, Release.ExeName)) { WorkingDirectory = folder, UseShellExecute = true });
                    Close();
                }
            }
            catch (OperationCanceledException)
            {
                busy = false;
                Fail("Setup was cancelled. Run it again to continue; finished downloads are reused.");
                SetLocked(false);
            }
            catch (Exception ex)
            {
                busy = false;
                Fail(ex.Message);
                SetLocked(false);
            }
        }

        // Disabled WinForms controls draw their text in the system grey, which is unreadable on the
        // dark theme, so the options are locked instead: they keep their colours but ignore input.
        void SetLocked(bool locked)
        {
            folderBox.ReadOnly = locked;
            foreach (var r in new[] { gpuNvidia, gpuAmd, gpuKeep, gpuSkip }) r.AutoCheck = !locked;
            desktop.AutoCheck = !locked; launch.AutoCheck = !locked;
            foreach (Control c in options.Controls) c.Cursor = locked ? Cursors.Default : (c is Button ? Cursors.Hand : Cursors.Default);
            installButton.Text = locked ? "Installing…" : "Install";
            installButton.Cursor = locked ? Cursors.Default : Cursors.Hand;
        }

        void Fail(string message)
        {
            status.ForeColor = Color.FromArgb(0xFF, 0x8A, 0x8A);
            status.Text = message;
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (busy && MessageBox.Show(this, "Stop the installation?", "PlayLift Setup", MessageBoxButtons.YesNo) != DialogResult.Yes)
                e.Cancel = true;
            else cts?.Cancel();
            base.OnFormClosing(e);
        }
    }
}
