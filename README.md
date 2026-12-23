# Notenliste

Web-App zum Erfassen und Berechnen von Noten (Schulaufgaben, Kurzarbeiten/Stegreifaufgaben, mündliche Noten, Ersatzprüfung).
Alle Noten bleiben auf dem Gerät der Lehrkraft – dieses Repository enthält nur das Programm, keine Daten.

Zusätzlich: `bewertungsbogen.html` – eigenständiger Bewertungsbogen mit Wortgutachten (1–3 Teilaufgaben, optional Zweitkorrektur) ohne Klassenlisten; Schüler werden als Liste eingefügt.

## Installation für Kolleginnen und Kollegen
Anleitung für Windows, Mac und iPad: `install/index.html` (online unter `https://countscampula.github.io/Notenliste/install/`).
Für Windows liegt dort `Notenliste-Installationshilfe.zip` mit `Notenliste-installieren.cmd`: Das Skript sucht einen Chromium-Browser (Edge, Chrome, Brave, Vivaldi, Chromium), öffnet die Notenliste zum Installieren oder legt Verknüpfungen im App-Modus (`--app=`) auf Desktop und im Startmenü an. Keine Administratorrechte nötig.
Nach einer Änderung an `install/Notenliste-installieren.cmd` die ZIP-Datei neu packen (cmd, notenliste.ico, LIESMICH.txt).

## Mac-App (`mac/`)
Native Hülle (Swift, WKWebView) um die Web-App: lädt `https://countscampula.github.io/Notenliste/` (Updates automatisch, offline mit zuletzt geladener Version), speichert die Datendatei direkt, druckt, lädt in den Downloads-Ordner und entsperrt mit **Touch ID** (Datenschlüssel im macOS-Schlüsselbund, nur auf diesem Mac).
Bauen auf einem Mac mit Xcode oder den Command Line Tools: `./mac/build.sh` → `mac/build/Notenliste-Mac.dmg`. GitHub Actions baut sie bei Änderungen in `mac/` automatisch (Workflow „Mac-App bauen“) und stellt sie auf `main` unter Releases → `mac-app` bereit.
Die App ist nicht von Apple beglaubigt: Beim ersten Start unter Systemeinstellungen → Datenschutz & Sicherheit → „Dennoch öffnen“ wählen.

## Verschlüsselung
Unter „Daten & Einstellungen → Verschlüsselung“ lässt sich die Datendatei mit einem Passwort verschlüsseln (AES-256-GCM, Schlüssel aus dem Passwort per PBKDF2-SHA-256 mit 600.000 Durchläufen). Verschlüsselt werden Datendatei, Kopien, tägliche Sicherungen und der Speicher im Browser; beim Start fragt die App nach dem Passwort.

Zusätzlich können Passkeys bzw. Sicherheitsschlüssel (Face ID, Touch ID, Windows Hello, YubiKey) hinterlegt werden (WebAuthn mit PRF-Erweiterung). Das funktioniert nur über eine https-Adresse wie GitHub Pages und ist an diese Adresse gebunden. Das Passwort bleibt immer als Rückfallebene.

Ohne Passwort bzw. Passkey lassen sich verschlüsselte Daten **nicht** wiederherstellen.

## Veröffentlichen (GitHub Pages)
1. Alle Dateien dieses Ordners in das Repository hochladen (Hauptebene).
2. Settings → Pages → „Deploy from a branch“ → Branch `main`, Ordner `/ (root)` → Save.
3. Nach 1–2 Minuten ist die App unter `https://<benutzername>.github.io/<repository>/` erreichbar.

## Update veröffentlichen
1. Neue `index.html` hochladen.
2. In `sw.js` die Zeile `const VERSION = 'notenliste-v1';` hochzählen (v2, v3 …).
Die Geräte laden die neue Version im Hintergrund; sie ist beim nächsten Start aktiv.

## Wichtig
Niemals Schülerlisten, Schuljahrespakete (.nta) oder Sicherungen in dieses Repository hochladen – es ist öffentlich.
