# Wellensystem - Installer fuer Windows (wird von install.bat gestartet)
param(
    [string]$GameDir = "",
    [switch]$Uninstall,
    [switch]$Offline
)

$ErrorActionPreference = "Stop"
$ModName = "Wellensystem"
$ModSrc = Join-Path $PSScriptRoot "mod\$ModName"

Write-Host "=========================================="
Write-Host "  Wellensystem - Titanfall 2 Northstar Mod"
Write-Host "=========================================="

function Test-TF2Dir([string]$dir) {
    return ($dir -and (Test-Path (Join-Path $dir "Titanfall2.exe")))
}

function Find-GameDir {
    $candidates = New-Object System.Collections.Generic.List[string]

    # Steam
    $steamPaths = @()
    foreach ($key in @("HKLM:\SOFTWARE\WOW6432Node\Valve\Steam", "HKLM:\SOFTWARE\Valve\Steam", "HKCU:\SOFTWARE\Valve\Steam")) {
        try {
            $p = (Get-ItemProperty -Path $key -ErrorAction Stop)
            if ($p.InstallPath) { $steamPaths += $p.InstallPath }
            if ($p.SteamPath) { $steamPaths += ($p.SteamPath -replace "/", "\") }
        } catch {}
    }
    $steamPaths += "C:\Program Files (x86)\Steam"
    foreach ($steam in ($steamPaths | Select-Object -Unique)) {
        $candidates.Add((Join-Path $steam "steamapps\common\Titanfall2"))
        $vdf = Join-Path $steam "steamapps\libraryfolders.vdf"
        if (Test-Path $vdf) {
            foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s*"([^"]+)"')) {
                $lib = $m.Groups[1].Value -replace "\\\\", "\"
                $candidates.Add((Join-Path $lib "steamapps\common\Titanfall2"))
            }
        }
    }

    # EA App / Origin
    foreach ($key in @("HKLM:\SOFTWARE\Respawn\Titanfall2", "HKLM:\SOFTWARE\WOW6432Node\Respawn\Titanfall2")) {
        try {
            $p = Get-ItemProperty -Path $key -ErrorAction Stop
            if ($p."Install Dir") { $candidates.Add($p."Install Dir") }
        } catch {}
    }
    $candidates.Add("C:\Program Files\EA Games\Titanfall2")
    $candidates.Add("C:\Program Files (x86)\Origin Games\Titanfall2")

    foreach ($c in $candidates) {
        if (Test-TF2Dir $c) { return $c }
    }
    return $null
}

if (-not (Test-TF2Dir $GameDir)) {
    Write-Host "Suche Titanfall 2 ..."
    $GameDir = Find-GameDir
}

if (-not (Test-TF2Dir $GameDir)) {
    Write-Host ""
    Write-Host "Titanfall 2 wurde nicht automatisch gefunden."
    $GameDir = (Read-Host "Bitte den Titanfall-2-Ordner eingeben (dort liegt Titanfall2.exe)").Trim('"')
    if (-not (Test-TF2Dir $GameDir)) {
        Write-Host "FEHLER: In '$GameDir' liegt keine Titanfall2.exe." -ForegroundColor Red
        exit 1
    }
}

Write-Host "Titanfall 2 gefunden: $GameDir"

$ProfileDir = Join-Path $GameDir "R2Northstar"
$ModsDir = Join-Path $ProfileDir "mods"
$Target = Join-Path $ModsDir $ModName

if (-not (Test-Path (Join-Path $GameDir "NorthstarLauncher.exe"))) {
    Write-Host ""
    Write-Host "WARNUNG: Northstar scheint nicht installiert zu sein." -ForegroundColor Yellow
    Write-Host "         Installiere zuerst Northstar (z. B. mit dem Mod-Manager 'FlightCore')."
    $ans = Read-Host "Trotzdem fortfahren? (j/N)"
    if ($ans -notmatch '^[jJyY]') { exit 1 }
}

function Get-ModVersion([string]$dir) {
    try { return (Get-Content (Join-Path $dir "mod.json") -Raw | ConvertFrom-Json).Version } catch { return "?" }
}

# Alle installierten Kopien der Mod finden (auch falls der Ordner anders heisst)
function Find-Installed {
    $result = @()
    if (Test-Path $ModsDir) {
        foreach ($d in Get-ChildItem -Path $ModsDir -Directory) {
            $json = Join-Path $d.FullName "mod.json"
            if (Test-Path $json) {
                if ((Get-Content $json -Raw) -match ('"Name"\s*:\s*"' + $ModName + '"')) { $result += $d.FullName }
            }
        }
    }
    return $result
}

if ($Uninstall) {
    $found = Find-Installed
    if ($found.Count -gt 0) {
        foreach ($d in $found) { Remove-Item -Recurse -Force $d; Write-Host "Mod entfernt: $d" }
    } else {
        Write-Host "Mod war nicht installiert."
    }
    exit 0
}

# Neueste Version von GitHub holen (falls neuer als die im Archiv)
$GithubRepo = "hubi-star/Wellensystem"
if (-not $Offline) {
    try {
        Write-Host "Pruefe auf neue Version (github.com/$GithubRepo) ..."
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        # Versionsnummer direkt aus der mod.json im Repository lesen
        $remote = Invoke-RestMethod -Uri "https://raw.githubusercontent.com/$GithubRepo/main/mod/$ModName/mod.json" -TimeoutSec 15 -Headers @{ "User-Agent" = "Wellensystem-Installer" }
        $tag = [string]$remote.Version
        # mehrere Adressen, falls eine gerade nicht erreichbar ist
        $downloadUrls = @(
            "https://raw.githubusercontent.com/$GithubRepo/main/dist/Wellensystem-Mod.zip",
            "https://codeload.github.com/$GithubRepo/zip/refs/heads/main",
            "https://github.com/$GithubRepo/archive/refs/heads/main.zip"
        )
        $localVersion = "0.0.0"
        if (Test-Path (Join-Path $ModSrc "mod.json")) { $localVersion = Get-ModVersion $ModSrc }
        if ($tag -and ([version]$tag -gt [version]$localVersion)) {
            Write-Host "Neuere Version $tag gefunden (Archiv: $localVersion) - lade herunter ..."
            $tmp = Join-Path ([IO.Path]::GetTempPath()) ("wellensystem_" + [guid]::NewGuid())
            New-Item -ItemType Directory -Path $tmp | Out-Null
            $n = 0
            $done = $false
            foreach ($url in $downloadUrls) {
                $n++
                if ($n -gt 1) { Write-Host "  ... versuche Ausweichadresse $n von 3" }
                try {
                    $zip = Join-Path $tmp "mod$n.zip"
                    $out = Join-Path $tmp "x$n"
                    Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -TimeoutSec 120
                    Expand-Archive -Path $zip -DestinationPath $out -Force
                    $found = Get-ChildItem -Path $out -Recurse -Filter "mod.json" | Where-Object { $_.Directory.Name -eq $ModName -and $_.Directory.Parent.Name -eq "mod" } | Select-Object -First 1
                    if (-not $found) { continue }
                    $v = Get-ModVersion $found.Directory.FullName
                    if ([version]$v -lt [version]$tag) { continue } # veraltete Kopie
                    $ModSrc = $found.Directory.FullName
                    Write-Host "Verwende Version $v von GitHub."
                    $done = $true
                    break
                } catch { }
            }
            if (-not $done) { Write-Host "(Download fehlgeschlagen)" }
        } else {
            Write-Host "Archiv ist aktuell (Version $localVersion)."
        }
    } catch {
        Write-Host "(GitHub nicht erreichbar oder Fehler)"
    }
}

if (-not (Test-Path (Join-Path $ModSrc "mod.json"))) {
    Write-Host ""
    Write-Host "FEHLER: Die Mod konnte nicht von GitHub geladen werden." -ForegroundColor Red
    Write-Host "  - Besteht eine Internetverbindung?"
    Write-Host "  - Oft hilft es, den Installer nach einer Minute nochmal zu starten."
    Write-Host "Es wurde nichts veraendert, eine schon installierte Version bleibt erhalten."
    exit 1
}

$NewVersion = Get-ModVersion $ModSrc

# Alte Version(en) entfernen
foreach ($d in (Find-Installed)) {
    Write-Host ("Alte Version " + (Get-ModVersion $d) + " gefunden -> wird geloescht: " + $d)
    Remove-Item -Recurse -Force $d
}

New-Item -ItemType Directory -Force -Path $ModsDir | Out-Null
Copy-Item -Recurse -Path $ModSrc -Destination $Target
if (-not (Test-Path (Join-Path $Target "mod.json"))) {
    Write-Host "FEHLER: Kopieren fehlgeschlagen." -ForegroundColor Red
    exit 1
}

# Mod in enabledmods.json aktivieren, falls sie dort deaktiviert ist
$enabled = Join-Path $ProfileDir "enabledmods.json"
if (Test-Path $enabled) {
    $txt = Get-Content $enabled -Raw
    $new = [regex]::Replace($txt, "(`"$ModName`"\s*:\s*)false", '${1}true')
    if ($new -ne $txt) { Set-Content -Path $enabled -Value $new -NoNewline }
}

Write-Host ""
Write-Host "Fertig! Version $NewVersion installiert nach:" -ForegroundColor Green
Write-Host "  $Target"
Write-Host ""
Write-Host "So spielst du:"
Write-Host "  1. Titanfall 2 mit Northstar starten (bei einem Update: Spiel komplett neu starten)"
Write-Host "  2. 'Private Match erstellen'"
Write-Host "  3. Unter 'PvE' den Modus 'Wellensystem: Endlos' oder 'Wellensystem: 10 Wellen + Boss' waehlen"
Write-Host "  4. Karte waehlen und starten"
