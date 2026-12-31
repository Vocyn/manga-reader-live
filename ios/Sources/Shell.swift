import AVFoundation
import Combine
import UIKit
import WebKit

/// The website below, the app's own screens above it. In the hole a finger reaches the website.
final class Stack: UIView {
    var site: UIView?
    var page: UIView?
    var touch = false
    var hole = CGRect.zero { didSet { if hole != oldValue { setNeedsLayout() } } }
    override func layoutSubviews() {
        super.layoutSubviews()
        page?.frame = bounds
        if hole.width > 50, hole.height > 50 { site?.frame = hole }
    }
    override func hitTest(_ p: CGPoint, with e: UIEvent?) -> UIView? {
        if touch, hole.contains(p), let site, let v = site.hitTest(convert(p, to: site), with: e) { return v }
        return super.hitTest(p, with: e)
    }
}

/// The app's own screens are the pages in ui/. This tells them how things stand and does what their buttons ask. Websites are in another web view and never get to it.
@MainActor
final class Shell: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    @Published private(set) var room: String
    @Published private(set) var bright: Bool
    let reader = Reader()
    let stack = Stack()
    let page: WKWebView
    private(set) var ready = false
    private var open = false
    private var watch: Set<AnyCancellable> = []
    private let knock = UISelectionFeedbackGenerator()
    private var store: UserDefaults { UserDefaults.standard }

    override init() {
        page = WKWebView(frame: CGRect(x: 0, y: 0, width: 393, height: 852), configuration: WKWebViewConfiguration())
        room = UserDefaults.standard.string(forKey: "room") ?? "#000000"
        bright = UserDefaults.standard.bool(forKey: "bright")
        super.init()
        store.removeObject(forKey: "places")                                    // the start screen of version 0.1
        page.configuration.userContentController.add(self, name: "app")
        page.navigationDelegate = self
        page.isOpaque = false
        page.backgroundColor = .clear
        page.scrollView.backgroundColor = .clear
        page.scrollView.isScrollEnabled = false
        page.scrollView.contentInsetAdjustmentBehavior = .never
        page.allowsLinkPreview = false
        let site = reader.browser.web
        site.isHidden = true
        stack.addSubview(site)
        stack.addSubview(page)
        stack.site = site
        stack.page = page
        let changed = Publishers.Merge(reader.objectWillChange, reader.browser.objectWillChange)
        changed.debounce(for: .milliseconds(20), scheduler: DispatchQueue.main).sink { [weak self] _ in self?.push() }.store(in: &watch)
        load()
    }
    private func load() {
        ready = false
        guard let u = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "ui") else { return }
        page.loadFileURL(u, allowingReadAccessTo: u.deletingLastPathComponent())
    }
    func call(_ js: String, _ a: [String: Any] = [:]) {
        page.callAsyncJavaScript(js, arguments: a, in: nil, in: .page) { [weak self] r in
            if case .failure(let e) = r {
                let m = (e as NSError).userInfo["WKJavaScriptExceptionMessage"] as? String ?? e.localizedDescription
                self?.reader.event?("error in the screens: \(m)")
            }
        }
    }

    private func state() -> [String: Any] {
        let b = reader.browser
        let name: String
        switch reader.state {
        case .idle: name = "idle"
        case .busy: name = "busy"
        case .reading: name = "reading"
        case .paused: name = "paused"
        }
        let k = store.double(forKey: Voice.speed)
        var s: [String: Any] = ["state": name, "status": reader.status, "loaded": reader.loaded, "right": reader.right]
        s["line"] = reader.line
        s["word"] = reader.word
        s["page"] = reader.page
        s["pages"] = reader.pages
        s["speed"] = k > 0 ? k : 0.5
        s["address"] = b.address
        s["title"] = b.title
        s["loading"] = b.loading
        s["back"] = b.canBack
        s["trouble"] = b.trouble ?? ""
        return s
    }
    private func push() { if ready { call("app.state(s)", ["s": state()]) } }
    private func start() {
        ready = true
        let a = ProcessInfo.processInfo.arguments
        var q: [String: Any] = ["state": state(), "reading": open || a.contains("-site"), "settings": a.contains("-settings")]
        q["saved"] = Shell.argument("-seed") ?? store.string(forKey: "library") ?? ""
        call("app.start(q)", ["q": q])
    }
    /// What only the settings show
    private func more() {
        let en = Locale(identifier: "en")
        var list: [[String: String]] = []
        for v in Voice.list {
            let land = en.localizedString(forRegionCode: String(v.language.suffix(2))) ?? v.language
            let kind = v.quality == .premium ? "best" : v.quality == .enhanced ? "better" : "basic"
            list.append(["id": v.identifier, "name": v.name, "say": "\(land), \(kind)"])
        }
        var m: [String: Any] = ["voices": list, "voice": store.string(forKey: Voice.chosen) ?? "", "boxes": reader.boxes]
        m["best"] = Voice.best?.name ?? ""
        m["report"] = reader.report
        call("app.more(m)", ["m": m])
    }

    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let d = m.body as? [String: Any], let what = d["do"] as? String else { return }
        let b = reader.browser
        let on = d["on"] as? Bool ?? false
        let text = d["text"] as? String ?? ""
        switch what {
        case "ready": start()
        case "save": store.set(text, forKey: "library")
        case "look":
            room = d["room"] as? String ?? "#000000"
            bright = d["bright"] as? Bool ?? false
            reader.paint = d["paint"] as? [String: String] ?? [:]
            store.set(room, forKey: "room")
            store.set(bright, forKey: "bright")
        case "hole":
            let n: (String) -> CGFloat = { k in CGFloat((d[k] as? NSNumber)?.doubleValue ?? 0) }
            stack.touch = d["touch"] as? Bool ?? false
            b.web.isHidden = !on
            if on { stack.hole = CGRect(x: n("x"), y: n("y"), width: n("w"), height: n("h")) }
        case "open":
            open = true
            reader.stop()
            b.open(text)
        case "close":
            open = false
            reader.stop()
            b.web.stopLoading()
        case "back":
            reader.stop()
            b.web.goBack()
        case "reload":
            reader.stop()
            b.again()
        case "play": reader.playOrPause()
        case "skip": reader.skip(d["by"] as? Int ?? 1)
        case "right":
            reader.right = on
            if reader.state != .idle { reader.start() }
        case "speed": store.set((d["to"] as? NSNumber)?.doubleValue ?? 0.5, forKey: Voice.speed)
        case "voice":
            store.set(d["id"] as? String ?? "", forKey: Voice.chosen)
            if reader.state == .idle {
                let v = reader.voice
                v.ready()
                Task { if Voice.list.isEmpty { await Voice.look() }; _ = await v.say("Hey. This is how I sound when I read to you.") { _ in } }
            }
        case "boxes": reader.boxes = on
        case "more":                                                            // what is known at once, and again if a voice came or went
            more()
            Task {
                let was = Voice.list.map(\.identifier)
                await Voice.look()
                if Voice.list.map(\.identifier) != was { more() }
            }
        case "copy": UIPasteboard.general.string = reader.report
        case "tick": knock.selectionChanged()
        default: break
        }
    }

    /// This web view only ever shows the app's own files
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy { a.request.url?.isFileURL == true ? .allow : .cancel }
    /// iOS may throw the screens away while the app sleeps
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { load() }

    static func argument(_ n: String) -> String? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: n), i + 1 < a.count else { return nil }
        return a[i + 1]
    }
    static func color(_ hex: String) -> UIColor {
        let v = Int(hex.dropFirst(), radix: 16) ?? 0
        return UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }
}
