param(
    [Parameter(Mandatory)][string]$Address,
    [switch]$AllowFirewall
)

$ErrorActionPreference = 'Stop'
$serverExe = Join-Path $PSScriptRoot 'server\photon-server.exe'
if (!(Test-Path -LiteralPath $serverExe)) { throw 'Server files are missing. Use the Host package.' }
$ip = $null
if (![Net.IPAddress]::TryParse($Address, [ref]$ip) -or $ip.AddressFamily -ne 'InterNetwork' -or
    $ip.ToString() -notmatch '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)') {
    throw 'Choose the host PC private IPv4 address.'
}
$addressInfo = Get-NetIPAddress -IPAddress $ip.ToString() -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (!$addressInfo) { throw 'That address does not belong to this PC.' }

$ports = @(5058, 27001, 27002)
if ($AllowFirewall) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$serverExe|$ip"))).Replace('-', '').Substring(0, 16)
    } finally { $sha.Dispose() }
    $name = "Escapists2-LAN-$hash"
    if (!(Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue)) {
        $rule = @{
            Name = $name; DisplayName = 'The Escapists 2 LAN server'; Direction = 'Inbound'; Action = 'Allow'
            Program = $serverExe; Protocol = 'UDP'; LocalAddress = $ip.ToString(); LocalPort = $ports
            RemoteAddress = 'LocalSubnet'; InterfaceAlias = $addressInfo.InterfaceAlias; Profile = 'Any'
        }
        New-NetFirewallRule @rule | Out-Null
    }
    return
}

$existing = Get-Process photon-server -ErrorAction SilentlyContinue | Where-Object Path -eq $serverExe
if ($existing) {
    $listeners = @(Get-NetUDPEndpoint -OwningProcess $existing.Id -ErrorAction SilentlyContinue |
        Where-Object { $_.LocalAddress -eq $ip.ToString() -and $_.LocalPort -in $ports })
    if ($listeners.Count -ne $ports.Count) { throw 'Stop the previous LAN server before changing its address.' }
} else {
    $dataDirectory = Join-Path $env:LOCALAPPDATA 'Escapists2LAN\Hosted'
    New-Item -ItemType Directory -Force $dataDirectory | Out-Null
    @{
        Ports = $ports; PublicHost = $ip.ToString(); Region = 'eu'
        EnablePlugins = $false; VerboseLogging = $false; MaxPeersPerRoom = 2
    } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $dataDirectory 'config.json') -Encoding UTF8
    $start = @{
        FilePath = $serverExe; WorkingDirectory = $dataDirectory; WindowStyle = 'Hidden'; PassThru = $true
        RedirectStandardOutput = (Join-Path $dataDirectory 'server.log')
        RedirectStandardError = (Join-Path $dataDirectory 'server-error.log')
    }
    $process = Start-Process @start
    if ($process.WaitForExit(700)) { throw "The server could not start. See $dataDirectory\server-error.log." }
}
Start-Process 'steam://rungameid/641990'
