namespace Hosaco.ControlCenter;
internal static class Program
{
    [STAThread]
    private static void Main(string[] args)
    {
        // Keep file verification independent from the WinForms message loop.
        // Hosted Windows runners execute this mode without displaying the UI.
        if (args.Length > 0 &&
            string.Equals(args[0], "--verify-plot-preview-file", StringComparison.OrdinalIgnoreCase))
        {
            Environment.ExitCode = MainForm.RunPlotPreviewFileVerification(
                args.Length > 1 ? args[1] : "");
            return;
        }

        ApplicationConfiguration.Initialize();
        Application.Run(new MainForm(args));
    }
}