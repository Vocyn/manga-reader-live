import Foundation

struct Box: Codable, Equatable {
    var x0, y0, x1, y1: Double
    var w: Double { x1 - x0 }
    var h: Double { y1 - y0 }
    var area: Double { max(0, w) * max(0, h) }
    func shared(_ b: Box) -> Double { max(0, min(x1, b.x1) - max(x0, b.x0)) * max(0, min(y1, b.y1) - max(y0, b.y0)) }
    func with(_ b: Box) -> Box { Box(x0: min(x0, b.x0), y0: min(y0, b.y0), x1: max(x1, b.x1), y1: max(y1, b.y1)) }
}

/// Something the bubble finder saw. kind 0: a balloon, 1: text inside a balloon, 2: text outside of balloons
struct Seen { var kind: Int, sure: Double, box: Box, cutOff = false }

/// One thing to read: the text of a balloon, or text standing free
struct Unit { var box: Box, balloon: Box?, free: Bool }

struct Finder {
    let net: Net
    init() throws { net = try Net(path: file("finder", "onnx"), threads: 4) }

    private func once(_ pic: Picture, least: Double) throws -> [Seen] {
        let x = pic.resized(640, 640, mean: true).planes(blueFirst: false), shapes = NSMutableArray()
        let o = try net.run("images", data: x, shape: [1, 3, 640, 640], extra: "orig_target_sizes", values: [NSNumber(value: pic.w), NSNumber(value: pic.h)], outputs: ["labels", "boxes", "scores"], shapes: shapes)
        let l = floats(o[0]), b = floats(o[1]), s = floats(o[2])
        return s.indices.filter { Double(s[$0]) >= least }.map { i in
            Seen(kind: Int(l[i]), sure: Double(s[i]), box: Box(x0: Double(b[i * 4]), y0: Double(b[i * 4 + 1]), x1: Double(b[i * 4 + 2]), y1: Double(b[i * 4 + 3])))
        }
    }
    /// A tall screen is looked at in two or more nearly square pieces that overlap, because the model squeezes its input to a square.
    func look(_ pic: Picture, least: Double = 0.35, tall: Double = 1.45) throws -> [Seen] {
        let w = Double(pic.w), h = Double(pic.h)
        if h <= w * tall { return try once(pic, least: least) }
        let n = max(2, Int(((h - w * 0.35) / (w * 0.95)).rounded(.up))), size = min(pic.h, Int(w * 1.3)); var got: [Seen] = []
        for i in 0..<n {
            let t = Int(Double(pic.h - size) * Double(i) / Double(n - 1))
            for s in try once(pic.crop(0, t, pic.w, t + size), least: least) {
                var q = s; q.cutOff = (s.box.y0 < 4 && t > 0) || (s.box.y1 > Double(size) - 4 && t + size < pic.h)
                q.box.y0 += Double(t); q.box.y1 += Double(t); got.append(q)
            }
        }
        return Finder.tidy(got)
    }
    /// The same thing seen in two pieces counts once. A box that was cut by the edge of a piece loses against the whole one.
    static func tidy(_ got: [Seen]) -> [Seen] {
        let s = got.enumerated().sorted { a, b in
            let x = a.element, y = b.element, ax = x.sure > 0.5 ? x.box.area : 0, ay = y.sure > 0.5 ? y.box.area : 0
            if x.cutOff != y.cutOff { return !x.cutOff }
            if ax != ay { return ax > ay }
            if x.sure != y.sure { return x.sure > y.sure }
            return a.offset < b.offset
        }.map(\.element)
        var out: [Seen] = []
        for g in s where !out.contains(where: { ($0.kind == 0) == (g.kind == 0) && g.box.shared($0.box) > 0.55 * min(g.box.area, $0.box.area) }) { out.append(g) }
        return out
    }
    /// One entry for each balloon (with all the text in it) and one for each text outside of balloons.
    static func units(_ found: [Seen]) -> [Unit] {
        let bub = found.filter { $0.kind == 0 }; var out: [Unit] = [], used: [Int: Int] = [:]
        for f in found where f.kind != 0 {
            let i = bub.indices.filter { f.box.shared(bub[$0].box) > 0.7 * f.box.area }.min { bub[$0].box.area < bub[$1].box.area }
            if let i, let k = used[i] { out[k].box = out[k].box.with(f.box); continue }
            out.append(Unit(box: f.box, balloon: i.map { bub[$0].box }, free: f.kind == 2 && i == nil))
            if let i { used[i] = out.count - 1 }
        }
        for (i, o) in bub.enumerated() where used[i] == nil && o.sure > 0.6 {       // a balloon in which the model saw no text is still worth reading
            let b = o.box; out.append(Unit(box: Box(x0: b.x0 + 0.08 * b.w, y0: b.y0 + 0.08 * b.h, x1: b.x1 - 0.08 * b.w, y1: b.y1 - 0.08 * b.h), balloon: b, free: false))
        }
        return out
    }
}

func file(_ name: String, _ kind: String) -> String { Bundle.main.path(forResource: name, ofType: kind) ?? "" }
func floats(_ d: Data) -> [Float] { d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) } }
