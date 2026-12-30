import Foundation

/// The panels of a page: their boxes, and for every point which panel it belongs to (slanted panels have boxes that overlap).
struct Panels {
    var boxes: [Box] = [], ids: [Int32] = [], label: [Int32] = [], w = 0, h = 0, k = 1.0, wide = 0.0

    /// Everything that is not joined to the plain white (or black) space around the panels is a panel.
    init(_ pic: Picture) {
        let double = Double(pic.w) > 1.1 * Double(pic.h)
        wide = double ? Double(pic.w) : 0
        k = min(1, 1200 / (double ? Double(pic.w) / 2 : Double(pic.w)))
        let s = k < 1 ? pic.resized(Int((Double(pic.w) * k).rounded(.toNearestOrEven)), Int((Double(pic.h) * k).rounded(.toNearestOrEven)), mean: true) : pic
        w = s.w; h = s.h; let W = s.w, H = s.h, n = W * H, w1 = double ? Double(W) / 2 : Double(W)
        var grey = [UInt8](repeating: 0, count: n)
        s.p.withUnsafeBufferPointer { q in
            for i in 0..<n { let r = Int(q[i * 3]) * 4899, g = Int(q[i * 3 + 1]) * 9617, b = Int(q[i * 3 + 2]) * 1868; grey[i] = UInt8((r + g + b + 8192) >> 14) }
        }
        for white in [true, false] {
            // 1. the space around the panels: big patches of paper that reach the edge of the page
            var out = [Bool](repeating: false, count: n), seen = [Bool](repeating: false, count: n), any = false
            let paper: (Int) -> Bool = { white ? grey[$0] > 238 : grey[$0] < 16 }
            var edge: [Int] = []; edge.reserveCapacity(2 * (W + H))
            for x in 0..<W { edge.append(x); edge.append((H - 1) * W + x) }
            for y in 0..<H { edge.append(y * W); edge.append(y * W + W - 1) }
            for e in edge where !seen[e] && paper(e) {
                var patch = [e], at = 0; seen[e] = true
                while at < patch.count {
                    let i = patch[at]; at += 1; let x = i % W
                    if x > 0, !seen[i - 1], paper(i - 1) { seen[i - 1] = true; patch.append(i - 1) }
                    if x < W - 1, !seen[i + 1], paper(i + 1) { seen[i + 1] = true; patch.append(i + 1) }
                    if i >= W, !seen[i - W], paper(i - W) { seen[i - W] = true; patch.append(i - W) }
                    if i < n - W, !seen[i + W], paper(i + W) { seen[i + W] = true; patch.append(i + W) }
                }
                if Double(patch.count) > 0.004 * Double(n) { any = true; for i in patch { out[i] = true } }
            }
            if !any { continue }
            // 2. what is left, without thin threads, in joined pieces
            let ink = Panels.opened(out.map { !$0 }, W, H), (lab, st) = joined(ink, W, H)
            var ps: [(Box, Int32)] = []
            for (i, p) in st.enumerated() where Double(p.w) > 0.1 * w1 && Double(p.h) > 0.05 * w1 && Double(p.n) > 0.35 * Double(p.w * p.h) {
                ps.append((Box(x0: Double(p.x) / k, y0: Double(p.y) / k, x1: Double(p.x + p.w) / k, y1: Double(p.y + p.h) / k), Int32(i + 1)))
            }
            ps = ps.filter { p in !ps.contains { q in q.1 != p.1 && p.0.shared(q.0) > 0.8 * p.0.area && q.0.area > p.0.area } }
            if ps.count > boxes.count { boxes = ps.map(\.0); ids = ps.map(\.1); label = lab }
        }
    }
    /// Takes away everything thinner than 5 points, then gives the rest its size back.
    private static func opened(_ a: [Bool], _ W: Int, _ H: Int) -> [Bool] {
        func pass(_ a: [Bool], _ step: Int, _ line: Int, _ lines: Int, _ next: Int, all: Bool) -> [Bool] {
            var o = [Bool](repeating: false, count: a.count)
            a.withUnsafeBufferPointer { a in o.withUnsafeMutableBufferPointer { o in
                for l in 0..<lines { let base = l * next; var on = 0                         // how many of the 5 around the point count
                    let hit: (Int) -> Int = { i in i < 0 || i >= line ? 0 : (a[base + i * step] != all ? 1 : 0) }
                    for i in 0..<2 { on += hit(i) }
                    for i in 0..<line { on += hit(i + 2) - hit(i - 3); o[base + i * step] = all ? on == 0 : on > 0 }
                }
            } }
            return o
        }
        let thin = pass(pass(a, 1, W, H, W, all: true), W, H, W, 1, all: true)
        return pass(pass(thin, 1, W, H, W, all: false), W, H, W, 1, all: false)
    }
}

/// Joined pieces of a yes/no picture (corners count as touching). Numbers start at 1; piece i is at st[i - 1].
func joined(_ a: [Bool], _ W: Int, _ H: Int) -> ([Int32], [(x: Int, y: Int, w: Int, h: Int, n: Int)]) {
    var lab = [Int32](repeating: 0, count: a.count), up: [Int32] = [0]
    func top(_ i: Int32) -> Int32 { var i = i; while up[Int(i)] != i { up[Int(i)] = up[Int(up[Int(i)])]; i = up[Int(i)] }; return i }
    for y in 0..<H { for x in 0..<W { let i = y * W + x; if !a[i] { continue }
        var l: Int32 = 0
        func near(_ j: Int) { let q = lab[j]; if q == 0 { return }; if l == 0 { l = top(q) } else { let r = top(q); if r != l { let m = min(l, r); up[Int(max(l, r))] = m; l = m } } }
        if x > 0 { near(i - 1) }
        if y > 0 { near(i - W); if x > 0 { near(i - W - 1) }; if x < W - 1 { near(i - W + 1) } }
        if l == 0 { l = Int32(up.count); up.append(l) }
        lab[i] = l
    } }
    var name = [Int32](repeating: 0, count: up.count), box: [(x0: Int, y0: Int, x1: Int, y1: Int, n: Int)] = []
    for y in 0..<H { for x in 0..<W { let i = y * W + x; if lab[i] == 0 { continue }
        let t = Int(top(lab[i])); if name[t] == 0 { box.append((x, y, x, y, 0)); name[t] = Int32(box.count) }
        let k = Int(name[t]) - 1; lab[i] = name[t]
        box[k].x0 = min(box[k].x0, x); box[k].x1 = max(box[k].x1, x); box[k].y1 = y; box[k].n += 1
    } }
    return (lab, box.map { ($0.x0, $0.y0, $0.x1 - $0.x0 + 1, $0.y1 - $0.y0 + 1, $0.n) })
}

/// The reading order. `right`: from right to left, as in manga.
enum Order {
    /// Order by cutting: first into rows, where nothing crosses the cut, then into columns, and so on.
    static func cut<T>(_ items: [(Box, T)], _ right: Bool, slack: Double = 0.12) -> [T] {
        if items.count < 2 { return items.map(\.1) }
        func split(_ lo: KeyPath<Box, Double>, _ hi: KeyPath<Box, Double>) -> ([(Box, T)], [(Box, T)])? {
            let s = items.enumerated().sorted { ($0.element.0[keyPath: lo], $0.offset) < ($1.element.0[keyPath: lo], $1.offset) }.map(\.element)
            let size = s.map { $0.0[keyPath: hi] - $0.0[keyPath: lo] }
            var end = s[0].0[keyPath: hi], best: (Double, Int)?
            for n in 1..<s.count {
                let gap = s[n].0[keyPath: lo] - end, small = min(size[..<n].min()!, size[n...].min()!)
                if gap > -slack * small && (best == nil || gap > best!.0) { best = (gap, n) }
                end = max(end, s[n].0[keyPath: hi])
            }
            return best.map { (Array(s[..<$0.1]), Array(s[$0.1...])) }
        }
        if let r = split(\.y0, \.y1) { return cut(r.0, right, slack: slack) + cut(r.1, right, slack: slack) }
        if let c = split(\.x0, \.x1) { return right ? cut(c.1, right, slack: slack) + cut(c.0, right, slack: slack) : cut(c.0, right, slack: slack) + cut(c.1, right, slack: slack) }
        let key: (Box) -> Double = { ($0.y0 + $0.y1) / 2 - (right ? 1 : -1) * 0.6 * ($0.x0 + $0.x1) / 2 }
        return items.enumerated().sorted { (key($0.element.0), $0.offset) < (key($1.element.0), $1.offset) }.map(\.element.1)
    }
    /// Balloons that touch and stand one above the other belong together; the next one is not read in between.
    static func chains(_ us: [Unit]) -> [(Box, [Unit])] {
        let B = us.map { $0.balloon ?? $0.box }; var root = Array(us.indices)
        func top(_ i: Int) -> Int { var i = i; while root[i] != i { i = root[i] }; return i }
        for i in us.indices { for j in 0..<i where !us[i].free && !us[j].free {
            let a = B[i], b = B[j], side = min(a.x1, b.x1) - max(a.x0, b.x0), small = min(a.w, b.w), gap = max(a.y0, b.y0) - min(a.y1, b.y1)
            if side > 0.6 * small && gap < 0.03 * min(a.h, b.h) { root[top(i)] = top(j) }
        } }
        var keys: [Int] = [], out: [Int: [Unit]] = [:]
        for (i, u) in us.enumerated() { let t = top(i); if out[t] == nil { keys.append(t) }; out[t, default: []].append(u) }
        return keys.map { k in let c = out[k]!; return (c.dropFirst().reduce(c[0].box) { $0.with($1.box) }, c) }
    }
    static func inside(_ us: [Unit], _ right: Bool) -> [Unit] { cut(chains(us), right).flatMap { c in cut(c.map { ($0.box, $0) }, right) } }
    /// Panels first, then the bubbles inside each panel.
    static func order(_ us: [Unit], _ f: Panels, _ right: Bool) -> [Unit] {
        var home: [Int: [Unit]] = [:], keys: [Int] = [], loose: [Unit] = []
        for u in us {
            let b = u.box, near = f.boxes.indices.filter { b.shared(f.boxes[$0]) >= 0.3 * b.area }
            var best: Int?
            for i in near where best == nil || b.shared(f.boxes[i]) > b.shared(f.boxes[best!]) { best = i }
            if near.count > 1 {                             // boxes of slanted panels overlap: the real shape decides
                var n = [Int](repeating: 0, count: f.boxes.count), all = 0
                for y in max(0, Int(b.y0 * f.k))..<max(1, min(f.h, Int(b.y1 * f.k) + 1)) { for x in max(0, Int(b.x0 * f.k))..<max(1, min(f.w, Int(b.x1 * f.k) + 1)) {
                    all += 1; let l = f.label[y * f.w + x]; if l > 0, let i = near.first(where: { f.ids[$0] == l }) { n[i] += 1 }
                } }
                let most = near.map { n[$0] }.max()!
                if Double(most) > 0.1 * Double(all) { best = near.first { n[$0] == most } }
            }
            if let best { if home[best] == nil { keys.append(best) }; home[best, default: []].append(u) } else { loose.append(u) }
        }
        let groups = keys.map { (f.boxes[$0], home[$0]!) } + loose.map { ($0.box, [$0]) }
        let m = f.wide / 2                                  // two pages side by side, and nothing reaches over the middle: first all of one page, then the other
        if m > 0 && groups.allSatisfy({ $0.0.x1 < m * 1.04 || $0.0.x0 > m * 0.96 }) {
            let a = groups.filter { $0.0.x0 > m * 0.96 }, b = groups.filter { $0.0.x0 <= m * 0.96 }
            return (right ? [a, b] : [b, a]).flatMap { cut($0, right).flatMap { inside($0, right) } }
        }
        return cut(groups, right).flatMap { inside($0, right) }
    }
}
