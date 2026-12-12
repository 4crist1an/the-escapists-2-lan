param([switch]$SelfTest)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$serverExe = Join-Path $PSScriptRoot 'server\photon-server.exe'
$isHost = Test-Path -LiteralPath $serverExe

function Find-HostAddress {
    $physical = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue |
        Where-Object Status -eq 'Up' | Select-Object -ExpandProperty ifIndex)
    Get-NetIPConfiguration -ErrorAction SilentlyContinue |
        Where-Object { $_.InterfaceIndex -in $physical -and $_.IPv4DefaultGateway } |
        ForEach-Object { $_.IPv4Address.IPAddress } |
        Where-Object { $_ -match '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)' } |
        Select-Object -First 1
}

function Find-Game {
    $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if (!$steam) { return }
    $libraries = @($steam)
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (Test-Path -LiteralPath $vdf) {
        $libraries += [regex]::Matches((Get-Content -Raw -LiteralPath $vdf), '"path"\s+"([^"]+)"') |
            ForEach-Object { $_.Groups[1].Value.Replace('\\', '\') }
    }
    $libraries | ForEach-Object { Join-Path $_ 'steamapps\common\The Escapists 2' } |
        Where-Object { Test-Path -LiteralPath (Join-Path $_ 'TheEscapists2.exe') } | Select-Object -First 1
}

$color = @{
    Background = '#15232C'; Panel = '#20333E'; Text = '#F1F6F7'; Muted = '#BCCDD4'
    Accent = '#EABE68'; AccentText = '#1C2227'; Secondary = '#304955'; Error = '#FFAB9C'
}
function Brush([string]$key) { [Drawing.ColorTranslator]::FromHtml($color[$key]) }
function Font([float]$size, [bool]$bold = $false) {
    $style = if ($bold) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }
    [Drawing.Font]::new('Segoe UI', $size, $style)
}
function Label($parent, [string]$value, [int]$x, [int]$y, [int]$width, [int]$height, [float]$size, [string]$tone = 'Text', [bool]$bold = $false) {
    $item = [Windows.Forms.Label]::new()
    $item.Text = $value
    $item.SetBounds($x, $y, $width, $height)
    $item.Font = Font $size $bold
    $item.ForeColor = Brush $tone
    $parent.Controls.Add($item)
    $item
}
function Button($parent, [string]$value, [int]$x, [int]$y, [int]$width, [int]$height, [bool]$primary = $false) {
    $item = [Windows.Forms.Button]::new()
    $item.Text = $value
    $item.SetBounds($x, $y, $width, $height)
    $item.Font = Font 10 $true
    $item.FlatStyle = 'Flat'
    $item.FlatAppearance.BorderSize = 0
    $item.Cursor = [Windows.Forms.Cursors]::Hand
    $item.BackColor = if ($primary) { Brush 'Accent' } else { Brush 'Secondary' }
    $item.ForeColor = if ($primary) { Brush 'AccentText' } else { Brush 'Text' }
    $parent.Controls.Add($item)
    $item
}
function Panel([int]$x, [int]$y, [int]$width, [int]$height) {
    $item = [Windows.Forms.Panel]::new()
    $item.BackColor = Brush 'Panel'
    $item.SetBounds($x, $y, $width, $height)
    $form.Controls.Add($item)
    $item
}
function Field($parent, [string]$value, [int]$x, [int]$y, [int]$width) {
    $item = [Windows.Forms.TextBox]::new()
    $item.SetBounds($x, $y, $width, 28)
    $item.Text = $value
    $item.Font = Font 10
    $item.BorderStyle = 'FixedSingle'
    $item.BackColor = Brush 'Background'
    $item.ForeColor = Brush 'Text'
    $parent.Controls.Add($item)
    $item
}

$form = [Windows.Forms.Form]::new()
$form.Text = 'The Escapists 2 · Локальная игра'
$form.StartPosition = 'CenterScreen'
$form.AutoScaleDimensions = [Drawing.SizeF]::new(96, 96)
$form.AutoScaleMode = 'Dpi'
$form.ClientSize = [Drawing.Size]::new(684, 468)
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.BackColor = Brush 'Background'

[void](Label $form 'The Escapists 2' 22 17 624 40 23 'Text' $true)
[void](Label $form 'Локальная игра на двух компьютерах' 24 61 636 26 11 'Muted')

$hostPanel = Panel 24 102 306 164
[void](Label $hostPanel 'Первый ПК' 14 12 275 29 15 'Text' $true)
[void](Label $hostPanel 'Режим игры → Общдост. → Начать игру' 14 48 278 38 10 'Muted')
$hostButton = Button $hostPanel 'Создать игру' 14 87 132 38 $true
$firewallButton = Button $hostPanel 'Брандмауэр…' 155 87 136 38
$serverStatus = Label $hostPanel '' 15 133 278 22 9 'Muted'
$hostButton.Enabled = $isHost
$firewallButton.Enabled = $isHost

$guestPanel = Panel 346 102 314 164
[void](Label $guestPanel 'Второй ПК' 14 12 285 29 15 'Text' $true)
[void](Label $guestPanel 'Играть → Поиск игр → Комната первого ПК' 14 48 284 38 10 'Muted')
$guestButton = Button $guestPanel 'Подключиться' 14 87 286 38 $true
[void](Label $guestPanel 'Оба компьютера должны быть в домашней сети.' 14 132 286 20 9 'Muted')

[void](Label $form 'Адрес сервера' 24 280 204 22 10 'Muted')
$detectedAddress = if ($isHost -and !$SelfTest) { Find-HostAddress }
$addressField = Field $form $detectedAddress 24 304 244
$copyButton = Button $form 'Копировать IP' 280 302 151 29
[void](Label $form 'Папка игры Steam' 24 345 302 22 10 'Muted')
$gameField = Field $form (Find-Game) 24 369 509
$folderButton = Button $form 'Выбрать…' 544 367 116 29
$status = Label $form 'Выберите роль, чтобы запустить игру.' 24 415 451 40 10 'Muted'
$restore = Button $form 'Вернуть обычный онлайн' 473 410 187 35

function Set-Status([string]$message, [bool]$failed = $false) {
    $status.Text = $message
    $status.ForeColor = if ($failed) { Brush 'Error' } else { Brush 'Muted' }
}
function Update-ServerStatus {
    if (!$isHost) { $serverStatus.Text = 'Сервер находится на первом ПК.'; return }
    $running = Get-Process photon-server -ErrorAction SilentlyContinue | Where-Object Path -eq $serverExe
    $serverStatus.Text = if ($running) { "Сервер работает" } else { 'Сервер остановлен' }
}
function Get-GamePath {
    $path = $gameField.Text.Trim()
    if (!$path -or !(Test-Path -LiteralPath (Join-Path $path 'TheEscapists2.exe'))) {
        throw 'Выберите папку, где находится TheEscapists2.exe.'
    }
    $path
}
function Invoke-LauncherAction([scriptblock]$action) {
    $form.UseWaitCursor = $true
    try { & $action } catch { Set-Status $_.Exception.Message $true } finally { $form.UseWaitCursor = $false }
}
function Get-LanAddress {
    $ip = $null
    if (![Net.IPAddress]::TryParse($addressField.Text.Trim(), [ref]$ip) -or $ip.AddressFamily -ne 'InterNetwork' -or
        $ip.ToString() -notmatch '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)') {
        throw 'Введите частный IPv4-адрес первого ПК.'
    }
    $ip.ToString()
}
function Enable-GameLan([string]$ip) {
    $path = Get-GamePath
    $config = Join-Path $path 'TheEscapists2_Data\escapists2-lan.txt'
    if ((Get-Process TheEscapists2 -ErrorAction SilentlyContinue)) {
        $backup = Join-Path $path 'TheEscapists2_Data\Managed\Assembly-CSharp.dll.escapists2-lan-original'
        if ((Test-Path -LiteralPath $backup) -and (Test-Path -LiteralPath $config) -and
            (Get-Content -Raw -LiteralPath $config) -eq $ip) { return }
        throw 'Закройте The Escapists 2 и нажмите кнопку ещё раз.'
    }
    & (Join-Path $PSScriptRoot 'Client.ps1') -GamePath $path -Server $ip
}

$hostButton.Add_Click({
    Invoke-LauncherAction {
        $ip = Get-LanAddress
        if (!(Get-NetIPAddress -IPAddress $ip -ErrorAction SilentlyContinue)) { throw 'Этот адрес не принадлежит первому ПК.' }
        Enable-GameLan $ip
        & (Join-Path $PSScriptRoot 'Host.ps1') -Address $ip
        Update-ServerStatus
        Set-Status 'В игре выберите «Общдост.» и начните партию.'
    }
})
$guestButton.Add_Click({
    Invoke-LauncherAction {
        Enable-GameLan (Get-LanAddress)
        Start-Process 'steam://rungameid/641990'
        Set-Status 'В игре откройте «Играть → Поиск игр».'
    }
})
$firewallButton.Add_Click({
    Invoke-LauncherAction {
        $ip = Get-LanAddress
        if (!(Get-NetIPAddress -IPAddress $ip -ErrorAction SilentlyContinue)) { throw 'Этот адрес не принадлежит первому ПК.' }
        $command = Join-Path $PSScriptRoot 'Host.ps1'
        Set-Status 'Подтвердите запрос Windows для входа со второго ПК.'
        $form.Refresh()
        $arguments = '-NoProfile -ExecutionPolicy RemoteSigned -File "{0}" -Address {1} -AllowFirewall' -f $command, $ip
        $result = Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -PassThru -Wait -ArgumentList $arguments
        if ($result.ExitCode -ne 0) { throw 'Windows не применила правило брандмауэра.' }
        Set-Status 'Брандмауэр разрешает вход со второго ПК.'
    }
})
$folderButton.Add_Click({
    $picker = [Windows.Forms.FolderBrowserDialog]::new()
    try {
        $picker.Description = 'Выберите папку The Escapists 2 в библиотеке Steam.'
        if ($gameField.Text) { $picker.SelectedPath = $gameField.Text }
        if ($picker.ShowDialog($form) -eq 'OK') { $gameField.Text = $picker.SelectedPath }
    } finally { $picker.Dispose() }
})
$copyButton.Add_Click({
    Invoke-LauncherAction {
        [Windows.Forms.Clipboard]::SetText((Get-LanAddress))
        Set-Status 'Адрес скопирован.'
    }
})
$restore.Add_Click({
    Invoke-LauncherAction {
        if (Get-Process TheEscapists2 -ErrorAction SilentlyContinue) { throw 'Закройте игру перед восстановлением.' }
        & (Join-Path $PSScriptRoot 'Client.ps1') -Mode Restore -GamePath (Get-GamePath)
        Set-Status 'Обычный онлайн восстановлен.'
    }
})
Update-ServerStatus

if ($SelfTest) {
    if ($isHost -ne $hostButton.Enabled -or !$guestButton.Enabled -or $form.Controls.Count -lt 10) {
        throw 'Invalid LAN launcher layout or role state.'
    }
    "LAN launcher initialized. Host: $isHost. Game found: $([bool]$gameField.Text)."
    $form.Dispose()
    exit 0
}
[void]$form.ShowDialog()
$form.Dispose()
