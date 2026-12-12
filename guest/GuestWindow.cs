using System.Diagnostics;
using System.Net;
using System.Net.Sockets;

internal sealed class GuestWindow : Form
{
    private readonly TextBox address = new() { Dock = DockStyle.Fill };
    private readonly TextBox gameFolder = new() { Dock = DockStyle.Fill };
    private readonly Label status = new() { AutoSize = true, Dock = DockStyle.Fill };
    private static readonly Color Ink = Color.FromArgb(230, 239, 241);
    private static readonly Color Background = Color.FromArgb(21, 35, 44);
    private static readonly Color Panel = Color.FromArgb(48, 73, 85);

    public GuestWindow()
    {
        Text = "The Escapists 2 · Локальная игра";
        StartPosition = FormStartPosition.CenterScreen;
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(582, 350);
        MinimumSize = new Size(518, 385);
        BackColor = Background;
        ForeColor = Ink;
        Font = new Font("Segoe UI", 10);

        var layout = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(22), ColumnCount = 1 };
        layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        Controls.Add(layout);
        var title = new Label { Text = "Подключиться к игре", AutoSize = true, Font = new Font(Font.FontFamily, 21, FontStyle.Bold) };
        AddRow(layout, title, 46);
        AddRow(layout, new Label { Text = "Адрес сервера · IPv4 из окна первого ПК", AutoSize = true }, 26);
        StyleField(address);
        AddRow(layout, address, 39);

        AddRow(layout, new Label { Text = "Папка игры Steam", AutoSize = true }, 25);
        var folderRow = new TableLayoutPanel { Dock = DockStyle.Fill, Margin = Padding.Empty, ColumnCount = 2 };
        folderRow.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        folderRow.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 115));
        StyleField(gameFolder);
        folderRow.Controls.Add(gameFolder, 0, 0);
        var browse = MakeButton("Выбрать…", (_, _) => Browse());
        folderRow.Controls.Add(browse, 1, 0);
        AddRow(layout, folderRow, 42);

        var buttons = new TableLayoutPanel { Dock = DockStyle.Fill, Margin = Padding.Empty, ColumnCount = 2 };
        buttons.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 50));
        buttons.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 50));
        var connect = MakeButton("Подключиться", (_, _) => Apply(connect: true), primary: true);
        var restore = MakeButton("Вернуть обычный онлайн", (_, _) => Apply(connect: false));
        buttons.Controls.Add(connect, 0, 0);
        buttons.Controls.Add(restore, 1, 0);
        AcceptButton = connect;
        AddRow(layout, buttons, 46);
        AddRow(layout, status, 65);
        status.Text = "В игре выберите «Играть → Поиск игр» и откройте комнату первого ПК.";

        try
        {
            gameFolder.Text = GuestClient.FindSteamGame() ?? "";
            if (gameFolder.Text.Length > 0)
                address.Text = GuestClient.ReadAddress(gameFolder.Text);
        }
        catch (Exception ex) { ShowError(ex.Message); }
    }

    private static void AddRow(TableLayoutPanel layout, Control control, int height)
    {
        int row = layout.RowCount++;
        layout.RowStyles.Add(new RowStyle(SizeType.Absolute, height));
        layout.Controls.Add(control, 0, row);
    }

    private static void StyleField(TextBox field)
    {
        field.BackColor = Panel;
        field.ForeColor = Ink;
        field.BorderStyle = BorderStyle.FixedSingle;
    }

    private static Button MakeButton(string text, EventHandler click, bool primary = false)
    {
        var button = new Button
        {
            Text = text, Dock = DockStyle.Fill, FlatStyle = FlatStyle.Flat,
            BackColor = primary ? Color.FromArgb(234, 190, 104) : Panel,
            ForeColor = primary ? Background : Ink
        };
        button.FlatAppearance.BorderSize = 0;
        button.Click += click;
        return button;
    }

    private void Browse()
    {
        using var picker = new FolderBrowserDialog
        {
            Description = "Выберите папку, где находится TheEscapists2.exe.",
            SelectedPath = gameFolder.Text,
            ShowNewFolderButton = false
        };
        if (picker.ShowDialog(this) == DialogResult.OK)
            gameFolder.Text = picker.SelectedPath;
    }

    private void Apply(bool connect)
    {
        UseWaitCursor = true;
        try
        {
            var folder = gameFolder.Text.Trim().Trim('"');
            if (connect)
            {
                if (!IPAddress.TryParse(address.Text.Trim(), out var ip) || ip.AddressFamily != AddressFamily.InterNetwork || !GuestClient.IsPrivate(ip))
                    throw new InvalidOperationException("Введите частный IPv4-адрес первого ПК, указанный в окне хоста.");
                GuestClient.Configure(folder, ip);
                Process.Start(new ProcessStartInfo("steam://rungameid/641990") { UseShellExecute = true });
                status.Text = "В Steam запустите игру, затем откройте «Играть → Поиск игр».";
            }
            else
            {
                GuestClient.Configure(folder, null);
                status.Text = "Обычный онлайн восстановлен. Откройте игру через Steam.";
            }
            status.ForeColor = Ink;
        }
        catch (Exception ex) { ShowError(ex.Message); }
        finally { UseWaitCursor = false; }
    }

    private void ShowError(string message)
    {
        status.ForeColor = Color.FromArgb(255, 171, 156);
        status.Text = message;
        MessageBox.Show(this, message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
    }
}
