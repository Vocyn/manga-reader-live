import SwiftUI
import AVFoundation

/// The models, on their own thread, one job after the other
actor Brain {
    private var finder: Finder?, words: Words?
    func load() throws { if finder == nil { finder = try Finder(); words = try Words(); Prose.warm() } }
    func find(_ p: Picture, right: Bool) throws -> (units: [Unit], panels: Int, seconds: Double) {
        let a = Date(), seen = try finder!.look(p), f = Panels(p)
        return (Order.order(Finder.units(seen), f, right), f.boxes.count, Date().timeIntervalSince(a))
    }
    func read(_ p: Picture, _ u: Unit) throws -> (said: Said, seconds: Double) { try Task.checkCancellation(); let a = Date(); return (try words!.read(p, u.box), Date().timeIntervalSince(a)) }
}

/// Goes through the page: look at the picture, find the bubbles, read one ahead of the voice, highlight, move on.
@MainActor
final class Reader: ObservableObject {
    enum State { case idle, busy, reading, paused }
    @Published var state = State.idle
    @Published var status = ""
    @Published var details: [String] = []
    @Published var loaded = false
    @Published var right = true { didSet { if let h = host, right != oldValue { UserDefaults.standard.set(right, forKey: "right." + h) } } }
    @AppStorage("boxes") var boxes = false
    /// The sentence being spoken and which of its words, the page and how many there are: for the bar below
    @Published var line = ""
    @Published var word = -1
    @Published var page = 0
    @Published var pages = 0
    var paint: [String: String] = [:]                                                      // the colours of the highlight
    let browser = Browser(), voice = Voice(), brain = Brain()
    var event: ((String) -> Void)?, shots: ((Picture) -> Void)?                            // only for the test in the simulator
    private struct Moved: Error {}
    private var work: Task<Void, Never>?, jump: Int?, back = false, at = 0, count = 0, units: [Unit] = [], part = Box(x0: 0, y0: 0, x1: 1, y1: 1), size = (1.0, 1.0), lastEnd: Date?
    private var host: String? { browser.web.url?.host.map { Browser.site($0) } }

    init() {
        browser.left = { [weak self] in                       // another page. Play was pressed before it was there: start on it
            guard let self else { return }; let early = self.state == .busy
            self.stop(); self.direction(); if early { self.event?("page came after play"); self.start() }
        }
        browser.broke = { [weak self] in self?.stop() }
        browser.tapped = { [weak self] p in self?.tap(p) }
        // A call, or the headphones came off: pause
        for n in [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] m in
                let began = m.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
                let off = m.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
                if began || off { Task { @MainActor in self?.pause() } }
            }
        }
        Task { await Voice.look() }
        Task { do { try await brain.load(); loaded = true; event?("loaded") } catch { status = "The reading models didn't load: \(error.localizedDescription)"; event?("error \(error)") } }
    }
    func direction() { if let h = host { right = UserDefaults.standard.object(forKey: "right." + h) as? Bool ?? true } }

    func pause() { if state == .busy || state == .reading { event?("paused by the phone"); playOrPause() } }
    func playOrPause() {
        switch state {
        case .idle: start()
        case .busy, .reading: state = .paused; voice.pause(); status = "Paused"; Task { try? await browser.call("mr.unhide()") }
        case .paused: Task { if (try? await browser.call("return mr.near()")) as? Bool == true, work != nil { state = .reading; status = ""; if !voice.resume() { jump = at; voice.stop() } } else { start() } }      // scrolled away: read what is on the screen now
        }
    }
    func start() { let old = work; old?.cancel(); voice.stop(); state = .busy; status = "Looking at the page…"; lastEnd = nil; voice.ready(); work = Task { await old?.value; if !Task.isCancelled { await run() } } }
    func stop() {
        if loaded { status = "" }                                                      // what was said about the page before
        guard work != nil else { return }
        work?.cancel(); work = nil; voice.stop(); state = .idle; status = ""; line = ""; word = -1; page = 0; pages = 0; UIApplication.shared.isIdleTimerDisabled = false
        Task { try? await browser.call("mr.clear(); mr.unhide()") }
    }
    /// The bubble before or after this one
    func skip(_ by: Int) { guard state == .reading || state == .paused, count > 0 else { return }; jump = max(0, (jump ?? at) + by); back = by < 0; if state == .paused { state = .reading; status = "" }; voice.stop() }
    /// A tap on a bubble reads from there
    private func tap(_ p: CGPoint) {
        guard state == .reading || state == .paused else { return }
        Task {
            let k = browser.web.bounds.width
            guard let d = try? await browser.call("const v = window.visualViewport; return mr.hit(v.offsetLeft + x * v.width / w, v.offsetTop + y * v.width / w)", ["x": p.x, "y": p.y, "w": k]) as? [String: Any], d["same"] as? Bool == true, let x = d["x"] as? Double, let y = d["y"] as? Double else { return }
            let px = (x - part.x0) / part.w * size.0, py = (y - part.y0) / part.h * size.1
            if let i = units.firstIndex(where: { let b = $0.balloon ?? $0.box; return px >= b.x0 && px <= b.x1 && py >= b.y0 && py <= b.y1 }) { jump = i; back = false; if state == .paused { state = .reading; status = "" }; voice.stop() }
        }
    }
    /// Only for the test: a tap in the middle of bubble i
    func tapOn(_ i: Int) async { if i < units.count, let s = try? await browser.now() { let b = units[i].balloon ?? units[i].box, k = browser.web.bounds.width / s.vw; tap(CGPoint(x: (s.x + (part.x0 + (b.x0 + b.x1) / 2 / size.0 * part.w) * s.w) * k, y: (s.y + (part.y0 + (b.y0 + b.y1) / 2 / size.1 * part.h) * s.h) * k)) } }
    var place: Int { at }                                    // for the test
    private func gate() async throws { while state == .paused { try await Task.sleep(nanoseconds: 80_000_000) }; try Task.checkCancellation() }
    private func note(_ t: String) { details.append(t); if details.count > 80 { details.removeFirst() }; event?(t) }

    private func run() async {
        UIApplication.shared.isIdleTimerDisabled = true
        do {
            try await brain.load(); if Voice.list.isEmpty { await Voice.look(); try Task.checkCancellation() }; var spot = try await begin()
            if spot == nil { status = "I can't see a manga page here. Open a chapter and press play."; let c = (try? await browser.call("return document.images.length + ' pictures, ' + document.querySelectorAll('canvas').length + ' canvases, ' + document.querySelectorAll('iframe').length + ' frames, script ' + typeof window.mr")) as? String; note("no page found: \(c ?? "no answer")") }
            let any = spot != nil; var done: [Box] = [], from: Double?
            while let s = spot {
                do {
                    try await gate()
                    from = try await screen(s, from, &done)
                    try await gate(); try await browser.call("mr.clear()")
                    if let from { spot = try await browser.go(nil, from: from) } else { done = []; spot = try await browser.go(1) }
                } catch is Moved { event?("moved by hand"); done = []; from = nil; try await browser.call("mr.clear()"); spot = try await browser.go(0) }
            }
            if any { status = "That was the last page."; note("end") }
        } catch is CancellationError { return } catch { if Task.isCancelled { return }; status = error.localizedDescription; note("error \(error.localizedDescription)") }
        try? await browser.call("mr.clear(); mr.unhide()")
        if Task.isCancelled { return }                                                // play was pressed again at this very moment: the new one is in charge
        state = .idle; work = nil; UIApplication.shared.isIdleTimerDisabled = false
    }
    /// The first picture. Waits for a page that is still loading
    private func begin() async throws -> Spot? {
        let end = Date().addingTimeInterval(20); var quiet = 0
        while Date() < end && quiet < 2 {
            if (try? await browser.call("return typeof window.mr !== 'undefined'")) as? Bool == true, let s = try? await browser.go(0) { return s }
            try await Task.sleep(nanoseconds: 250_000_000); quiet = browser.loading ? 0 : quiet + 1
        }
        return nil
    }
    /// Reads what is on the screen of one picture. Gives back where to go on when the picture is taller than the screen, else nil.
    private func screen(_ first_: Spot, _ from: Double?, _ done: inout [Box]) async throws -> Double? {
        var s = first_, got: Shot?, t0 = Date(), t1 = Date(), tries = 0, empty = 0
        while got == nil {                                    // again if the page moved while the picture was taken
            try await browser.call("mr.clear(); mr.hide()"); t0 = Date()
            do {
                let p = try await browser.shot(s); t1 = Date()
                if p.pic.blank, empty < 4 { empty += 1; event?("nothing drawn yet \(empty)"); try await Task.sleep(nanoseconds: 250_000_000); continue }     // after a long jump the page may not be drawn yet
                if let n = try await browser.now(), abs(n.y - s.y) < 2, abs(n.h - s.h) < 2, abs(n.x - s.x) < 2 { got = p }
            } catch let e as Trouble { if tries >= 4 { throw e } }
            if got == nil {
                tries += 1; event?("again \(tries)"); if tries > 8 { throw Trouble("The page doesn't stand still.") }
                try await Task.sleep(nanoseconds: 150_000_000); guard let n = try await browser.go(nil, from: from) else { throw Trouble("The page picture went away.") }; s = n
            }
        }
        let shot = got!; shots?(shot.pic); page = s.n + 1; pages = s.of
        if shot.pic.blank { note("page \(s.n + 1): one colour only"); if s.of <= 1 { throw Trouble("This site doesn't let the app see the page.") } }
        let f = try await brain.find(shot.pic, right: right), W = Double(shot.pic.w), H = Double(shot.pic.h), p = shot.part
        part = p; size = (W, H)
        let place: (Box) -> Box = { Box(x0: p.x0 + $0.x0 / W * p.w, y0: p.y0 + $0.y0 / H * p.h, x1: p.x0 + $0.x1 / W * p.w, y1: p.y0 + $0.y1 / H * p.h) }
        // A picture taller than the screen: what is cut off below comes on the next screen, what was read before is not read again
        let above = p.y0 * s.h > 4, below = (1 - p.y1) * s.h > 12; var next: Double? = below ? p.y1 : nil; let old = done
        let mine = f.units.filter { u in
            let b = u.balloon ?? u.box, q = place(b)
            if old.contains(where: { $0.shared(q) > 0.5 * min(q.area, $0.area) }) { return false }
            if above && b.y0 < 8 && b.h < 0.6 * H { return false }
            if below && b.y1 > H - 8 && b.y0 > 0.35 * H { next = min(next!, q.y0 - 0.02 * p.h); return false }
            return true
        }
        units = mine; count = mine.count; at = 0; jump = nil; done += mine.map { place($0.balloon ?? $0.box) }
        let pic = shot.pic, reads = mine.map { u in Task { try await self.brain.read(pic, u) } }
        defer { reads.forEach { $0.cancel() } }
        let list: (Box) -> [Double] = { let q = place($0); return [q.x0, q.y0, q.x1, q.y1] }
        let all: Any = boxes ? mine.map { list($0.balloon ?? $0.box) } : NSNull()
        if boxes, let b = mine.first { try await browser.call("mr.mark(b, [], all, paint)", ["b": list(b.balloon ?? b.box), "all": all, "paint": paint]) }
        if state == .busy { state = .reading; status = "" }
        var i = 0, spoken = 0, first: Double?, gap: Double?, voiceWait = 0.0, told = 0, readTime = 0.0, times = 0
        while i < mine.count {
            try await gate(); at = i
            if try await browser.call("return mr.near(b)", ["b": list(mine[i].balloon ?? mine[i].box)]) as? Bool == false { throw Moved() }
            let r = try await reads[i].value; if jump == nil && times <= i { readTime += r.seconds; times = i + 1 }
            guard Prose.isSaid(r.said.text, free: mine[i].free, sure: r.said.sure) else {                    // a sound or a stray sign: over it, in the direction the user went
                if let j = jump { i = j; jump = nil } else if back && i > 0 { i -= 1 } else { back = false; i += 1 }
                continue
            }
            if jump == nil { back = false }
            let say = Prose.spoken(r.said.text), b = mine[i].balloon ?? mine[i].box
            try await browser.call("mr.mark(b, w, all, paint)", ["b": list(b), "w": r.said.words.map(list), "all": all, "paint": paint])
            line = say; word = -1
            if first == nil { first = Date().timeIntervalSince(t0) }
            if say.contains(where: { $0.isLetter || $0.isNumber }) {
                try await gate(); if let j = jump { i = j; jump = nil; continue }                     // pressed again in the meantime
                var starts: [Int] = [], n = 0; for w in say.split(separator: " ", omittingEmptySubsequences: false) { starts.append(n); n += w.utf16.count + 1 }
                if let l = lastEnd, gap == nil { gap = Date().timeIntervalSince(l) }
                event?("say \(i) \(say)")
                _ = await voice.say(say) { [weak self] q in
                    let k = (starts.lastIndex { $0 <= q.location }) ?? 0; self?.word = k; self?.event?("word \(i) \(k)")
                    Task { try? await self?.browser.call("mr.at(n)", ["n": k]) }
                }
                try Task.checkCancellation(); voiceWait = max(voiceWait, voice.wait); told += voice.words; spoken += 1
            } else { try await Task.sleep(nanoseconds: 700_000_000) }                                      // only dots or signs: a short look
            i = jump ?? i + 1; jump = nil
        }
        if try await browser.call("return mr.near()") as? Bool == false { throw Moved() }                // scrolled on by hand during the last bubble: not back to the page after this one
        lastEnd = Date()
        let two: (Double?) -> String = { $0.map { String(format: "%.2f", $0) } ?? "-" }
        note("page \(s.n + 1)/\(s.of) \(s.kind) \(pic.w)x\(pic.h): snapshot \(two(t1.timeIntervalSince(t0))) s, bubbles \(mine.count) in \(two(f.seconds)) s, \(f.panels) panels, reading \(two(times > 0 ? readTime / Double(times) : nil)) s each, first word after \(two(first)) s, pause between pages \(two(gap)) s, voice start \(two(voiceWait)) s, spoken \(spoken), words lit \(told), voice restarted \(voice.restarts), memory \(Int(memory())) MB")
        if spoken == 0 { try await Task.sleep(nanoseconds: 1_300_000_000) }                                // a page without words: time to look at it
        if let n = next { return max(n, p.y0 + 0.3 * p.h) }
        return nil
    }
    var report: String {
        var u = utsname(); uname(&u); let model = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        return "Manga Live \(v), \(model), iOS \(UIDevice.current.systemVersion), heat \(ProcessInfo.processInfo.thermalState.rawValue), voice \(Voice.voice?.name ?? "none")\n" + (details.isEmpty ? "Nothing read yet." : details.joined(separator: "\n"))
    }
}

/// Memory the app uses, in MB, the way iOS counts it
func memory() -> Double {
    var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let r = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
    return r == KERN_SUCCESS ? Double(i.phys_footprint) / 1_048_576 : 0
}
