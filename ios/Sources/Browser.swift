import SwiftUI
import WebKit

/// Where the manga picture stands, in the page's own measure. n of `of`: which picture of the ones that are there
struct Spot {
    var x, y, w, h, vx, vy, vw, vh: Double, n: Int, of: Int, kind: String
    init?(_ any: Any?) {
        guard let d = any as? [String: Any], let x = d["x"] as? Double, let y = d["y"] as? Double, let w = d["w"] as? Double, let h = d["h"] as? Double, w > 10, h > 10 else { return nil }
        let f: (String, Double) -> Double = { (d[$0] as? Double) ?? $1 }
        self.x = x; self.y = y; self.w = w; self.h = h; vx = f("vx", 0); vy = f("vy", 0); vw = f("vw", 393); vh = f("vh", 650); n = Int(f("n", 0)); of = Int(f("of", 1)); kind = d["kind"] as? String ?? "?"
    }
}

/// What the app saw of a picture: the points, and which part of the whole picture it is (0...1), when only a part fits on the screen
struct Shot { let pic: Picture, part: Box }

@MainActor
final class Browser: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, UIGestureRecognizerDelegate {
    let web: WKWebView
    @Published var address = ""
    @Published var title = ""
    @Published var loading = false
    @Published var canBack = false
    @Published var canForward = false
    @Published var trouble: String?
    var tapped: ((CGPoint) -> Void)?, left: (() -> Void)?, broke: (() -> Void)?
    private let world = WKContentWorld.world(name: "reader")
    private var watch: [NSKeyValueObservation] = [], settled = false, asked: URL?

    override init() {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true; c.mediaTypesRequiringUserActionForPlayback = .all            // no ads that start talking
        c.applicationNameForUserAgent = "Version/\(UIDevice.current.systemVersion.split(separator: ".").prefix(2).joined(separator: ".")) Mobile/15E148 Safari/604.1"
        c.preferences.javaScriptCanOpenWindowsAutomatically = false
        if let js = try? String(contentsOfFile: file("page", "js"), encoding: .utf8) { c.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)) }
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: 393, height: 650), configuration: c)
        super.init()
        web.navigationDelegate = self; web.uiDelegate = self; web.allowsBackForwardNavigationGestures = true
        web.isOpaque = false; web.backgroundColor = .black; web.scrollView.contentInsetAdjustmentBehavior = .never
        let tap = UITapGestureRecognizer(target: self, action: #selector(tap(_:))); tap.delegate = self; tap.cancelsTouchesInView = false; web.addGestureRecognizer(tap)
        watch = [
            web.observe(\.url) { [weak self] w, _ in Task { @MainActor in self?.address = w.url?.absoluteString ?? "" } },
            web.observe(\.title) { [weak self] w, _ in Task { @MainActor in self?.title = w.title ?? "" } },
            web.observe(\.isLoading) { [weak self] w, _ in Task { @MainActor in self?.loading = w.isLoading } },
            web.observe(\.canGoBack) { [weak self] w, _ in Task { @MainActor in self?.canBack = w.canGoBack } },
            web.observe(\.canGoForward) { [weak self] w, _ in Task { @MainActor in self?.canForward = w.canGoForward } },
        ]
    }
    func open(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines); if t.isEmpty { return }
        var u = t.contains("://") ? URL(string: t) : nil
        if u == nil, !t.contains(" "), t.contains(".") { u = URL(string: "https://" + t) }
        if u == nil { var c = URLComponents(string: "https://duckduckgo.com/")!; c.queryItems = [URLQueryItem(name: "q", value: t)]; u = c.url }
        if let u { load(u) }
    }
    private func load(_ u: URL) { trouble = nil; settled = false; asked = u; title = ""; address = u.absoluteString; web.load(URLRequest(url: u)) }
    /// Once more: the page that is there, or the one that didn't open
    func again() { if trouble != nil || web.url == nil, let asked { load(asked) } else { web.reload() } }
    @discardableResult func call(_ js: String, _ a: [String: Any] = [:]) async throws -> Any? {
        do { return try await web.callAsyncJavaScript(js, arguments: a, in: nil, contentWorld: world) }
        catch let e as NSError where e.userInfo["WKJavaScriptExceptionMessage"] != nil { throw Trouble("Page script: \(e.userInfo["WKJavaScriptExceptionMessage"]!) (line \(e.userInfo["WKJavaScriptExceptionLineNumber"] ?? "?"), \(js.prefix(30)))") }
    }

    /// step 0: the picture on the screen, 1: the next one, nil: stay. from: where in a tall picture to start
    func go(_ step: Int?, from: Double? = nil) async throws -> Spot? {
        Spot(try await call("return await mr.go(step, from)", ["step": step.map { $0 as Any } ?? NSNull(), "from": from.map { $0 as Any } ?? NSNull()]))
    }
    func now() async throws -> Spot? { Spot(try await call("return mr.where()")) }
    /// A picture of what stands on the screen, only the manga page and only in memory
    func shot(_ s: Spot) async throws -> Shot {
        let k = web.bounds.width / s.vw, x = (s.x - s.vx) * k, y = (s.y - s.vy) * k, w = s.w * k, h = s.h * k
        let r = CGRect(x: x, y: y, width: w, height: h).intersection(web.bounds).integral.intersection(web.bounds)
        guard r.width > 60, r.height > 60 else { throw Trouble("The page picture isn't on the screen. (\(Int(s.y)) + \(Int(s.h)) of \(Int(s.vh)))") }
        let c = WKSnapshotConfiguration(); c.rect = r
        let image = try await web.takeSnapshot(configuration: c)
        guard let cg = image.cgImage, let p = Picture(cg) else { throw Trouble("The iPhone gave no picture of the page.") }
        return Shot(pic: p, part: Box(x0: (r.minX - x) / w, y0: (r.minY - y) / h, x1: (r.maxX - x) / w, y1: (r.maxY - y) / h))
    }

    @objc private func tap(_ g: UITapGestureRecognizer) { tapped?(g.location(in: web)) }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }

    func webView(_ w: WKWebView, didStartProvisionalNavigation n: WKNavigation!) { trouble = nil }
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) { left?() }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { settled = true }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { failed(e) }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { failed(e) }
    private func failed(_ e: Error) { let c = (e as NSError).code; if c != NSURLErrorCancelled && c != 102 { trouble = e.localizedDescription; broke?() } }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { left?(); w.reload() }
    /// Ads on manga sites like to throw the reader to another site. Only a tap on a link, a form or the address bar may do that.
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard a.targetFrame?.isMainFrame == true, let to = a.request.url else { return .allow }                 // frames inside the page; new windows are dealt with below
        guard ["http", "https", "about", "blob", "data"].contains(to.scheme ?? "") else { return .cancel }                 // no jumps into other apps
        if a.navigationType == .other, settled, let from = w.url?.host, let h = to.host, Browser.site(from) != Browser.site(h) { return .cancel }
        if a.navigationType != .other { settled = false }
        asked = to
        return .allow
    }
    /// Links that want a new window open here if they stay on the site, else not at all
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if a.navigationType == .linkActivated, let u = a.request.url, let h = u.host, let from = w.url?.host, Browser.site(h) == Browser.site(from) { w.load(a.request) }
        return nil
    }
    /// news.example.com -> example.com, but reader.example.co.jp -> example.co.jp
    nonisolated static func site(_ host: String) -> String {
        let p = host.split(separator: "."), two = p.count > 2 && p.last!.count == 2 && ["co", "com", "ne", "or", "org", "net", "ac", "go"].contains(String(p[p.count - 2]))
        return p.allSatisfy({ Int($0) != nil }) ? host : p.suffix(two ? 3 : 2).joined(separator: ".")
    }
}

struct Trouble: LocalizedError { let text: String; init(_ t: String) { text = t }; var errorDescription: String? { text } }
