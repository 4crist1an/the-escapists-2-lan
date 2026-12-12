internal static class Program
{
    [STAThread]
    private static int Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        try
        {
            using var window = new GuestWindow();
            if (args is ["--self-test"])
                return window.Controls.Count == 1 ? 0 : 1;
            Application.Run(window);
            return 0;
        }
        catch (Exception ex)
        {
            MessageBox.Show(ex.Message, "The Escapists 2 LAN", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
