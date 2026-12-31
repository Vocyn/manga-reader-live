import UIKit

/// Only for the test on GitHub's Mac. `-check`: reads the drawn pages in Documents/pages and writes what it found, to be compared with the PC.
/// `-site address`: opens a page made for the test, reads it through and writes down what happened. Does nothing in normal use.
enum Check {
    static let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private static func write(_ n: String, _ d: Any) { if let j = try? JSONSerialization.data(withJSONObject: d, options: [.prettyPrinted, .sortedKeys]) { try? j.write(to: docs.appendingPathComponent(n)) } }

    @MainActor static func run(_ shell: Shell) async {
        let reader = shell.reader
        let a = ProcessInfo.processInfo.arguments
        if a.contains("-check") { let r = await Task.detached { pages() }.value; write("got.json", r); exit(0) }
        let buttons = a.contains("-ui")
        guard let to = Shell.argument(buttons ? "-ui" : "-site") else { return }
        let log = docs.appendingPathComponent("log.txt"), t0 = Date(); FileManager.default.createFile(atPath: log.path, contents: nil)
        let h = try? FileHandle(forWritingTo: log)
        var heard = false, moved = false, last = ""                                              // a word since the last bubble began; the user scrolled away
        reader.event = { if $0.hasPrefix("say ") { heard = false; last = $0 } else if $0.hasPrefix("word ") { heard = true } else if $0.hasPrefix("moved") { moved = true; heard = false }; h?.write(Data(String(format: "%7.2f %@\n", Date().timeIntervalSince(t0), $0).utf8)) }
        UserDefaults.standard.set(a.contains("-boxes"), forKey: "boxes")
        while !reader.loaded { try? await Task.sleep(nanoseconds: 100_000_000) }
        while Voice.list.isEmpty { try? await Task.sleep(nanoseconds: 100_000_000) }
        reader.event?("models ready, memory \(Int(memory())) MB, voices \(Voice.list.count), voice \(Voice.voice?.identifier ?? "none")")
        while !shell.ready { await rest(0.05) }; reader.event?("screens there")
        if buttons { await screens(shell, to); return }
        reader.browser.open(to); var n = 0
        reader.shots = { p in n += 1; if let c = p.cg, let d = UIImage(cgImage: c).pngData() { try? d.write(to: docs.appendingPathComponent("shot-\(n).png")) } }
        if a.contains("-hands") { for _ in 0..<60 where reader.browser.loading || reader.browser.address.isEmpty { await rest(0.25) }; await rest(1.5) } else { await rest(0.3) }          // the others press play before the page is there
        reader.event?("play"); reader.start()
        guard a.contains("-hands") else { return }
        // The buttons, a tap on a bubble and scrolling by hand
        // until: waited for up to 12 s more, because GitHub's Macs are now and then very slow
        func act(_ t: String, _ s: Double, until: () -> Bool = { true }, _ f: () async -> Void) async { reader.event?("hand \(t) @\(reader.place)"); heard = false; last = ""; await f(); await rest(s); for _ in 0..<120 where !until() { await rest(0.1) }; reader.event?("after \(t) \(reader.state)") }
        for _ in 0..<900 where reader.state != .reading { if reader.state == .idle { reader.start() }; await rest(0.1) }          // a slow Mac may need more than one try to load the page
        await rest(1.2); await act("pause", 2.5) { reader.playOrPause() }; await act("resume", 1.5, until: { heard }) { reader.playOrPause() }
        await act("skip", 1, until: { heard }) { reader.skip(1) }; await act("back", 1, until: { heard }) { reader.skip(-1) }; await act("tap 8", 0.4, until: { last.hasPrefix("say 8") }) { await reader.tapOn(8) }; await act("tap 8 again", 0.4) { await reader.tapOn(8) }; await act("back over a sound", 1, until: { heard }) { reader.skip(-1) }
        for _ in 0..<3 { await act("three quick presses", 1.6, until: { heard }) { reader.skip(-1); await rest(0.08); reader.skip(1); await rest(0.08); reader.skip(-1) } }
        await act("pause", 1) { reader.playOrPause() }; await act("tap 2 in the pause", 1.2, until: { heard }) { await reader.tapOn(2) }
        for _ in 0..<4 { await act("pause again", 0.6) { reader.playOrPause() }; await act("skip in the pause", 1, until: { heard }) { reader.skip(1) } }
        for _ in 0..<3 {                                                              // pressed after the voice was asked and before it has begun
            await act("pause as it starts", 2) { heard = true; reader.skip(-1); for _ in 0..<300 where heard { await rest(0.01) }; reader.playOrPause() }
            await act("go on after that", 1, until: { heard }) { reader.playOrPause() }
        }
        moved = false; await act("scroll to the third page", 4, until: { moved && heard }) { _ = try? await reader.browser.call("document.scrollingElement.scrollTo({top: document.querySelectorAll('p img')[2].getBoundingClientRect().top + scrollY - 60, behavior: 'instant'})") }
        await act("other direction", 3, until: { heard }) { reader.right = false; reader.start() }
        await act("load again", 2.5) { reader.stop(); reader.browser.web.reload() }; await act("play again", 3, until: { heard }) { reader.start() }; reader.stop(); reader.event?("voice restarted \(reader.voice.restarts) times"); reader.event?("end")
    }
    /// The app's own screens, pressed the way a finger would: add a site, open it, read, save, go back. Every line says ok or BAD.
    @MainActor private static func screens(_ shell: Shell, _ to: String) async {
        let reader = shell.reader, web = reader.browser.web
        func ok(_ c: Bool, _ t: String) { reader.event?("ui \(c ? "ok " : "BAD") \(t)") }
        func js(_ t: String) async -> String { ((try? await shell.page.callAsyncJavaScript(t, arguments: ["to": to], in: nil, contentWorld: .page)) as? String) ?? "no answer" }
        func until(_ s: Double, _ f: () -> Bool) async { for _ in 0..<Int(s * 10) where !f() { await rest(0.1) } }
        await rest(1)
        let empty = await js("return D.sites.length + ' ' + S.loaded + ' ' + document.querySelector('#title').textContent"); ok(empty == "0 true Your sites go here", "empty shelf: \(empty)")
        ok(web.isHidden, "no website behind the shelf")
        let added = await js("document.querySelector('#go').click(); document.querySelector('#f-url').value = to; document.querySelector('#f-name').value = 'Test site A'; document.querySelector('#sheet form .main').click(); return D.sites.length + ' ' + D.sites[0].name"); ok(added == "1 Test site A", "site added: \(added)")
        await rest(1.5)
        ok(UserDefaults.standard.string(forKey: "library")?.contains("Test site A") == true, "site kept on the phone")
        _ = await js("document.querySelector('#go').click()"); await until(60) { reader.browser.title == "Test site A" }; await rest(1.5)
        let safe = await js("const t = getComputedStyle(document.querySelector('#top')).paddingTop, b = getComputedStyle(document.querySelector('#tabs')).paddingBottom; return t + ' ' + b")
        ok(!web.isHidden && abs(web.frame.minY - shell.stack.hole.minY) < 1 && abs(web.frame.height - shell.stack.hole.height) < 1 && web.frame.height > 500, "website in the hole: \(web.frame), edges \(safe)")
        let mid = CGPoint(x: web.frame.midX, y: web.frame.midY), low = CGPoint(x: web.frame.midX, y: shell.stack.bounds.height - 70)
        ok(shell.stack.hitTest(mid, with: nil)?.isDescendant(of: web) == true, "a finger in the hole reaches the website")
        ok(shell.stack.hitTest(low, with: nil)?.isDescendant(of: shell.page) == true, "a finger on the buttons reaches the buttons")
        _ = await js("document.querySelector('#b-play').click()"); await until(60) { reader.state == .reading && reader.word > 0 }; await rest(0.15)
        let bar = await js("for (let i = 0; i < 60 && !document.querySelector('#line .on'); i++) await new Promise(r => setTimeout(r, 50)); return S.state + ' ' + document.querySelectorAll('#line em').length + ' ' + !!document.querySelector('#line .on') + ' ' + document.querySelector('#no').textContent + ' ' + document.querySelector('#b-play').getAttribute('aria-label')"); ok(bar.hasPrefix("reading ") && bar.hasSuffix(" Pause") && bar.contains(" true 1 / "), "the bar while it reads: \(bar)")
        await rest(2)
        let sheet = await js("document.querySelector('#b-set2').click(); await new Promise(r => setTimeout(r, 900)); return more.voices.length + ' ' + more.best"); ok(!sheet.hasPrefix("0") && sheet != "no answer", "settings know the voices: \(sheet)")
        ok(shell.stack.hitTest(mid, with: nil)?.isDescendant(of: shell.page) == true, "with the settings open no finger reaches the website"); await rest(3)
        _ = await js("shut(); document.querySelector('#b-play').click()"); await rest(0.6); ok(reader.state == .paused, "paused")
        _ = await js("document.querySelector('#b-home').click()"); await rest(1); ok(reader.state == .idle && web.isHidden, "back on the shelf, quiet")
        let last = await js("return document.querySelector('#go').textContent + ' ' + D.recent.length"); ok(last == "Continue 1", "it knows what was read: \(last)")
        reader.event?("end")
    }
    private static func rest(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
    private static func pages() -> [String: Any] {
        var out: [String: Any] = [:]
        do {
            let dir = docs.appendingPathComponent("pages"), truth = try JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("truth.json"))) as! [String: [String: Any]]
            let text = try JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("text.json"))) as! [String: [[Any]]]
            out["unglue"] = text["unglue"]!.map { [$0[0], Prose.unglue($0[0] as! String)] }; out["glue"] = text["glue"]!.map { [$0[0], Prose.glue($0[0] as! [String])] }
            let t0 = Date(), finder = try Finder(), words = try Words(); Prose.warm(); out["load"] = Date().timeIntervalSince(t0); var res: [String: Any] = [:]
            for (n, t) in truth {
                guard let i = UIImage(contentsOfFile: dir.appendingPathComponent(n + ".png").path)?.cgImage, let p = Picture(i) else { throw Trouble("no picture \(n)") }
                let a = Date(), seen = try finder.look(p), b = Date(), f = Panels(p), us = Order.order(Finder.units(seen), f, t["right"] as! Bool), c = Date()
                let list = try us.map { u -> [String: Any] in
                    let s = try words.read(p, u.box)
                    return ["box": [u.box.x0, u.box.y0, u.box.x1, u.box.y1], "text": s.text, "sure": s.sure, "free": u.free, "said": Prose.isSaid(s.text, free: u.free, sure: s.sure), "spoken": Prose.spoken(s.text), "words": s.words.map { [$0.x0, $0.y0, $0.x1, $0.y1] }]
                }
                res[n] = ["size": [p.w, p.h], "panels": f.boxes.count, "units": list, "find": b.timeIntervalSince(a), "order": c.timeIntervalSince(b), "read": Date().timeIntervalSince(c)]
            }
            out["pages"] = res; out["memory"] = memory()
        } catch { out["error"] = "\(error)" }
        return out
    }
}

private extension Picture {
    /// Back to an ordinary picture, so the test can keep what the app saw of the drawn pages
    var cg: CGImage? {
        var four = [UInt8](repeating: 255, count: w * h * 4); for i in 0..<w * h { four[i * 4] = p[i * 3]; four[i * 4 + 1] = p[i * 3 + 1]; four[i * 4 + 2] = p[i * 3 + 2] }
        guard let d = CGDataProvider(data: Data(four) as CFData), let s = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: s, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: d, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
