import AVFoundation

/// The narrator: one of the voices that are on the iPhone. Tells which word is being spoken.
@MainActor
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    private var s = AVSpeechSynthesizer(), held = false, dropped = false      // dropped: paused before it had begun, to be said from the start
    private var now: AVSpeechUtterance?, done: CheckedContinuation<Bool, Never>?, word: ((NSRange) -> Void)?, asked = Date(), guardTask: Task<Void, Never>?
    private(set) var wait = 0.0, words = 0, restarts = 0                   // seconds until the voice started, words it told us about: for the details screen
    static let speed = "speed", chosen = "voice"

    override init() { super.init(); s.delegate = self }

    /// English voices, best first, without the joke voices. Empty until look() was there: iOS can take seconds to tell them, so it is asked beside the screen, never in its way.
    private(set) static var list: [AVSpeechSynthesisVoice] = []
    private static var plain: AVSpeechSynthesisVoice?                        // the one iOS itself takes for English
    private static var looking: Task<Void, Never>?
    static func look() async {
        if let l = looking { await l.value; return }
        let l = Task { @MainActor in
            let found = await Task.detached(priority: .userInitiated) { (Voice.all(), AVSpeechSynthesisVoice(language: "en-US")) }.value
            list = found.0; plain = found.1
        }
        looking = l; await l.value; looking = nil
    }
    nonisolated fileprivate static func all() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.identifier.contains("eloquence") && !$0.identifier.contains("speech.synthesis.voice") }           // the last two: robot voices from the nineties
            .sorted { ($0.quality.rawValue, $0.language == "en-US" ? 1 : 0, $1.name) > ($1.quality.rawValue, $1.language == "en-US" ? 1 : 0, $0.name) }
    }
    static var voice: AVSpeechSynthesisVoice? {
        if let id = UserDefaults.standard.string(forKey: chosen), let v = list.first(where: { $0.identifier == id }) { return v }
        return best
    }
    static var best: AVSpeechSynthesisVoice? {
        if let v = list.first, v.quality != .default { return v }
        return plain
    }
    func ready() {
        let a = AVAudioSession.sharedInstance()
        try? a.setCategory(.playback, mode: .spokenAudio); try? a.setActive(true)
    }
    /// Apple's voice can stay silent when it is stopped in a pause or before it has started, or never answer. A fresh one always speaks.
    private func fresh() { s.delegate = nil; s.stopSpeaking(at: .immediate); s = AVSpeechSynthesizer(); s.delegate = self; held = false; dropped = false }
    private func utter(_ t: String) -> AVSpeechUtterance {
        let u = AVSpeechUtterance(string: t), k = UserDefaults.standard.double(forKey: Voice.speed)
        u.voice = Voice.voice; u.rate = Float(k > 0 ? k : 0.5); u.postUtteranceDelay = 0.05; return u
    }
    /// True when it was spoken to the end, false when it was stopped
    func say(_ t: String, word: @escaping (NSRange) -> Void) async -> Bool {
        stop(); if held || s.isPaused || s.isSpeaking { fresh() }
        let u = utter(t); now = u; self.word = word; asked = Date(); wait = 0; words = 0
        let most = 8 + Double(t.count) * 0.25
        guardTask = Task { [weak self] in
            var time = 0.0, again = false
            while time < most {
                try? await Task.sleep(nanoseconds: 500_000_000); guard let self, !Task.isCancelled else { return }
                if !self.held { time += 0.5 }
                if time >= 3, self.wait == 0, !again { again = true; self.restarts += 1; self.fresh(); let n = self.utter(t); self.now = n; self.s.speak(n) }
            }
            if let self, let n = self.now { self.fresh(); self.finish(n, true) }
        }
        return await withCheckedContinuation { done = $0; s.speak(u) }
    }
    /// Apple's pause is not kept when the voice has been asked but has not begun yet: it would then speak the whole bubble. So that one is dropped and said again later.
    func pause() {
        if let u = now, wait == 0, !held {
            fresh(); dropped = true; now = utter(u.speechString)                 // another one: what the old one still reports doesn't count
        } else { s.pauseSpeaking(at: .immediate) }
        held = true
    }
    /// False when it was in the middle of something and cannot go on
    func resume() -> Bool {
        held = false
        guard let u = now else { return true }
        guard dropped else { return s.continueSpeaking() }
        dropped = false; let n = utter(u.speechString); now = n; asked = Date(); wait = 0; s.speak(n)
        return true
    }
    func stop() { if let u = now { if held || wait == 0 { fresh() } else { s.stopSpeaking(at: .immediate) }; finish(u, false) } }
    private func finish(_ u: AVSpeechUtterance, _ whole: Bool) {
        guard now === u else { return }
        now = nil; word = nil; guardTask?.cancel(); let d = done; done = nil; d?.resume(returning: whole)
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) { Task { @MainActor in if self.now === u { self.wait = Date().timeIntervalSince(self.asked) } } }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, willSpeakRangeOfSpeechString r: NSRange, utterance u: AVSpeechUtterance) { Task { @MainActor in if self.now === u { if self.held { self.s.pauseSpeaking(at: .immediate) }; self.words += 1; self.word?(r) } } }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { Task { @MainActor in self.finish(u, true) } }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { Task { @MainActor in self.finish(u, false) } }
}
