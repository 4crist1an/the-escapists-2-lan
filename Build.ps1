$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$dist = Join-Path $root 'dist'
$build = Join-Path $dist 'build'
New-Item -ItemType Directory -Force $build | Out-Null
$patcher = Join-Path $build 'patcher'
$server = Join-Path $build 'server'
$guest = Join-Path $build 'guest'
foreach ($project in @(
    @{ Path = 'patcher\patcher.csproj'; Output = $patcher },
    @{ Path = 'server\photon-server.csproj'; Output = $server },
    @{ Path = 'guest\Guest.csproj'; Output = $guest }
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
    $common = @{
        'LICENSE' = (Join-Path $root 'LICENSE')
        'README.md' = (Join-Path $root 'README.md')
        'Mono.Cecil-LICENSE.txt' = (Join-Path $root 'launcher\Mono.Cecil-LICENSE.txt')
        'dotnet-LICENSE.txt' = (Join-Path $runtimePath 'LICENSE.TXT')
        'dotnet-THIRD-PARTY-NOTICES.txt' = (Join-Path $runtimePath 'THIRD-PARTY-NOTICES.TXT')
    }

    if ($role -eq 'Host') {
        foreach ($name in 'Launcher.ps1','Client.ps1','Escapists2 LAN.cmd','Host.ps1') {
            $common[$name] = Join-Path $root "launcher\$name"
        }
        $common['patcher.exe'] = Join-Path $patcher 'patcher.exe'
        $packageServer = Join-Path $target 'server'
        New-Item -ItemType Directory -Force $packageServer | Out-Null
        Copy-Item -LiteralPath (Join-Path $server 'photon-server.exe') -Destination $packageServer -Force
    } else {
        $common['Escapists2 LAN.exe'] = Join-Path $guest 'Escapists2 LAN.exe'
    }

    $files = foreach ($name in $common.Keys) {
        $file = Join-Path $target $name
        Copy-Item -LiteralPath $common[$name] -Destination $file -Force
        $file
    }
    if ($role -eq 'Host') { $files += $packageServer }
    Compress-Archive -LiteralPath $files -DestinationPath (Join-Path $dist "Escapists2-LAN-$role.zip") -Force
}
