import Foundation

/// One line of text as the model read it. at: for every letter how far along the line it is, 0...1
struct Line { var text: String, sure: Double, box: Box, at: [Double] }

/// What a bubble says. words: a box for each spoken word, in points of the picture, for the highlight.
struct Said { var text: String, sure: Double, words: [Box] }

/// Reads the letters: one model finds the lines in a bubble, the other reads a line. The same steps as class Lite in the PC test.
struct Words {
    let det: Net, rec: Net
    let signs: [(Int, String)]                     // the few signs English needs out of the 18,710 the model knows

    init() throws {
        det = try Net(path: file("lines", "onnx"), threads: 4); rec = try Net(path: file("letters", "onnx"), threads: 4)
        let d = try Data(contentsOf: URL(fileURLWithPath: file("signs", "json")))
        signs = (try JSONSerialization.jsonObject(with: d) as? [[Any]] ?? []).compactMap { a in (a[0] as? Int).flatMap { i in (a[1] as? String).map { (i, $0) } } }
    }
    private func lines(_ c: Picture, most: Double = 960) throws -> [Box] {
        let W = Double(c.w), H = Double(c.h), k = min(1, most / max(W, H))
        let a = max(32, Int((H * k / 32).rounded(.toNearestOrEven)) * 32), b = max(32, Int((W * k / 32).rounded(.toNearestOrEven)) * 32), shapes = NSMutableArray()
        let p = floats(try det.run("x", data: c.resized(b, a, mean: false).planes(blueFirst: true), shape: [1, 3, NSNumber(value: a), NSNumber(value: b)], extra: nil, values: nil, outputs: ["fetch_name_0"], shapes: shapes)[0])
        var m = [Bool](repeating: false, count: a * b)
        for y in 0..<a { for x in 0..<b where p[y * b + x] > 0.3 { m[y * b + x] = true; if x + 1 < b { m[y * b + x + 1] = true }; if y + 1 < a { m[(y + 1) * b + x] = true; if x + 1 < b { m[(y + 1) * b + x + 1] = true } } } }
        var out: [Box] = []
        for q in joined(m, b, a).1 where min(q.w, q.h) >= 3 {
            var sum: Float = 0; for y in q.y..<q.y + q.h { for x in q.x..<q.x + q.w { sum += p[y * b + x] } }
            if Double(sum) / Double(q.w * q.h) < 0.4 { continue }
            let d = 1.6 * Double(q.w * q.h) / Double(2 * (q.w + q.h)), fx = W / Double(b), fy = H / Double(a)
            out.append(Box(x0: max(0, (Double(q.x) - d) * fx), y0: max(0, (Double(q.y) - d) * fy), x1: min(W, (Double(q.x + q.w) + d) * fx), y1: min(H, (Double(q.y + q.h) + d) * fy)))
        }
        return out
    }
    private func line(_ c: Picture) throws -> (String, Double, [Double]) {
        let n = max(16, Int((48 * Double(c.w) / Double(c.h)).rounded(.up))), wide = max(320, (n + 7) / 8 * 8), shapes = NSMutableArray()
        let q = floats(try rec.run("x", data: c.resized(n, 48, mean: false).planes(blueFirst: true, width: wide), shape: [1, 3, 48, NSNumber(value: wide)], extra: nil, values: nil, outputs: ["fetch_name_0"], shapes: shapes)[0])
        let shape = shapes[0] as! [NSNumber], T = shape[1].intValue, all = shape[2].intValue
        var text = "", sure: [Double] = [], at: [Double] = [], last = -1
        for t in 0..<T {
            var best = 0, v: Float = -1
            for (k, s) in signs.enumerated() { let x = q[t * all + s.0]; if x > v { v = x; best = k } }
            if signs[best].0 != 0 && best != last { text += signs[best].1; sure.append(Double(v)); at.append((Double(t) + 0.5) / Double(T) * Double(wide) / Double(n)) }
            last = best
        }
        return (text, sure.isEmpty ? 0 : sure.reduce(0, +) / Double(sure.count), at)
    }
    func read(_ pic: Picture, _ box: Box) throws -> Said {
        let p = max(6, 0.06 * min(box.w, box.h)), x0 = Int(max(0, box.x0 - p)), y0 = Int(max(0, box.y0 - p)), x1 = Int(min(Double(pic.w), box.x1 + p)), y1 = Int(min(Double(pic.h), box.y1 + p))
        if min(x1 - x0, y1 - y0) < 4 { return Said(text: "", sure: 0, words: []) }
        var c = pic.crop(x0, y0, x1, y1); let k = min(2, max(1, 620 / Double(max(c.w, c.h))))
        if k > 1 { c = c.resized(Int((Double(c.w) * k).rounded(.toNearestOrEven)), Int((Double(c.h) * k).rounded(.toNearestOrEven)), mean: false) }
        c = c.border(24); var ls: [Line] = []
        for b in try lines(c) {
            var q = c.crop(Int(b.x0), Int(b.y0), Int(b.x1.rounded(.up)), Int(b.y1.rounded(.up)))
            if min(q.w, q.h) < 4 { continue }
            if Double(q.h) >= 1.5 * Double(q.w) { q = q.turned() }
            let (t, sure, at) = try line(q), cut = t.trimmingCharacters(in: .whitespaces)
            if !cut.isEmpty && sure >= 0.3 { ls.append(Line(text: t, sure: sure, box: b, at: at)) }
        }
        // rows from top to bottom, in each row from left to right
        ls = ls.enumerated().sorted { ($0.element.box.y0 + $0.element.box.y1, $0.offset) < ($1.element.box.y0 + $1.element.box.y1, $1.offset) }.map(\.element)
        var rows: [[Line]] = []
        for l in ls {
            if let r = rows.last?.last, (l.box.y0 + l.box.y1) / 2 < r.box.y1 - 0.25 * r.box.h { rows[rows.count - 1].append(l) } else { rows.append([l]) }
        }
        rows = rows.map { $0.enumerated().sorted { ($0.element.box.x0, $0.offset) < ($1.element.box.x0, $1.offset) }.map(\.element) }
        let text = Prose.glue(rows.map { $0.map { $0.text.trimmingCharacters(in: .whitespaces) }.joined(separator: " ") })
        let sure = ls.isEmpty ? 0 : ls.map(\.sure).reduce(0, +) / Double(ls.count)
        return Said(text: text, sure: sure, words: Words.places(text, rows.flatMap { $0 }).map { b in
            Box(x0: Double(x0) + (b.x0 - 24) / k, y0: Double(y0) + (b.y0 - 24) / k, x1: Double(x0) + (b.x1 - 24) / k, y1: Double(y0) + (b.y1 - 24) / k) })
    }
    /// Where each word stands. Letters were read line by line, so the n-th letter of the text is the n-th letter seen, also when glued words were split.
    static func places(_ text: String, _ ls: [Line]) -> [Box] {
        let solid: (Character) -> Bool = { $0.isLetter || $0.isNumber }
        var seen: [(Int, Double)] = []
        for (i, l) in ls.enumerated() { for (c, a) in zip(l.text, l.at) where solid(c) { seen.append((i, a)) } }
        let words = text.split(separator: " "), total = words.reduce(0) { $0 + $1.filter(solid).count }
        guard !seen.isEmpty, total > 0 else { return words.map { _ in ls.first?.box ?? Box(x0: 0, y0: 0, x1: 0, y1: 0) } }
        var n = 0
        return words.map { w in
            let len = w.filter(solid).count, f = Double(seen.count) / Double(total)
            let a = min(seen.count - 1, Int(Double(n) * f)), b = min(seen.count - 1, max(a, Int((Double(n + max(1, len)) * f).rounded(.up)) - 1)); n += len
            let line = ls[seen[a].0], last = seen[a...b].last { $0.0 == seen[a].0 }!.1, half = 0.55 / Double(max(1, line.text.count))
            if line.box.h >= 1.5 * line.box.w { return line.box }
            return Box(x0: line.box.x0 + max(0, seen[a].1 - half) * line.box.w, y0: line.box.y0, x1: line.box.x0 + min(1, last + half) * line.box.w, y1: line.box.y1)
        }
    }
}
