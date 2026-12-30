import UIKit

/// Only for the test on GitHub's Mac. `-check`: reads the drawn pages in Documents/pages and writes what it found, to be compared with the PC.
/// `-site address`: opens a page made for the test, reads it through and writes down what happened. Does nothing in normal use.
enum Check {
    static let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private static func write(_ n: String, _ d: Any) { if let j = try? JSONSerialization.data(withJSONObject: d, options: [.prettyPrinted, .sortedKeys]) { try? j.write(to: docs.appendingPathComponent(n)) } }

    @MainActor static func run(_ reader: Reader) async {
        let a = ProcessInfo.processInfo.arguments
        if a.contains("-check") { let r = await Task.detached { pages() }.value; write("got.json", r); exit(0) }
        guard let i = a.firstIndex(of: "-site"), i + 1 < a.count else { return }
        let log = docs.appendingPathComponent("log.txt"), t0 = Date(); FileManager.default.createFile(atPath: log.path, contents: nil)
        let h = try? FileHandle(forWritingTo: log)
        reader.event = { h?.write(Data(String(format: "%7.2f %@\n", Date().timeIntervalSince(t0), $0).utf8)) }
        UserDefaults.standard.set(a.contains("-boxes"), forKey: "boxes")
        while !reader.loaded { try? await Task.sleep(nanoseconds: 100_000_000) }
        reader.event?("models ready, memory \(Int(memory())) MB, voices \(Voice.list.count), voice \(Voice.voice?.identifier ?? "none")")
        reader.browser.open(a[i + 1]); var n = 0
        reader.shots = { p in n += 1; if let c = p.cg, let d = UIImage(cgImage: c).pngData() { try? d.write(to: docs.appendingPathComponent("shot-\(n).png")) } }
        if a.contains("-hands") { for _ in 0..<60 where reader.browser.loading || reader.browser.address.isEmpty { await rest(0.25) }; await rest(1.5) } else { await rest(0.3) }          // the others press play before the page is there
        reader.event?("play"); reader.start()
        guard a.contains("-hands") else { return }
        // The buttons, a tap on a bubble and scrolling by hand
        func act(_ t: String, _ s: Double, _ f: () async -> Void) async { reader.event?("hand \(t) @\(reader.place)"); await f(); await rest(s); reader.event?("after \(t) \(reader.state)") }
        for _ in 0..<200 where reader.state != .reading { await rest(0.1) }
        await rest(1.2); await act("pause", 2.5) { reader.playOrPause() }; await act("resume", 1.5) { reader.playOrPause() }
        await act("skip", 1) { reader.skip(1) }; await act("back", 1) { reader.skip(-1) }; await act("tap 8", 0.4) { await reader.tapOn(8) }; await act("tap 8 again", 0.4) { await reader.tapOn(8) }; await act("back over a sound", 1) { reader.skip(-1) }
        for _ in 0..<3 { await act("three quick presses", 1.6) { reader.skip(-1); await rest(0.08); reader.skip(1); await rest(0.08); reader.skip(-1) } }
        await act("pause", 1) { reader.playOrPause() }; await act("tap 2 in the pause", 1.2) { await reader.tapOn(2) }
        for _ in 0..<4 { await act("pause again", 0.6) { reader.playOrPause() }; await act("skip in the pause", 1) { reader.skip(1) } }
        await act("scroll to the third page", 4) { _ = try? await reader.browser.call("document.scrollingElement.scrollTo({top: document.querySelectorAll('p img')[2].getBoundingClientRect().top + scrollY - 60, behavior: 'instant'})") }
        await act("other direction", 3) { reader.right = false; reader.start() }
        await act("load again", 2.5) { reader.stop(); reader.browser.web.reload() }; await act("play again", 3) { reader.start() }; reader.stop(); reader.event?("end")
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
