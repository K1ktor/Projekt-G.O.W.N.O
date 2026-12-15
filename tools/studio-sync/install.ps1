# Installs GownoSync: Studio auto-updates from the repo files (e.g. after git pull).
#  - copies server.py to ~\.gowno-sync and registers it to start (hidden) at Windows login
#  - installs the Studio plugin into %LOCALAPPDATA%\Roblox\Plugins
#  - starts the server now
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$dest = Join-Path $HOME '.gowno-sync'
New-Item -ItemType Directory -Force $dest | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'server.py') (Join-Path $dest 'server.py') -Force

$plugins = Join-Path $env:LOCALAPPDATA 'Roblox\Plugins'
New-Item -ItemType Directory -Force $plugins | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'GownoSync.plugin.lua') (Join-Path $plugins 'GownoSync.lua') -Force

$pythonw = (Get-Command pythonw.exe).Source
$cmd = '"{0}" "{1}" "{2}"' -f $pythonw, (Join-Path $dest 'server.py'), $repo
Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'GownoSync' -Value $cmd

# restart the server
Get-CimInstance Win32_Process -Filter "Name='pythonw.exe'" |
    Where-Object { $_.CommandLine -like '*gowno-sync*server.py*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
Start-Process -FilePath $pythonw -ArgumentList @("`"$(Join-Path $dest 'server.py')`"", "`"$repo`"") -WindowStyle Hidden

Write-Host "GownoSync installed. Repo: $repo"
Write-Host "Autostart: $cmd"
