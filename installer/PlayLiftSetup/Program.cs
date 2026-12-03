using System;
using System.Linq;
using System.Windows.Forms;

namespace PlayLiftSetup
{
    static class Program
    {
        [STAThread]
        static int Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            if (args.Any(a => a.Equals("/uninstall", StringComparison.OrdinalIgnoreCase)))
                return Uninstall();
            Application.Run(new SetupForm());
            return 0;
        }

        static int Uninstall()
        {
            var folder = Installer.InstalledFolder();
            if (MessageBox.Show("Remove PlayLift" + (folder != null ? " from " + folder : "") + "?\n\n" +
                                "This also removes PlayLift's settings and presets. A PS5 pairing is kept.", "Uninstall PlayLift",
                                MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
                return 1;
            if (Installer.PlayLiftRunning())
            {
                MessageBox.Show("Close PlayLift first, then uninstall again.", "Uninstall PlayLift");
                return 1;
            }
            try
            {
                Installer.Uninstall(folder);
                MessageBox.Show("PlayLift was removed.", "Uninstall PlayLift");
                return 0;
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Uninstall PlayLift", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return 1;
            }
        }
    }
}
