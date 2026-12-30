import Foundation

/// Cleans up what the model read: joins words split at the end of a line, parts glued ones, and decides what is said aloud.
enum Prose {
    /// 370,000 English words, sorted, one a line; looked up by halving, so it needs hardly any memory
    private static let known: Data = (try? Data(contentsOf: URL(fileURLWithPath: file("words", "txt")), options: .mappedIfSafe)) ?? Data()
    static func isKnown(_ w: String) -> Bool {
        let q = Array(w.utf8); var lo = 0, hi = known.count
        return known.withUnsafeBytes { (d: UnsafeRawBufferPointer) -> Bool in
            while lo < hi {
                var a = (lo + hi) / 2; while a > lo && d[a - 1] != 10 { a -= 1 }
                var e = a; while e < hi && d[e] != 10 { e += 1 }
                let n = e - a; var c = 0, i = 0
                while c == 0 && i < min(n, q.count) { c = Int(d[a + i]) - Int(q[i]); i += 1 }
                if c == 0 { c = n - q.count }
                if c == 0 { return true }
                if c < 0 { lo = e + 1 } else { hi = max(lo, a - 1) }
            }
            return false
        }
    }
    /// How often a word is said in films (FrequencyWords, CC BY-SA 4.0)
    private static let common: [String: Int] = {
        var d: [String: Int] = [:]; d.reserveCapacity(50000)
        for l in ((try? String(contentsOfFile: file("common", "txt"), encoding: .utf8)) ?? "").split(separator: "\n") { let p = l.split(separator: " "); if p.count == 2, let n = Int(p[1]) { d[String(p[0])] = n } }
        return d
    }()
    private static let two = Set("of in it is to if on at my me we he so no do go up us be by or as an am oh ok".split(separator: " ").map(String.init))
    private static let short = Set("i'm i'll i've i'd you're you'll you've you'd he's he'll he'd she's she'll she'd it's it'll we're we'll we've we'd they're they'll they've they'd that's there's here's what's who's where's how's let's don't doesn't didn't can't won't isn't aren't wasn't weren't couldn't wouldn't shouldn't haven't hasn't hadn't ain't".split(separator: " ").map(String.init))
    private static let cost: [String: Double] = {
        var c: [String: Double] = [:]
        for (w, n) in common { let m = Double(n) / 3000, l = w.count
            if m >= (l < 5 ? 1 : 0.1), w.allSatisfy(\.isLetter), l > 2 || two.contains(w) || w == "i" || w == "a" { c[w] = 11 - log(m) } }
        for w in short { c[w] = 3.5 }
        return c
    }()
    static func warm() { _ = cost; _ = isKnown("a") }

    private static func patterns(_ p: String, _ o: NSRegularExpression.Options = []) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: o) }
    /// Replaces every match by what `f` makes of its groups
    private static func sub(_ r: NSRegularExpression, _ t: String, _ f: ([String]) -> String) -> String {
        let s = t as NSString; var out = "", at = 0
        for m in r.matches(in: t, range: NSRange(location: 0, length: s.length)) {
            out += s.substring(with: NSRange(location: at, length: m.range.location - at))
            out += f((0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : s.substring(with: m.range(at: $0)) }); at = m.range.location + m.range.length
        }
        return out + s.substring(from: at)
    }
    private static func all(_ r: NSRegularExpression, _ t: String) -> [String] { let s = t as NSString; return r.matches(in: t, range: NSRange(location: 0, length: s.length)).map { s.substring(with: $0.range) } }
    private static func whole(_ p: String, _ t: String) -> Bool { t.range(of: "^(?:" + p + ")$", options: .regularExpression) != nil }

    private static let splitWord = patterns("(?<![A-Za-z0-9_])([A-Za-z]+)\u{1}([A-Za-z]+)"), afterSign = patterns("([?!,])(?=[A-Za-z])"), spaces = patterns("\\s+")
    private static let quoted = patterns("\\b([A-Za-z]{3,})(['\"])([A-Za-z]{4,})"), anyWord = patterns("[A-Za-z]+(?:'[A-Za-z]+)*"), letters = patterns("[A-Za-z']+")
    private static let notSpeech = patterns("https?:|www\\.|\\.com|licen[sc]|\\bart (by|&)|artist|^\\*|TL ?note", [.caseInsensitive])

    static func glue(_ lines: [String]) -> String {
        var t = ""
        for l in lines { let s = l.trimmingCharacters(in: .whitespaces); if t.hasSuffix("-") && !t.hasSuffix("--") { t = String(t.dropLast()) + "\u{1}" + s } else { t += " " + s } }
        t = String(String.UnicodeScalarView(t.decomposedStringWithCompatibilityMapping.unicodeScalars.filter { $0.properties.canonicalCombiningClass == .notReordered }))
        // CON-SCIENCE at the end of a line is one word, MUSHROOM-THINGIES is two
        t = sub(splitWord, t) { isKnown(($0[1] + $0[2]).lowercased()) ? $0[1] + $0[2] : $0[1] + "-" + $0[2] }.replacingOccurrences(of: "\u{1}", with: "-")
        t = sub(afterSign, t) { $0[1] + " " }
        return unglue(sub(spaces, t) { _ in " " }.trimmingCharacters(in: .whitespaces))
    }
    static func isWord(_ w: String) -> Bool { let n = common[w] ?? 0; return n >= 20000 || short.contains(w) || (w.count > 4 || n >= 3000) && isKnown(w) }
    /// CALLED'STAND -> CALLED 'STAND, MOLNTAIN -> MOUNTAIN, BUTIFI -> BUT IF I
    static func unglue(_ t: String) -> String {
        guard !common.isEmpty else { return t }
        var t = t.replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "\u{2018}", with: "'")
        t = sub(quoted, t) { isWord($0[1].lowercased()) && isWord($0[3].lowercased()) ? $0[1] + " " + $0[2] + $0[3] : $0[0] }
        t = sub(anyWord, t) { uNotL($0[0]) }
        return sub(anyWord, t) { apart($0[0]) }
    }
    /// Some comic lettering has a U that is read as L, LI or UI. Only for something that is no word, and only when one common word fits.
    private static func uNotL(_ t: String) -> String {
        let w = t.lowercased(), base = String(w.split(separator: "'").first ?? "")
        if t != t.uppercased() || w.count < 3 || isWord(w) || w.contains("'") && isWord(base) { return t }
        var got = Set<String>(); let c = Array(w)
        for p in ["ui", "li", "l"].map(Array.init) { for i in c.indices where i + p.count <= c.count && Array(c[i..<i + p.count]) == p {
            let n = String(c[..<i]) + "u" + String(c[(i + p.count)...])
            if n.count > 2 && (short.contains(n) || (common[n] ?? 0) >= 3000 && isKnown(n)) { got.insert(n) }
        } }
        return got.count == 1 ? got.first!.uppercased() : t
    }
    /// Only for something that is no word itself, and only into common words, so names stay whole.
    private static func apart(_ t: String) -> String {
        let w = t.lowercased()
        if whole("[A-Z][a-z]+", t) || w.count < 3 || isWord(w) || ["o'clock", "y'all", "ma'am"].contains(w) || whole("[a-z]+'(s|re|ve|ll|d|t|m)", w) && isWord(String(w.split(separator: "'")[0])) { return t }
        let c = Array(w), o = Array(t); var best: [(Double, [String])?] = [(0, [])] + Array(repeating: nil, count: c.count)
        guard c.count == o.count else { return t }
        for e in 1...c.count { for s in max(0, e - 14)..<e {
            let p = String(c[s..<e])
            if let b = best[s], let k = cost[p], !(p == "a" && e == c.count), b.0 + k + 2 < (best[e]?.0 ?? 1e9) { best[e] = (b.0 + k + 2, b.1 + [String(o[s..<e])]) }
        } }
        if let b = best[c.count], b.0 < 1.6 * Double(c.count) + 9 { return b.1.joined(separator: " ") }
        return t
    }
    /// Is this read aloud? Everything in a balloon is. Text outside only if it looks like a sentence and is no web address, licence or credit.
    static func isSaid(_ t: String, free: Bool, sure: Double) -> Bool {
        let n = all(letters, t).count
        if t.range(of: "[A-Za-z0-9?!.\u{2026}]", options: .regularExpression) == nil { return false }
        if n > 0 && sure < 0.9 && !all(letters, t.replacingOccurrences(of: "'S", with: "")).contains(where: { $0.count > 1 && isKnown($0.lowercased()) || $0 == "I" || $0 == "A" }) { return false }
        if !free { return n > 0 || whole("[?!.\u{2026} ]+", t) }
        return n >= 2 && sure > 0.85 && notSpeech.firstMatch(in: t, range: NSRange(location: 0, length: (t as NSString).length)) == nil
    }
    /// ALL CAPS would be spelled out by the voice ("IT" as I-T), so it gets ordinary letters. The length stays the same, so the words can still be followed.
    static func spoken(_ t: String) -> String {
        let l = t.filter(\.isLetter); if l.isEmpty || Double(l.filter(\.isLowercase).count) > 0.3 * Double(l.count) { return t }
        var o = Array(t.lowercased()), start = true; guard o.count == t.count else { return t }
        for i in o.indices {
            let alone = (i == 0 || !o[i - 1].isLetter) && (i + 1 == o.count || !o[i + 1].isLetter)
            if o[i].isLetter { if start || o[i] == "i" && alone { o[i] = Character(o[i].uppercased()) }; start = false } else if ".!?".contains(o[i]) { start = true }
        }
        return ["mr.", "mrs.", "ms.", "dr."].reduce(String(o)) { s, a in sub(patterns("\\b" + NSRegularExpression.escapedPattern(for: a)), s) { $0[0].prefix(1).uppercased() + $0[0].dropFirst() } }
    }
}
