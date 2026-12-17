# Installs or repairs GownoSync: Studio auto-updates from the repo files (e.g. after git pull).
#  - points autostart directly at tools/studio-sync/server.py in the repo (and updates ~/.gowno-sync if present)
#  - installs the latest GownoSync.lua plugin (localhost) into %LOCALAPPDATA%\Roblox\Plugins
#  - restarts the server and verifies http://localhost:34873 responds HTTP 200
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$server = Join-Path $PSScriptRoot 'server.py'

# Keep legacy ~/.gowno-sync/server.py up to date too if it already exists
$legacyDest = Join-Path $HOME '.gowno-sync'
if (Test-Path (Join-Path $legacyDest 'server.py')) {
    Copy-Item $server (Join-Path $legacyDest 'server.py') -Force
}

$plugins = Join-Path $env:LOCALAPPDATA 'Roblox\Plugins'
New-Item -ItemType Directory -Force $plugins | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'GownoSync.plugin.lua') (Join-Path $plugins 'GownoSync.lua') -Force

function Resolve-PythonW {
    $pw = Get-Command pythonw.exe -ErrorAction SilentlyContinue
    if ($pw -and $pw.Source -notlike '*\WindowsApps\*') {
        return $pw.Source
    }
    foreach ($cand in @('python', 'python3')) {
        $p = Get-Command $cand -ErrorAction SilentlyContinue
        if ($p -and $p.Source -notlike '*\WindowsApps\*') {
            $dir = Split-Path $p.Source
            $sibling = Join-Path $dir 'pythonw.exe'
            if (Test-Path $sibling) { return $sibling }
            return $p.Source
        }
    }
    $py = Get-Command py.exe -ErrorAction SilentlyContinue
    if ($py) {
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $exe = (& $py.Source -3 -c "import sys; print(sys.executable)" 2>$null)
            if ($LASTEXITCODE -eq 0 -and $exe) {
                $exe = $exe.Trim()
                $sibling = Join-Path (Split-Path $exe) 'pythonw.exe'
                if (Test-Path $sibling) { return $sibling }
                return $exe
            }
        } catch {} finally {
            $ErrorActionPreference = $prev
        }
    }
    throw "Nie znaleziono Pythona 3 (pythonw.exe / python.exe). Zainstaluj Python 3 z python.org albo uruchom play.bat."
}

$pythonw = Resolve-PythonW
$cmd = '"{0}" "{1}" "{2}"' -f $pythonw, $server, $repo
Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'GownoSync' -Value $cmd

# Stop any running GownoSync server (legacy ~/.gowno-sync or repo tools/studio-sync)
Get-CimInstance Win32_Process -Filter "Name='pythonw.exe' OR Name='python.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*gowno-sync*server.py*' -or $_.CommandLine -like '*studio-sync*server.py*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Start-Process -FilePath $pythonw -ArgumentList @("`"$server`"", "`"$repo`"") -WindowStyle Hidden

Write-Host "Repo:    $repo"
Write-Host "Server:  $server"
Write-Host "Plugin:  $(Join-Path $plugins 'GownoSync.lua')"

# Smoke-test localhost:34873
$ok = $false
for ($i = 0; $i -lt 5; $i++) {
    Start-Sleep -Milliseconds 300
    try {
        $resp = Invoke-WebRequest -Uri 'http://localhost:34873/state?since=init' -UseBasicParsing -TimeoutSec 3
        if ($resp.StatusCode -eq 200) {
            $ok = $true
            break
        }
    } catch {}
}

if ($ok) {
    Write-Host ""
    Write-Host "OK! GownoSync zaktualizowany (localhost:34873). Zrestartuj teraz Roblox Studio." -ForegroundColor Green
} else {
    Write-Warning "Plugin zostal podmieniony, ale serwer nie odpowiedzial jeszcze na localhost:34873. Zrestartuj PC lub odpal play.bat."
}
