# Zero-HTTP 1-click launcher for Projekt G.O.W.N.O:
# 1. Updates branch main from origin (if online)
# 2. Builds a fresh Projekt-G.O.W.N.O.rbxlx directly from src/ (via rojo or build_place.py)
# 3. Opens the built .rbxlx directly in Roblox Studio
$ErrorActionPreference = 'Stop'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location $repo

# Update git main cleanly without treating git's stderr progress output as a terminating error
$prevEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
try {
    $branch = (& git rev-parse --abbrev-ref HEAD 2>$null).Trim()
    if ($LASTEXITCODE -eq 0 -and $branch -and $branch -ne 'main') {
        Write-Host "[play] Switching branch $branch -> main..."
        & git checkout main
    }
    Write-Host "[play] Pulling latest origin/main..."
    & git pull origin main
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "git pull returned exit code $LASTEXITCODE - building from local files."
    }
} catch {
    Write-Warning "git update failed ($_) - building from local files."
} finally {
    $ErrorActionPreference = $prevEap
}

$shortSha = 'local'
try {
    $shaOut = & git rev-parse --short HEAD 2>$null
    if ($LASTEXITCODE -eq 0 -and $shaOut) {
        $shortSha = $shaOut.Trim()
    }
    $headLine = & git log -1 --oneline 2>$null
    if ($LASTEXITCODE -eq 0 -and $headLine) {
        Write-Host "[play] Commit: $headLine"
    }
} catch {}

# Clean up any unlocked fallback .rbxlx files from previous runs
Get-ChildItem -Path $repo -Filter 'Projekt-G.O.W.N.O-*.rbxlx' -ErrorAction SilentlyContinue | ForEach-Object {
    try {
        Remove-Item $_.FullName -Force -ErrorAction Stop
    } catch {}
}

function Test-FileWritable([string]$Path) {
    if (-not (Test-Path $Path)) {
        return $true
    }
    try {
        $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        $fs.Close()
        return $true
    } catch {
        return $false
    }
}

$out = Join-Path $repo 'Projekt-G.O.W.N.O.rbxlx'
if (-not (Test-FileWritable $out)) {
    $out = Join-Path $repo ("Projekt-G.O.W.N.O-$shortSha.rbxlx")
    if (-not (Test-FileWritable $out)) {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $out = Join-Path $repo ("Projekt-G.O.W.N.O-$shortSha-$stamp.rbxlx")
    }
}

$rojo = Get-Command rojo -ErrorAction SilentlyContinue
if ($rojo) {
    Write-Host "[play] Building with Rojo -> $out"
    & $rojo.Source build -o $out
    if ($LASTEXITCODE -ne 0) {
        throw "rojo build failed with exit code $LASTEXITCODE"
    }
} else {
    $pyCmd = $null
    $pyPrefix = @()
    $candidates = @(
        @{ cmd = 'python'; prefix = @() },
        @{ cmd = 'py'; prefix = @('-3') },
        @{ cmd = 'python3'; prefix = @() }
    )
    foreach ($c in $candidates) {
        $found = Get-Command $c.cmd -ErrorAction SilentlyContinue
        if (-not $found) { continue }
        # Skip empty WindowsApps Store alias stubs cleanly by verifying --version exits 0
        $pPrev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $verArgs = @($c.prefix) + @('--version')
            $null = & $found.Source @verArgs 2>$null
            if ($LASTEXITCODE -eq 0) {
                $pyCmd = $found.Source
                $pyPrefix = $c.prefix
                break
            }
        } catch {} finally {
            $ErrorActionPreference = $pPrev
        }
    }
    if (-not $pyCmd) {
        throw "Neither 'rojo' nor a working Python 3 was found on PATH. Install Python 3 or Rojo to build the .rbxlx."
    }
    $builder = Join-Path $PSScriptRoot 'build_place.py'
    $buildArgs = @($pyPrefix) + @('-B', $builder, '--repo', $repo, '-o', $out)
    Write-Host "[play] Building with build_place.py -> $out"
    & $pyCmd @buildArgs
    if ($LASTEXITCODE -ne 0) {
        throw "build_place.py failed with exit code $LASTEXITCODE"
    }
}

Write-Host "[play] Opening $out in Roblox Studio (commit $shortSha)..."
Start-Process -FilePath $out
Write-Host "[play] Ready: $(Split-Path -Leaf $out) @ $shortSha"
