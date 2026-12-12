using System.Diagnostics;
using System.Net;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using Microsoft.Win32;

internal static class GuestClient
{
    private const string GameExecutable = "TheEscapists2.exe";

    internal static string? FindSteamGame()
    {
        string? steam = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) as string;
        if (string.IsNullOrWhiteSpace(steam))
            return null;

        var libraries = new List<string> { steam };
        var settings = Path.Combine(steam, "steamapps", "libraryfolders.vdf");
        if (File.Exists(settings))
            foreach (Match match in Regex.Matches(File.ReadAllText(settings), "\"path\"\\s+\"([^\"]+)\""))
                libraries.Add(match.Groups[1].Value.Replace(@"\\", @"\"));

        return libraries
            .Select(path => Path.Combine(path, "steamapps", "common", "The Escapists 2"))
            .FirstOrDefault(path => File.Exists(Path.Combine(path, GameExecutable)));
    }

    internal static string ReadAddress(string folder)
    {
        var config = Path.Combine(folder, "TheEscapists2_Data", GameAssemblyPatcher.ConfigFile);
        return File.Exists(config) ? File.ReadAllText(config).Trim() : "";
    }

    internal static bool IsPrivate(IPAddress address)
    {
        byte[] bytes = address.GetAddressBytes();
        return bytes.Length == 4 && (bytes[0] == 10 ||
            (bytes[0] == 192 && bytes[1] == 168) ||
            (bytes[0] == 172 && bytes[1] is >= 16 and <= 31));
    }

    internal static void Configure(string folder, IPAddress? host)
    {
        if (string.IsNullOrWhiteSpace(folder) || !File.Exists(Path.Combine(folder, GameExecutable)))
            throw new InvalidOperationException("Выберите папку, где находится TheEscapists2.exe.");

        var game = Path.GetFullPath(Path.Combine(folder, GameExecutable));
        foreach (Process running in Process.GetProcessesByName("TheEscapists2"))
        {
            using (running)
            {
                if (running.HasExited)
                    continue;
                if (running.MainModule?.FileName is not string path || path.Equals(game, StringComparison.OrdinalIgnoreCase))
                    throw new InvalidOperationException("Закройте The Escapists 2 и повторите.");
            }
        }

        string data = Path.Combine(folder, "TheEscapists2_Data");
        string library = Path.Combine(data, "Managed", "Assembly-CSharp.dll");
        string config = Path.Combine(data, GameAssemblyPatcher.ConfigFile);
        string backup = library + ".escapists2-lan-original";
        string staged = library + $".escapists2-lan-{Guid.NewGuid():N}";
        try
        {
            bool hasBackup = File.Exists(backup);
            bool alreadyPatched = false;
            if (hasBackup)
            {
                GameAssemblyPatcher.Write(backup, staged);
                alreadyPatched = Hash(staged).AsSpan().SequenceEqual(Hash(library));
            }

            if (host is null)
            {
                if (alreadyPatched)
                    File.Replace(backup, library, null);
                File.Delete(config);
                return;
            }

            if (!alreadyPatched)
            {
                GameAssemblyPatcher.Write(library, staged);
                if (hasBackup)
                    File.Copy(backup, staged + ".previous");
                File.Replace(staged, library, backup);
            }
            File.WriteAllText(config, host.ToString());
        }
        finally
        {
            File.Delete(staged);
        }
    }

    private static byte[] Hash(string path)
    {
        using var stream = File.OpenRead(path);
        return SHA256.HashData(stream);
    }
}
