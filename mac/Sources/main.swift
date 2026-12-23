// Notenliste für macOS – native Hülle um die Web-App (WKWebView).
// Lädt https://countscampula.github.io/Notenliste/ (Updates kommen automatisch) und stellt über die Brücke
// „datei“ bereit: Datendatei öffnen/anlegen/lesen/schreiben, Downloads, Drucken und Touch ID (Schlüsselbund).
import Cocoa
import WebKit
import LocalAuthentication
import Security
import UniformTypeIdentifiers

let APP_HOST = "countscampula.github.io"
let APP_PFAD = "/Notenliste"
let HUELLE_VERSION = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"

/// Start-Adresse; zum Testen änderbar: defaults write de.countscampula.notenliste startURL "http://…"
var startURL: URL {
    if let s = UserDefaults.standard.string(forKey: "startURL"), let u = URL(string: s) { return u }
    return URL(string: "https://\(APP_HOST)\(APP_PFAD)/")!
}

func gehoertZurApp(_ url: URL) -> Bool {
    if let s = url.scheme, ["about", "blob", "data", "file"].contains(s) { return true }
    if url.host == startURL.host && url.port == startURL.port { return true }
    return url.host == APP_HOST && url.path.hasPrefix(APP_PFAD)
}

// MARK: - Offline-Kopie

enum Offline {
    static var ordner: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notenliste", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static var datei: URL { ordner.appendingPathComponent("offline-index.html") }

    /// Aktuelle index.html im Hintergrund holen und für den Start ohne Internet ablegen
    static func aktualisieren() {
        var req = URLRequest(url: startURL.appendingPathComponent("index.html"))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 30
        URLSession.shared.dataTask(with: req) { data, resp, _ in
            guard let data = data, (resp as? HTTPURLResponse)?.statusCode == 200,
                  let text = String(data: data, encoding: .utf8), text.contains("const APP_VERSION") else { return }
            try? data.write(to: datei, options: .atomic)
        }.resume()
    }

    static func html() -> String? {
        if let t = try? String(contentsOf: datei, encoding: .utf8) { return t }
        if let u = Bundle.main.url(forResource: "offline-index", withExtension: "html") { return try? String(contentsOf: u, encoding: .utf8) }
        return nil
    }
}

// MARK: - Schlüsselbund + Touch ID

enum Schluesselbund {
    static let dienst = "de.countscampula.notenliste.schluessel"

    static func biometrie() -> Bool {
        var f: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &f)
    }
    static func pruefbar() -> Bool {
        var f: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &f)
    }

    /// Touch ID (oder Apple Watch / Mac-Passwort als Rückfall) abfragen
    static func bestaetigen(_ grund: String, _ fertig: @escaping (String?) -> Void) {
        let ctx = LAContext()
        ctx.localizedCancelTitle = "Abbrechen"
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: grund) { ok, fehler in
            DispatchQueue.main.async {
                if ok { fertig(nil); return }
                let code = (fehler as? LAError)?.code
                if code == .userCancel || code == .appCancel || code == .systemCancel || code == .userFallback {
                    fertig("Abgebrochen.")
                } else {
                    fertig(fehler?.localizedDescription ?? "Touch ID nicht verfügbar.")
                }
            }
        }
    }

    static func basis(_ id: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: dienst, kSecAttrAccount as String: id]
    }
    static func hat(_ id: String) -> Bool {
        var q = basis(id)
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        return SecItemCopyMatching(q as CFDictionary, nil) == errSecSuccess
    }
    static func speichern(_ id: String, _ wert: Data) -> String? {
        loeschen()
        var q = basis(id)
        q[kSecValueData as String] = wert
        q[kSecAttrLabel as String] = "Notenliste – Schlüssel für Touch ID"
        q[kSecAttrDescription as String] = "Datenschlüssel der Notenliste"
        let st = SecItemAdd(q as CFDictionary, nil)
        return st == errSecSuccess ? nil : "Schlüsselbund-Fehler \(st): \(SecCopyErrorMessageString(st, nil) as String? ?? "")"
    }
    static func holen(_ id: String) -> Data? {
        var q = basis(id)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var erg: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &erg) == errSecSuccess else { return nil }
        return erg as? Data
    }
    static func loeschen() {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: dienst]
        SecItemDelete(q as CFDictionary)
    }
}

// MARK: - Datendatei

enum Datendatei {
    static let schluesselLesezeichen = "datendatei.lesezeichen"
    static let schluesselPfad = "datendatei.pfad"

    static func merken(_ url: URL) {
        if let b = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(b, forKey: schluesselLesezeichen)
        }
        UserDefaults.standard.set(url.path, forKey: schluesselPfad)
    }
    static func vergessen() {
        UserDefaults.standard.removeObject(forKey: schluesselLesezeichen)
        UserDefaults.standard.removeObject(forKey: schluesselPfad)
    }
    /// Lesezeichen folgt der Datei auch nach Umbenennen/Verschieben; sonst der gespeicherte Pfad
    static func url() -> URL? {
        if let b = UserDefaults.standard.data(forKey: schluesselLesezeichen) {
            var alt = false
            if let u = try? URL(resolvingBookmarkData: b, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &alt),
               FileManager.default.fileExists(atPath: u.path) {
                if alt { merken(u) }
                return u
            }
        }
        if let p = UserDefaults.standard.string(forKey: schluesselPfad) { return URL(fileURLWithPath: p) }
        return nil
    }

    static func lesen(_ url: URL) throws -> String {
        var fehler: NSError?, text: String?, innen: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &fehler) { u in
            do { text = try String(contentsOf: u, encoding: .utf8) } catch { innen = error }
        }
        if let f = fehler ?? (innen as NSError?) { throw f }
        return text ?? ""
    }
    static func schreiben(_ url: URL, _ text: String) throws {
        var fehler: NSError?, innen: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: [.forReplacing], error: &fehler) { u in
            do { try Data(text.utf8).write(to: u, options: .atomic) } catch { innen = error }
        }
        if let f = fehler ?? (innen as NSError?) { throw f }
    }
}

func downloadZiel(_ name: String) -> URL {
    let ordner = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    let sauber = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    var ziel = ordner.appendingPathComponent(sauber.isEmpty ? "Download" : sauber)
    let stamm = ziel.deletingPathExtension().lastPathComponent, endung = ziel.pathExtension
    var n = 2
    while FileManager.default.fileExists(atPath: ziel.path) {
        ziel = ordner.appendingPathComponent(endung.isEmpty ? "\(stamm) \(n)" : "\(stamm) \(n).\(endung)")
        n += 1
    }
    return ziel
}
func downloadMelden(_ url: URL) {
    // lässt den Downloads-Stapel im Dock hüpfen, wie bei Safari
    DistributedNotificationCenter.default().post(name: .init("com.apple.DownloadFileFinished"), object: url.path)
}

// MARK: - Fenster mit Web-Ansicht

final class Hauptfenster: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
    let fenster: NSWindow
    let web: WKWebView
    private var offlineGeladen = false
    private var druckAntwort: (() -> Void)?

    override init() {
        let conf = WKWebViewConfiguration()
        conf.websiteDataStore = .default()
        conf.applicationNameForUserAgent = "NotenlisteMac/\(HUELLE_VERSION)"
        conf.preferences.javaScriptCanOpenWindowsAutomatically = true
        conf.preferences.setValue(true, forKey: "developerExtrasEnabled")
        let uc = WKUserContentController()
        // window.print() (z. B. im eigenständigen Bewertungsbogen) über die App drucken
        uc.addUserScript(WKUserScript(source: """
            window.print = function(){ try{ window.webkit.messageHandlers.datei.postMessage({id:0, aktion:'drucken'}); }catch(e){} };
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        conf.userContentController = uc

        web = WKWebView(frame: .zero, configuration: conf)
        web.allowsBackForwardNavigationGestures = false
        web.allowsMagnification = true
        if #available(macOS 13.3, *) { web.isInspectable = true }

        let mitte = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1400, height: 900)
        let gr = NSSize(width: min(1320, mitte.width - 40), height: min(900, mitte.height - 40))
        fenster = NSWindow(contentRect: NSRect(origin: .zero, size: gr),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable],
                           backing: .buffered, defer: false)
        super.init()
        uc.add(self, name: "datei")
        web.navigationDelegate = self
        web.uiDelegate = self

        fenster.isReleasedWhenClosed = false
        fenster.title = "Notenliste"
        fenster.minSize = NSSize(width: 720, height: 500)
        fenster.contentView = web
        fenster.center()
        fenster.setFrameAutosaveName("Notenliste-Hauptfenster")
        fenster.delegate = self
        fenster.tabbingMode = .disallowed
        fenster.makeKeyAndOrderFront(nil)

        laden()
    }

    func laden() {
        offlineGeladen = false
        var req = URLRequest(url: startURL)
        req.cachePolicy = .useProtocolCachePolicy
        web.load(req)
    }
    func neuLaden() {
        if offlineGeladen { laden() } else { web.reloadFromOrigin() }
    }

    // Schließen = Beenden; das Fenster bleibt bis dahin offen, damit noch gespeichert werden kann
    func windowShouldClose(_ sender: NSWindow) -> Bool { NSApp.terminate(nil); return false }

    // MARK: Navigation

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { decisionHandler(.download); return }
        guard let url = action.request.url else { decisionHandler(.allow); return }
        if gehoertZurApp(url) { decisionHandler(.allow); return }
        if let s = url.scheme, ["http", "https", "mailto", "tel"].contains(s) {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(response.canShowMIMEType ? .allow : .download)
    }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if !offlineGeladen { Offline.aktualisieren() }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let e = error as NSError
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled { return }
        // ohne Internet: zuletzt geladene Version anzeigen (gleiche Adresse → gleicher Browserspeicher)
        if !offlineGeladen, let html = Offline.html() {
            offlineGeladen = true
            webView.loadHTMLString(html, baseURL: startURL)
            return
        }
        let a = NSAlert()
        a.messageText = "Notenliste konnte nicht geladen werden"
        a.informativeText = "Beim ersten Start braucht die App eine Internetverbindung. Danach funktioniert sie auch offline.\n\n\(e.localizedDescription)"
        a.addButton(withTitle: "Erneut versuchen")
        a.addButton(withTitle: "Beenden")
        if a.runModal() == .alertFirstButtonReturn { laden() } else { NSApp.terminate(nil) }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    // MARK: Downloads (z. B. Excel-Export, Sicherungskopien)

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        completionHandler(downloadZiel(suggestedFilename))
    }
    func downloadDidFinish(_ download: WKDownload) {
        if let u = download.progress.fileURL { downloadMelden(u) }
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        meldung("Download fehlgeschlagen", error.localizedDescription)
    }

    // MARK: Fenster, Dateiauswahl, Meldungen aus JavaScript

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url {
            if gehoertZurApp(url), url.scheme != "about" { webView.load(action.request) } else { NSWorkspace.shared.open(url) }
        }
        return nil
    }
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let p = NSOpenPanel()
        p.allowsMultipleSelection = parameters.allowsMultipleSelection
        p.canChooseDirectories = parameters.allowsDirectories
        p.canChooseFiles = true
        p.beginSheetModal(for: fenster) { r in completionHandler(r == .OK ? p.urls : nil) }
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = NSAlert(); a.messageText = "Notenliste"; a.informativeText = message
        a.beginSheetModal(for: fenster) { _ in completionHandler() }
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = NSAlert(); a.messageText = "Notenliste"; a.informativeText = message
        a.addButton(withTitle: "OK"); a.addButton(withTitle: "Abbrechen")
        a.beginSheetModal(for: fenster) { r in completionHandler(r == .alertFirstButtonReturn) }
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let a = NSAlert(); a.messageText = "Notenliste"; a.informativeText = prompt
        let feld = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24)); feld.stringValue = defaultText ?? ""
        a.accessoryView = feld
        a.addButton(withTitle: "OK"); a.addButton(withTitle: "Abbrechen")
        a.beginSheetModal(for: fenster) { r in completionHandler(r == .alertFirstButtonReturn ? feld.stringValue : nil) }
    }
    func meldung(_ titel: String, _ text: String) {
        let a = NSAlert(); a.messageText = titel; a.informativeText = text
        a.beginSheetModal(for: fenster, completionHandler: nil)
    }

    // MARK: Brücke „datei“ (Gegenstück zu nativ(...) in index.html)

    func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let d = message.body as? [String: Any], let aktion = d["aktion"] as? String else { return }
        let id = (d["id"] as? NSNumber)?.intValue ?? 0
        let antwort: (String?, Any?) -> Void = { [weak self] fehler, wert in self?.antworten(id, fehler, wert) }
        let text = d["text"] as? String ?? ""

        switch aktion {
        case "faehig":
            antwort(nil, ["mac": true, "version": HUELLE_VERSION,
                          "schluesselbund": Schluesselbund.pruefbar(), "biometrie": Schluesselbund.biometrie()])

        case "info":
            antwort(nil, Datendatei.url().map { $0.lastPathComponent })

        case "neu":
            let p = NSSavePanel()
            p.nameFieldStringValue = d["name"] as? String ?? "Notenliste_Daten.json"
            p.allowedContentTypes = [.json]
            p.canCreateDirectories = true
            p.message = "Wo soll die Datendatei der Notenliste liegen? (z. B. in OneDrive, iCloud Drive oder auf der NAS)"
            p.beginSheetModal(for: fenster) { r in
                guard r == .OK, let u = p.url else { antwort("abgebrochen", nil); return }
                do { try Datendatei.schreiben(u, text); Datendatei.merken(u); antwort(nil, u.lastPathComponent) }
                catch { antwort(error.localizedDescription, nil) }
            }

        case "oeffnen":
            let p = NSOpenPanel()
            p.allowedContentTypes = [.json]
            p.allowsMultipleSelection = false
            p.message = "Datendatei der Notenliste auswählen (Notenliste_Daten.json)"
            p.beginSheetModal(for: fenster) { r in
                guard r == .OK, let u = p.url else { antwort("abgebrochen", nil); return }
                Datendatei.merken(u); antwort(nil, u.lastPathComponent)
            }

        case "lesen":
            guard let u = Datendatei.url() else { antwort("Keine Datendatei verbunden.", nil); return }
            DispatchQueue.global(qos: .userInitiated).async {
                do { let t = try Datendatei.lesen(u); DispatchQueue.main.async { antwort(nil, t) } }
                catch { DispatchQueue.main.async { antwort(error.localizedDescription, nil) } }
            }

        case "schreiben":
            guard let u = Datendatei.url() else { antwort("Keine Datendatei verbunden.", nil); return }
            DispatchQueue.global(qos: .userInitiated).async {
                do { try Datendatei.schreiben(u, text); DispatchQueue.main.async { antwort(nil, true) } }
                catch { DispatchQueue.main.async { antwort(error.localizedDescription, nil) } }
            }

        case "trennen":
            Datendatei.vergessen(); antwort(nil, true)

        case "teilen":   // „Herunterladen“ → in den Downloads-Ordner wie im Browser
            let ziel = downloadZiel(d["name"] as? String ?? "Notenliste.json")
            do { try Data(text.utf8).write(to: ziel, options: .atomic); downloadMelden(ziel); antwort(nil, ziel.lastPathComponent) }
            catch { antwort(error.localizedDescription, nil) }

        case "drucken":
            drucken(hoch: (d["hoch"] as? Bool) ?? false) { antwort(nil, true) }

        case "schluesselHat":
            antwort(nil, Schluesselbund.hat(d["kid"] as? String ?? ""))

        case "schluesselSpeichern":
            guard let sid = d["kid"] as? String, let b = d["wert"] as? String, let wert = Data(base64Encoded: b) else { antwort("Ungültige Angaben.", nil); return }
            Schluesselbund.bestaetigen((d["grund"] as? String) ?? "das Entsperren mit Touch ID einzuschalten") { f in
                if let f = f { antwort(f, nil); return }
                if let f = Schluesselbund.speichern(sid, wert) { antwort(f, nil) } else { antwort(nil, true) }
            }

        case "schluesselHolen":
            let sid = d["kid"] as? String ?? ""
            guard Schluesselbund.hat(sid) else { antwort("Für diese Notenliste ist auf diesem Mac kein Touch-ID-Schlüssel gespeichert.", nil); return }
            Schluesselbund.bestaetigen((d["grund"] as? String) ?? "die Notenliste zu entsperren") { f in
                if let f = f { antwort(f, nil); return }
                DispatchQueue.global(qos: .userInitiated).async {
                    let wert = Schluesselbund.holen(sid)
                    DispatchQueue.main.async {
                        if let w = wert { antwort(nil, w.base64EncodedString()) }
                        else { antwort("Der Schlüssel konnte nicht aus dem Schlüsselbund gelesen werden (Zugriff verweigert?).", nil) }
                    }
                }
            }

        case "schluesselLoeschen":
            Schluesselbund.loeschen(); antwort(nil, true)

        default:
            antwort("Unbekannte Aktion: \(aktion)", nil)
        }
    }

    private func json(_ v: Any?) -> String {
        guard let v = v, !(v is NSNull) else { return "null" }
        if let d = try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed]), let s = String(data: d, encoding: .utf8) { return s }
        return "null"
    }
    private func antworten(_ id: Int, _ fehler: String?, _ wert: Any?) {
        guard id != 0 else { return }
        let js = "window.__nativAntwort && window.__nativAntwort(\(id), \(json(fehler)), \(json(wert)));"
        web.evaluateJavaScript(js, completionHandler: nil)
    }

    // MARK: Drucken

    func drucken(hoch: Bool, _ fertig: @escaping () -> Void) {
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        let rand: CGFloat = 34   // ≈ 12 mm wie @page in der Notenliste
        info.paperSize = NSSize(width: 595.28, height: 841.89)   // A4
        info.orientation = hoch ? .portrait : .landscape
        info.topMargin = rand; info.bottomMargin = rand; info.leftMargin = rand; info.rightMargin = rand
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        let op = web.printOperation(with: info)
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        op.jobTitle = "Notenliste"
        op.view?.frame = web.bounds
        druckAntwort = fertig
        op.runModal(for: fenster, delegate: self, didRun: #selector(druckFertig(_:success:contextInfo:)), contextInfo: nil)
    }
    @objc func druckFertig(_ op: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        druckAntwort?(); druckAntwort = nil
    }

    // MARK: Beenden – erst ausstehende Änderungen in die Datei schreiben

    func vorDemBeenden(_ fertig: @escaping (Bool) -> Void) {
        web.callAsyncJavaScript("return window.__nativVorBeenden ? await window.__nativVorBeenden() : false",
                                arguments: [:], in: nil, in: .page) { erg in
            if case .success(let v) = erg, let offen = v as? Bool { fertig(offen) } else { fertig(false) }
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    var haupt: Hauptfenster!
    private var beendenErlaubt = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        menueBauen()
        haupt = Hauptfenster()
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        haupt.fenster.makeKeyAndOrderFront(nil); return true
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if beendenErlaubt || haupt == nil { return .terminateNow }
        var geantwortet = false
        let entscheiden: (Bool) -> Void = { [weak self] offen in
            guard let self = self, !geantwortet else { return }
            geantwortet = true
            if !offen { self.beendenErlaubt = true; sender.reply(toApplicationShouldTerminate: true); return }
            let a = NSAlert()
            a.messageText = "Nicht alles ist gespeichert"
            a.informativeText = "Einige Änderungen stehen noch nicht in der Datendatei. Wenn du jetzt beendest, liegen sie nur im Speicher dieser App und werden beim nächsten Start nachgetragen – sofern die Datei dann erreichbar ist."
            a.addButton(withTitle: "Weiterarbeiten")
            a.addButton(withTitle: "Trotzdem beenden")
            let r = a.runModal()
            self.beendenErlaubt = (r == .alertSecondButtonReturn)
            sender.reply(toApplicationShouldTerminate: self.beendenErlaubt)
        }
        haupt.vorDemBeenden(entscheiden)
        // falls die Seite nicht antwortet: nach 6 s trotzdem fragen
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { entscheiden(true) }
        return .terminateLater
    }

    @objc func neuLaden() { haupt.neuLaden() }
    @objc func groesser() { haupt.web.pageZoom = min(2.5, haupt.web.pageZoom + 0.1) }
    @objc func kleiner() { haupt.web.pageZoom = max(0.5, haupt.web.pageZoom - 0.1) }
    @objc func normal() { haupt.web.pageZoom = 1 }
    @objc func webseite() { NSWorkspace.shared.open(URL(string: "https://\(APP_HOST)\(APP_PFAD)/install/")!) }
    @objc func ueber() {
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Notenliste",
            .version: HUELLE_VERSION,
            .credits: NSAttributedString(string: "Mac-App für die Notenliste. Die Notenliste selbst aktualisiert sich automatisch; ihre Version steht unter „Daten & Einstellungen“.")
        ])
    }

    private func menueBauen() {
        let haupt = NSMenu()
        func eintrag(_ m: NSMenu, _ t: String, _ a: Selector?, _ k: String = "", _ mod: NSEvent.ModifierFlags = .command, ziel: AnyObject? = nil) {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k); i.keyEquivalentModifierMask = mod
            if let z = ziel { i.target = z }
            m.addItem(i)
        }
        func untermenue(_ t: String, _ bau: (NSMenu) -> Void) -> NSMenu {
            let m = NSMenu(title: t); bau(m)
            let i = NSMenuItem(title: t, action: nil, keyEquivalent: ""); i.submenu = m; haupt.addItem(i); return m
        }
        _ = untermenue("Notenliste") { m in
            eintrag(m, "Über Notenliste", #selector(ueber), ziel: self)
            m.addItem(.separator())
            eintrag(m, "Notenliste ausblenden", #selector(NSApplication.hide(_:)), "h")
            eintrag(m, "Andere ausblenden", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
            eintrag(m, "Alle einblenden", #selector(NSApplication.unhideAllApplications(_:)))
            m.addItem(.separator())
            eintrag(m, "Notenliste beenden", #selector(NSApplication.terminate(_:)), "q")
        }
        _ = untermenue("Bearbeiten") { m in
            eintrag(m, "Widerrufen", Selector(("undo:")), "z")
            eintrag(m, "Wiederholen", Selector(("redo:")), "z", [.command, .shift])
            m.addItem(.separator())
            eintrag(m, "Ausschneiden", #selector(NSText.cut(_:)), "x")
            eintrag(m, "Kopieren", #selector(NSText.copy(_:)), "c")
            eintrag(m, "Einsetzen", #selector(NSText.paste(_:)), "v")
            eintrag(m, "Alles auswählen", #selector(NSText.selectAll(_:)), "a")
        }
        _ = untermenue("Darstellung") { m in
            eintrag(m, "Neu laden", #selector(neuLaden), "r", ziel: self)
            m.addItem(.separator())
            eintrag(m, "Vergrößern", #selector(groesser), "+", ziel: self)
            eintrag(m, "Verkleinern", #selector(kleiner), "-", ziel: self)
            eintrag(m, "Originalgröße", #selector(normal), "0", ziel: self)
            m.addItem(.separator())
            eintrag(m, "Vollbild", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])
        }
        let fenster = untermenue("Fenster") { m in
            eintrag(m, "Im Dock ablegen", #selector(NSWindow.performMiniaturize(_:)), "m")
            eintrag(m, "Zoomen", #selector(NSWindow.performZoom(_:)))
        }
        NSApp.windowsMenu = fenster
        let hilfe = untermenue("Hilfe") { m in
            eintrag(m, "Installationsanleitung öffnen", #selector(webseite), ziel: self)
        }
        NSApp.helpMenu = hilfe
        NSApp.mainMenu = haupt
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let delegat = AppDelegate()
app.delegate = delegat
app.setActivationPolicy(.regular)
app.run()
