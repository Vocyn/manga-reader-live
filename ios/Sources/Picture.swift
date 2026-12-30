import CoreGraphics
import Foundation

/// A picture in memory, 3 bytes a point (red, green, blue). Nothing here is ever written to disk.
struct Picture {
    let w: Int, h: Int
    var p: [UInt8]

    init(w: Int, h: Int, p: [UInt8]) { self.w = w; self.h = h; self.p = p }
    init?(_ image: CGImage) {
        let w = image.width, h = image.height
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var four = [UInt8](repeating: 255, count: w * h * 4)
        let ok = four.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
        }
        guard ok else { return nil }
        var three = [UInt8](repeating: 0, count: w * h * 3)
        three.withUnsafeMutableBufferPointer { t in four.withUnsafeBufferPointer { f in
            for i in 0..<w * h { t[i * 3] = f[i * 4]; t[i * 3 + 1] = f[i * 4 + 1]; t[i * 3 + 2] = f[i * 4 + 2] }
        } }
        self.init(w: w, h: h, p: three)
    }

    func crop(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> Picture {
        let nw = x1 - x0, nh = y1 - y0
        var o = [UInt8](repeating: 0, count: nw * nh * 3)
        o.withUnsafeMutableBufferPointer { t in p.withUnsafeBufferPointer { f in
            for y in 0..<nh { (t.baseAddress! + y * nw * 3).update(from: f.baseAddress! + ((y + y0) * w + x0) * 3, count: nw * 3) }
        } }
        return Picture(w: nw, h: nh, p: o)
    }
    /// A border that repeats the outermost points
    func border(_ b: Int) -> Picture {
        let nw = w + 2 * b, nh = h + 2 * b
        var o = [UInt8](repeating: 0, count: nw * nh * 3)
        for y in 0..<nh { let sy = min(max(y - b, 0), h - 1)
            for x in 0..<nw { let s = (sy * w + min(max(x - b, 0), w - 1)) * 3, t = (y * nw + x) * 3; o[t] = p[s]; o[t + 1] = p[s + 1]; o[t + 2] = p[s + 2] } }
        return Picture(w: nw, h: nh, p: o)
    }
    /// A quarter turn to the left
    func turned() -> Picture {
        var o = [UInt8](repeating: 0, count: w * h * 3)
        for y in 0..<w { for x in 0..<h { let s = (x * w + (w - 1 - y)) * 3, t = (y * h + x) * 3; o[t] = p[s]; o[t + 1] = p[s + 1]; o[t + 2] = p[s + 2] } }
        return Picture(w: h, h: w, p: o)
    }
    /// For every new point: which old points it is made of, and how much of each
    private static func taps(_ from: Int, _ to: Int, mean: Bool) -> (start: [Int], count: [Int], weight: [Float]) {
        let s = Double(from) / Double(to); var a: [Int] = [], n: [Int] = [], ws: [Float] = []
        for i in 0..<to {
            if mean && s > 1 {
                let l = Double(i) * s, r = min(Double(from), l + s), i0 = Int(l), i1 = min(from, Int(r.rounded(.up))); a.append(i0); n.append(i1 - i0)
                for j in i0..<i1 { let a: Double = max(l, Double(j)), b: Double = min(r, Double(j + 1)); ws.append(Float((b - a) / (r - l))) }
            } else {
                let c = (Double(i) + 0.5) * s - 0.5, f = c.rounded(.down), i0 = Int(f), t = Float(c - f)
                if i0 < 0 { a.append(0); n.append(1); ws.append(1) } else if i0 >= from - 1 { a.append(from - 1); n.append(1); ws.append(1) } else { a.append(i0); n.append(2); ws.append(1 - t); ws.append(t) }
            }
        }
        return (a, n, ws)
    }
    /// mean: every new point is the average of the old ones it covers (for making big pictures small). Otherwise the two nearest in each direction.
    func resized(_ nw: Int, _ nh: Int, mean: Bool) -> Picture {
        if nw == w && nh == h { return self }
        let X = Picture.taps(w, nw, mean: mean), Y = Picture.taps(h, nh, mean: mean), row = nw * 3
        var wide = [Float](repeating: 0, count: h * row), out = [UInt8](repeating: 0, count: nh * row), line = [Float](repeating: 0, count: row)
        p.withUnsafeBufferPointer { f in wide.withUnsafeMutableBufferPointer { m in X.weight.withUnsafeBufferPointer { xw in
            for y in 0..<h {
                var k = 0; let base = y * w
                for x in 0..<nw {
                    var r: Float = 0, g: Float = 0, b: Float = 0; let i0 = X.start[x]
                    for j in 0..<X.count[x] { let q = (base + i0 + j) * 3, t = xw[k]; k += 1; r += Float(f[q]) * t; g += Float(f[q + 1]) * t; b += Float(f[q + 2]) * t }
                    let o = y * row + x * 3; m[o] = r; m[o + 1] = g; m[o + 2] = b
                }
            }
            var k = 0
            out.withUnsafeMutableBufferPointer { o in line.withUnsafeMutableBufferPointer { l in
                for y in 0..<nh {
                    for i in 0..<row { l[i] = 0 }
                    for j in 0..<Y.count[y] { let t = Y.weight[k]; k += 1; let s = m.baseAddress! + (Y.start[y] + j) * row; for i in 0..<row { l[i] += s[i] * t } }
                    for i in 0..<row { o[y * row + i] = UInt8(min(255, max(0, l[i] + 0.5))) }
                }
            } }
        } } }
        return Picture(w: nw, h: nh, p: out)
    }
    /// The way the models want it: first all of one colour, then the next. The bubble finder wants red first and 0...1, the text models blue first and -1...1.
    func planes(blueFirst: Bool, width: Int? = nil) -> [Float] {
        let W = width ?? w; var o = [Float](repeating: 0, count: 3 * W * h); let n = W * h
        o.withUnsafeMutableBufferPointer { t in p.withUnsafeBufferPointer { f in
            for c in 0..<3 { let s = blueFirst ? 2 - c : c
                for y in 0..<h { for x in 0..<w { let v = Float(f[(y * w + x) * 3 + s]); t[c * n + y * W + x] = blueFirst ? v / 127.5 - 1 : v / 255 } } }
        } }
        return o
    }
    /// All one colour? Then the site didn't let the app see the page.
    var blank: Bool {
        var low = 255, high = 0
        for i in stride(from: 0, to: p.count, by: max(3, p.count / 9000 * 3)) { low = min(low, Int(p[i])); high = max(high, Int(p[i])) }
        return high - low < 12
    }
}
