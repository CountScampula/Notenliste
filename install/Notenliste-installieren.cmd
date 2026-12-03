@echo off
rem ======================================================================
rem  Notenliste - Installationshilfe fuer Windows
rem  Sucht einen passenden Browser (Edge, Chrome, Brave, Vivaldi, Chromium)
rem  und installiert die Notenliste als App oder legt Verknuepfungen an.
rem  Braucht keine Administratorrechte, schreibt nur ins eigene Benutzerprofil.
rem ======================================================================
setlocal
set "NL_DIR=%~dp0"
set "NL_SELF=%~f0"

rem Der eigentliche Ablauf steht als PowerShell-Teil unten in dieser Datei.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s = Get-Content -LiteralPath $env:NL_SELF -Raw -Encoding UTF8; $i = $s.IndexOf('#' + '#PS-START#' + '#'); if ($i -lt 0) { exit 1 }; Invoke-Expression $s.Substring($i)"
if errorlevel 1 goto ersatz
exit /b 0

:ersatz
rem ----------------------------------------------------------------------
rem  Ersatzweg, falls PowerShell auf diesem Rechner gesperrt ist:
rem  einfache Startdatei "Notenliste.cmd" auf dem Desktop anlegen.
rem ----------------------------------------------------------------------
echo.
echo  Notenliste - Installationshilfe
echo  ===============================
echo.
echo  PowerShell ist auf diesem Rechner nicht verfuegbar oder gesperrt.
echo  Es wird stattdessen eine einfache Startdatei auf dem Desktop angelegt.
echo.

set "NL_URL=https://countscampula.github.io/Notenliste/"
set "BROWSER="
for %%P in (
  "%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe"
  "%ProgramFiles%\Microsoft\Edge\Application\msedge.exe"
  "%LOCALAPPDATA%\Microsoft\Edge\Application\msedge.exe"
  "%ProgramFiles%\Google\Chrome\Application\chrome.exe"
  "%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe"
  "%LOCALAPPDATA%\Google\Chrome\Application\chrome.exe"
  "%ProgramFiles%\BraveSoftware\Brave-Browser\Application\brave.exe"
  "%LOCALAPPDATA%\BraveSoftware\Brave-Browser\Application\brave.exe"
) do if not defined BROWSER if exist %%P set "BROWSER=%%~P"

if not defined BROWSER (
  echo  Es wurde kein passender Browser gefunden ^(Microsoft Edge oder Google Chrome^).
  echo  Die Notenliste wird jetzt im Standardbrowser geoeffnet.
  start "" "%NL_URL%"
  echo.
  pause
  exit /b 0
)

rem Desktop-Ordner ermitteln (auch wenn er nach OneDrive umgeleitet ist)
set "DESK=%USERPROFILE%\Desktop"
for /f "tokens=2,*" %%A in ('reg query "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" /v Desktop 2^>nul ^| find "Desktop"') do call set "DESK=%%B"
if not exist "%DESK%" set "DESK=%USERPROFILE%\Desktop"

(
  echo @echo off
  echo start "" "%BROWSER%" --app=%NL_URL%
) > "%DESK%\Notenliste.cmd"

if exist "%DESK%\Notenliste.cmd" (
  echo  Fertig: Auf dem Desktop liegt jetzt "Notenliste.cmd".
  echo  Ein Doppelklick darauf startet die Notenliste in einem eigenen Fenster.
  start "" "%BROWSER%" --app=%NL_URL%
) else (
  echo  Die Startdatei konnte nicht angelegt werden.
  echo  Bitte die Notenliste direkt im Browser oeffnen: %NL_URL%
)
echo.
pause
exit /b 0

##PS-START##
# ======================================================================
#  PowerShell-Teil der Installationshilfe (wird von oben gestartet)
# ======================================================================
$ErrorActionPreference = 'Stop'
$AppUrl  = 'https://countscampula.github.io/Notenliste/'
$IconUrl = $AppUrl + 'install/notenliste.ico'
try { $Host.UI.RawUI.WindowTitle = 'Notenliste – Installationshilfe' } catch {}

function Titel {
    Clear-Host
    Write-Host ''
    Write-Host '  Notenliste – Installationshilfe für Windows' -ForegroundColor Cyan
    Write-Host '  ============================================' -ForegroundColor Cyan
    Write-Host ''
}

function Warten {
    Write-Host ''
    [void](Read-Host '  Zum Schließen die Eingabetaste drücken')
}

function Finde-Browser {
    $pf   = $env:ProgramFiles
    $pf86 = ${env:ProgramFiles(x86)}
    $lad  = $env:LOCALAPPDATA
    $kandidaten = @(
        @{ Name = 'Microsoft Edge'; Muster = 'MSEdge*';   Pfade = @("$pf86\Microsoft\Edge\Application\msedge.exe", "$pf\Microsoft\Edge\Application\msedge.exe", "$lad\Microsoft\Edge\Application\msedge.exe") },
        @{ Name = 'Google Chrome';  Muster = 'Chrome*';   Pfade = @("$pf\Google\Chrome\Application\chrome.exe", "$pf86\Google\Chrome\Application\chrome.exe", "$lad\Google\Chrome\Application\chrome.exe") },
        @{ Name = 'Brave';          Muster = 'Brave*';    Pfade = @("$pf\BraveSoftware\Brave-Browser\Application\brave.exe", "$pf86\BraveSoftware\Brave-Browser\Application\brave.exe", "$lad\BraveSoftware\Brave-Browser\Application\brave.exe") },
        @{ Name = 'Vivaldi';        Muster = 'Vivaldi*';  Pfade = @("$lad\Vivaldi\Application\vivaldi.exe", "$pf\Vivaldi\Application\vivaldi.exe") },
        @{ Name = 'Chromium';       Muster = 'Chromium*'; Pfade = @("$lad\Chromium\Application\chrome.exe", "$pf\Chromium\Application\chrome.exe") }
    )
    $gefunden = @()
    foreach ($k in $kandidaten) {
        foreach ($p in $k.Pfade) {
            if ($p -and (Test-Path -LiteralPath $p)) {
                $gefunden += @{ Name = $k.Name; Muster = $k.Muster; Pfad = $p }
                break
            }
        }
    }
    return ,$gefunden
}

function Standardbrowser-Kennung {
    try {
        return (Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice' -ErrorAction Stop).ProgId
    } catch { return '' }
}

function Ordner([string]$art) {
    try {
        $p = [Environment]::GetFolderPath($art)
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    } catch {}
    if ($art -eq 'Desktop') { return Join-Path $env:USERPROFILE 'Desktop' }
    return Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
}

function Symbol-Datei($browser) {
    $ordner = Join-Path $env:LOCALAPPDATA 'Notenliste'
    $ico = Join-Path $ordner 'notenliste.ico'
    try {
        New-Item -ItemType Directory -Force -Path $ordner | Out-Null
        $lokal = ''
        if ($env:NL_DIR) { $lokal = Join-Path $env:NL_DIR 'notenliste.ico' }
        if ($lokal -and (Test-Path -LiteralPath $lokal)) {
            Copy-Item -LiteralPath $lokal -Destination $ico -Force
        } else {
            try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch {}
            Invoke-WebRequest -Uri $IconUrl -OutFile $ico -UseBasicParsing
        }
        if (Test-Path -LiteralPath $ico) { return "$ico,0" }
    } catch {}
    return "$($browser.Pfad),0"
}

function Als-App-Installieren($browser) {
    Titel
    Start-Process -FilePath $browser.Pfad -ArgumentList @('--new-window', ($AppUrl + '?installieren'))
    Write-Host "  Die Notenliste öffnet sich jetzt in $($browser.Name)." -ForegroundColor Green
    Write-Host ''
    Write-Host '  So geht es weiter:'
    Write-Host '   1. Oben auf der Startseite der Notenliste auf „Jetzt installieren“ klicken.'
    Write-Host '   2. Im kleinen Fenster des Browsers mit „Installieren“ bestätigen.'
    Write-Host '   3. Fertig. Die Notenliste hat jetzt ein eigenes Symbol im Startmenü'
    Write-Host '      und startet ab jetzt wie ein normales Programm.'
    Write-Host ''
    Write-Host '  Kein Knopf „Jetzt installieren“ zu sehen?' -ForegroundColor Yellow
    Write-Host '  Dann ist das Installieren von Apps in diesem Browser vermutlich gesperrt.'
    Write-Host '  Starte diese Hilfe dann noch einmal und wähle [2].'
    Warten
}

function Verknuepfungen-Anlegen($browser) {
    Titel
    $symbol  = Symbol-Datei $browser
    $desktop = Ordner 'Desktop'
    $start   = Ordner 'Programs'
    $argumente = "--app=$AppUrl"
    $angelegt = @()

    try {
        $shell = New-Object -ComObject WScript.Shell
        foreach ($ziel in @($desktop, $start)) {
            $lnk = $shell.CreateShortcut((Join-Path $ziel 'Notenliste.lnk'))
            $lnk.TargetPath       = $browser.Pfad
            $lnk.Arguments        = $argumente
            $lnk.WorkingDirectory = Split-Path -Parent $browser.Pfad
            $lnk.IconLocation     = $symbol
            $lnk.Description      = 'Notenliste – Noten erfassen und berechnen'
            $lnk.Save()
            $angelegt += $ziel
        }
    } catch {
        # Verknüpfungen sind gesperrt: einfache Startdatei auf dem Desktop
        try {
            $datei = Join-Path $desktop 'Notenliste.cmd'
            $inhalt = "@echo off`r`nstart `"`" `"$($browser.Pfad)`" $argumente`r`n"
            Set-Content -LiteralPath $datei -Value $inhalt -Encoding ASCII
            $angelegt += "$desktop (als Startdatei Notenliste.cmd)"
        } catch {}
    }

    if ($angelegt.Count -eq 0) {
        Write-Host '  Es konnte leider keine Verknüpfung angelegt werden.' -ForegroundColor Red
        Write-Host "  Öffne die Notenliste direkt im Browser: $AppUrl"
        Warten
        return
    }

    Write-Host '  Fertig! Die Notenliste ist hier zu finden:' -ForegroundColor Green
    foreach ($a in $angelegt) {
        if ($a -eq $start) { Write-Host '   • im Startmenü' } elseif ($a -eq $desktop) { Write-Host '   • auf dem Desktop' } else { Write-Host "   • $a" }
    }
    Write-Host ''
    Write-Host "  Sie startet in $($browser.Name) in einem eigenen Fenster, ohne Tabs und Adressleiste."
    Write-Host ''
    $antwort = Read-Host '  Notenliste jetzt starten? (J/N)'
    if ($antwort -match '^[jJyY]') {
        Start-Process -FilePath $browser.Pfad -ArgumentList @($argumente)
    }
}

try {
    $alle = Finde-Browser
    if ($alle.Count -eq 0) {
        Titel
        Write-Host '  Es wurde kein passender Browser gefunden.' -ForegroundColor Red
        Write-Host '  Die Notenliste braucht Microsoft Edge oder Google Chrome.'
        Write-Host '  Edge ist bei Windows normalerweise dabei. Bitte die IT bzw. den Systembetreuer fragen.'
        Write-Host ''
        Write-Host '  Die Notenliste wird jetzt im Standardbrowser geöffnet.'
        Start-Process $AppUrl
        Warten
        exit 0
    }

    # Ist der Standardbrowser ein passender Browser, wird er genommen, sonst Edge
    $browser = $null
    $kennung = Standardbrowser-Kennung
    foreach ($b in $alle) { if ($kennung -and $kennung -like $b.Muster) { $browser = $b; break } }
    if (-not $browser) { $browser = $alle[0] }

    while ($true) {
        Titel
        Write-Host "  Browser: $($browser.Name)" -ForegroundColor Gray
        Write-Host ''
        Write-Host '  [1] Notenliste als App installieren (empfohlen)'
        Write-Host '      Öffnet die Notenliste. Dort auf „Jetzt installieren“ klicken.'
        Write-Host ''
        Write-Host '  [2] Verknüpfung auf dem Desktop und im Startmenü anlegen'
        Write-Host '      Falls [1] auf diesem Rechner nicht klappt.'
        if ($alle.Count -gt 1) {
            Write-Host ''
            Write-Host '  [B] Anderen Browser wählen'
        }
        Write-Host ''
        Write-Host '  [Q] Beenden'
        Write-Host ''
        $wahl = (Read-Host '  Auswahl').Trim().ToUpper()

        if ($wahl -eq '1') { Als-App-Installieren $browser; exit 0 }
        elseif ($wahl -eq '2') { Verknuepfungen-Anlegen $browser; exit 0 }
        elseif ($wahl -eq 'B' -and $alle.Count -gt 1) {
            Titel
            for ($n = 0; $n -lt $alle.Count; $n++) { Write-Host "  [$($n + 1)] $($alle[$n].Name)" }
            Write-Host ''
            $nr = Read-Host '  Nummer des Browsers'
            $zahl = 0
            if ([int]::TryParse($nr, [ref]$zahl) -and $zahl -ge 1 -and $zahl -le $alle.Count) { $browser = $alle[$zahl - 1] }
        }
        elseif ($wahl -eq 'Q') { exit 0 }
    }
} catch {
    Write-Host ''
    Write-Host "  Es ist ein Fehler aufgetreten: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "  Die Notenliste ist immer auch direkt im Browser erreichbar: $AppUrl"
    Warten
    exit 0
}
