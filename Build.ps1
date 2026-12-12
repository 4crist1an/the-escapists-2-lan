$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$dist = Join-Path $root 'dist'
$build = Join-Path $dist 'build'
New-Item -ItemType Directory -Force $build | Out-Null
$patcher = Join-Path $build 'patcher'
$server = Join-Path $build 'server'
foreach ($project in @(
    @{ Path = 'patcher\patcher.csproj'; Output = $patcher },
    @{ Path = 'server\photon-server.csproj'; Output = $server }
)) {
    $options = @('-c','Release','-r','win-x64','--self-contained','true',
        '-p:PublishSingleFile=true','-p:IncludeNativeLibrariesForSelfExtract=true',
        '-p:EnableCompressionInSingleFile=true','-p:DebugType=None','-o',$project.Output)
    & dotnet publish (Join-Path $root $project.Path) @options
    if ($LASTEXITCODE -ne 0) { throw "Publish failed for $($project.Path)." }
}

$assets = Get-Content -Raw -LiteralPath (Join-Path $root 'patcher\obj\project.assets.json') | ConvertFrom-Json
$runtimeLibraries = $assets.targets.PSObject.Properties | ForEach-Object { $_.Value.PSObject.Properties.Name }
$runtime = $runtimeLibraries | Where-Object { $_ -like 'Microsoft.NETCore.App.Runtime.win-x64/*' } | Select-Object -First 1
$runtimePath = if ($runtime) {
    $assets.packageFolders.PSObject.Properties.Name |
        ForEach-Object { Join-Path $_ $runtime.ToLowerInvariant() } |
        Where-Object { Test-Path -LiteralPath (Join-Path $_ 'LICENSE.TXT') } | Select-Object -First 1
}
if (!$runtimePath) {
    $runtimePath = $assets.packageFolders.PSObject.Properties.Name |
        ForEach-Object { Join-Path $_ 'microsoft.netcore.app.runtime.win-x64' } |
        Where-Object { Test-Path -LiteralPath $_ } |
        ForEach-Object { Get-ChildItem -LiteralPath $_ -Directory } |
        Where-Object { $_.Name -match '^10\.\d+\.\d+$' } |
        Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (!$runtimePath) { throw 'Could not locate the .NET runtime license notices.' }

foreach ($role in 'Guest', 'Host') {
    $target = Join-Path $dist $role
    New-Item -ItemType Directory -Force $target | Out-Null
    foreach ($name in 'Launcher.ps1','Client.ps1','Escapists2 LAN.cmd','Mono.Cecil-LICENSE.txt') {
        Copy-Item -LiteralPath (Join-Path $root "launcher\$name") -Destination $target -Force
    }
    Copy-Item -LiteralPath (Join-Path $patcher 'patcher.exe') -Destination $target -Force
    Copy-Item -LiteralPath (Join-Path $runtimePath 'LICENSE.TXT') -Destination (Join-Path $target 'dotnet-LICENSE.txt') -Force
    Copy-Item -LiteralPath (Join-Path $runtimePath 'THIRD-PARTY-NOTICES.TXT') -Destination (Join-Path $target 'dotnet-THIRD-PARTY-NOTICES.txt') -Force
    Copy-Item -LiteralPath (Join-Path $root 'README.md'),(Join-Path $root 'LICENSE') -Destination $target -Force
    if ($role -eq 'Host') {
        $packageServer = Join-Path $target 'server'
        New-Item -ItemType Directory -Force $packageServer | Out-Null
        Copy-Item -LiteralPath (Join-Path $server 'photon-server.exe') -Destination $packageServer -Force
        Copy-Item -LiteralPath (Join-Path $root 'launcher\Host.ps1') -Destination $target -Force
    }
    Compress-Archive -Path (Join-Path $target '*') -DestinationPath (Join-Path $dist "Escapists2-LAN-$role.zip") -Force
}
