param(
    [ValidateSet('Enable', 'Restore')][string]$Mode = 'Enable',
    [Parameter(Mandatory)][string]$GamePath,
    [string]$Server
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $GamePath).ProviderPath
$game = Join-Path $root 'TheEscapists2.exe'
if (!(Test-Path -LiteralPath $game)) { throw 'Выберите папку с TheEscapists2.exe.' }
if (Get-Process TheEscapists2 -ErrorAction SilentlyContinue | Where-Object { !$_.Path -or $_.Path -eq $game }) {
    throw 'Закройте The Escapists 2 и повторите.'
}

$dll = Join-Path $root 'TheEscapists2_Data\Managed\Assembly-CSharp.dll'
$backup = "$dll.escapists2-lan-original"
$config = Join-Path $root 'TheEscapists2_Data\escapists2-lan.txt'
$staged = "$dll.escapists2-lan-$([guid]::NewGuid().ToString('N'))"
$patcher = Join-Path $PSScriptRoot 'patcher.exe'

function Write-PatchedCopy([string]$source) {
    & $patcher $source $staged
    if ($LASTEXITCODE -ne 0) { throw 'Не удалось подготовить библиотеку. Проверьте целостность файлов игры в Steam.' }
}

try {
    $hasBackup = Test-Path -LiteralPath $backup
    $hasPatch = $false
    if ($hasBackup) {
        Write-PatchedCopy $backup
        $hasPatch = (Get-FileHash -LiteralPath $staged).Hash -eq (Get-FileHash -LiteralPath $dll).Hash
    }

    if ($Mode -eq 'Restore') {
        if ($hasPatch) {
            $archive = "$staged.disabled"
            [IO.File]::Replace($backup, $dll, $archive)
            Remove-Item -LiteralPath $archive
        }
        if (Test-Path -LiteralPath $config) { Remove-Item -LiteralPath $config }
        return
    }

    $ip = $null
    if (![Net.IPAddress]::TryParse($Server, [ref]$ip) -or $ip.AddressFamily -ne 'InterNetwork') {
        throw 'Введите IPv4-адрес первого ПК.'
    }
    if (!$hasPatch) {
        Write-PatchedCopy $dll
        if ($hasBackup) { Copy-Item -LiteralPath $backup -Destination "$staged.previous" }
        [IO.File]::Replace($staged, $dll, $backup)
    }
    [IO.File]::WriteAllText($config, $ip.ToString())
} finally {
    if (Test-Path -LiteralPath $staged) { Remove-Item -LiteralPath $staged }
}
