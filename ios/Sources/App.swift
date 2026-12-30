import SwiftUI
import AVFoundation

@main
struct MangaLive: App {
    @StateObject private var reader = Reader()
    var body: some Scene {
        WindowGroup {
            Main(reader: reader, browser: reader.browser).preferredColorScheme(.dark).tint(.orange)
                .task { await Check.run(reader) }
        }
    }
}

/// A site on the start screen: where the user was last
struct Place: Codable, Identifiable, Equatable { var name: String, url: String; var id: String { URL(string: url)?.host.map { Browser.site($0) } ?? url } }

struct Main: View {
    @ObservedObject var reader: Reader
    @ObservedObject var browser: Browser
    @AppStorage("places") private var saved = Data()
    @AppStorage(Voice.speed) private var speed = 0.5
    @State private var home = !ProcessInfo.processInfo.arguments.contains("-site")
    @State private var text = ""
    @State private var settings = ProcessInfo.processInfo.arguments.contains("-settings")
    @FocusState private var typing: Bool
    @Environment(\.scenePhase) private var phase

    private var places: [Place] {
        let mine = (try? JSONDecoder().decode([Place].self, from: saved)) ?? []
        let given = (try? JSONDecoder().decode([Place].self, from: Data(contentsOf: URL(fileURLWithPath: file("sites", "json"))))) ?? []
        return mine + given.filter { g in !mine.contains { $0.id == g.id } }
    }
    var body: some View {
        VStack(spacing: 0) {
            top
            ZStack {
                WebScreen(web: browser.web).opacity(home ? 0 : 1)
                if home { start } else if let t = browser.trouble { message(t) }
            }
            if !home { bottom }
        }
        .background(Color(white: 0.07).ignoresSafeArea())
        .sheet(isPresented: $settings) { Settings(reader: reader) }
        .onAppear { browser.opened = { u, t in remember(u, t) } }
        .onChange(of: phase) { _, p in if p == .background, reader.state == .reading || reader.state == .busy { reader.playOrPause() } }
    }
    private func remember(_ u: URL, _ title: String) {
        guard u.scheme?.hasPrefix("http") == true, let h = u.host, !h.contains("duckduckgo") else { return }
        let p = Place(name: title.isEmpty ? h : title, url: u.absoluteString); var l = (try? JSONDecoder().decode([Place].self, from: saved)) ?? []
        l.removeAll { $0.id == p.id }; l.insert(p, at: 0); saved = (try? JSONEncoder().encode(Array(l.prefix(12)))) ?? Data()
    }
    private func go(_ t: String) { typing = false; if t.trimmingCharacters(in: .whitespaces).isEmpty { return }; reader.stop(); home = false; browser.open(t) }

    private var top: some View {
        HStack(spacing: 4) {
            if !home {
                icon("house", "Start screen") { reader.stop(); home = true }
                icon("chevron.left", "Back") { reader.stop(); browser.web.goBack() }.disabled(!browser.canBack)
            }
            TextField("Paste a link or search", text: $text)
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch).submitLabel(.go).focused($typing)
                .onSubmit { go(text) }.font(.subheadline).padding(.horizontal, 12).frame(height: 36).background(Color(white: 0.17), in: Capsule())
            if !home { icon(browser.loading ? "xmark" : "arrow.clockwise", browser.loading ? "Stop loading" : "Load again") { reader.stop(); if browser.loading { browser.web.stopLoading() } else { browser.web.reload() } } }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .overlay(alignment: .bottom) { if browser.loading && !home { ProgressView().progressViewStyle(.linear).frame(height: 2) } }
        .onChange(of: browser.address) { _, a in if !typing { text = a } }
        .onChange(of: typing) { _, t in if !t { text = home ? "" : browser.address } }
        .onChange(of: home) { _, h in text = h ? "" : browser.address }
    }
    private func icon(_ name: String, _ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: name).font(.system(size: 17, weight: .medium)).frame(width: 40, height: 40).contentShape(Rectangle()) }.accessibilityLabel(label)
    }
    private var start: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Manga Live").font(.largeTitle.bold()).padding(.top, 24)
                Text("Open a chapter, then press play. It reads the bubbles out loud and moves along by itself.").foregroundStyle(.secondary).padding(.bottom, 10)
                ForEach(places) { p in
                    Button { go(p.url) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(p.name).font(.headline).foregroundStyle(.white).lineLimit(2).multilineTextAlignment(.leading)
                            Text(p.id).font(.footnote).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(16).background(Color(white: 0.14), in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                Button { settings = true } label: { Label("Voice and settings", systemImage: "slider.horizontal.3").frame(maxWidth: .infinity, minHeight: 48) }.padding(.top, 8)
            }.padding(.horizontal, 20)
        }
    }
    private func message(_ t: String) -> some View {
        VStack(spacing: 14) { Image(systemName: "wifi.exclamationmark").font(.largeTitle); Text("This page didn't open").font(.headline); Text(t).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center); Button("Try again") { browser.open(browser.address.isEmpty ? text : browser.address) }.buttonStyle(.borderedProminent) }
            .padding(30).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(white: 0.07))
    }
    private var bottom: some View {
        VStack(spacing: 2) {
            if !reader.status.isEmpty { Text(reader.status).font(.footnote).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.center).padding(.horizontal, 16).padding(.top, 5) }
            HStack {
                Button { reader.right.toggle(); if reader.state != .idle { reader.start() } } label: {
                    VStack(spacing: 2) { Image(systemName: reader.right ? "arrow.left" : "arrow.right").font(.system(size: 17, weight: .semibold)); Text(reader.right ? "Manga" : "Webtoon").font(.system(size: 10)) }.frame(width: 60, height: 48)
                }.accessibilityLabel(reader.right ? "Reads right to left. Switch to left to right" : "Reads left to right. Switch to right to left")
                Spacer()
                big("backward.fill", 20, "Bubble before") { reader.skip(-1) }.disabled(reader.state == .idle)
                Button { reader.playOrPause() } label: {
                    Group { if reader.state == .busy { ProgressView().tint(.black) } else { Image(systemName: reader.state == .reading ? "pause.fill" : "play.fill").font(.system(size: 24)) } }
                        .foregroundStyle(.black).frame(width: 58, height: 58).background(.orange, in: Circle())
                }.accessibilityLabel(reader.state == .reading ? "Pause" : "Read").padding(.horizontal, 10).disabled(!reader.loaded)
                big("forward.fill", 20, "Next bubble") { reader.skip(1) }.disabled(reader.state == .idle)
                Spacer()
                Button { settings = true } label: { VStack(spacing: 2) { Image(systemName: "slider.horizontal.3").font(.system(size: 17, weight: .semibold)); Text("Settings").font(.system(size: 10)) }.frame(width: 60, height: 48) }
            }.padding(.horizontal, 10).padding(.vertical, 4)
        }
    }
    private func big(_ n: String, _ s: CGFloat, _ l: String, _ act: @escaping () -> Void) -> some View { Button(action: act) { Image(systemName: n).font(.system(size: s)).frame(width: 48, height: 48).contentShape(Rectangle()) }.accessibilityLabel(l) }
}

struct Settings: View {
    @ObservedObject var reader: Reader
    @AppStorage(Voice.speed) private var speed = 0.5
    @AppStorage(Voice.chosen) private var chosen = ""
    @State private var copied = false
    @State private var list = Voice.list
    @Environment(\.dismiss) private var dismiss
    private func kind(_ v: AVSpeechSynthesisVoice) -> String { v.quality == .premium ? "best" : v.quality == .enhanced ? "better" : "basic" }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Voice", selection: $chosen) { Text("Best one on this iPhone").tag(""); ForEach(list, id: \.identifier) { v in Text("\(v.name) (\(v.language.suffix(2)), \(kind(v)))").tag(v.identifier) } }
                    VStack(alignment: .leading) { Text("Speed"); Slider(value: $speed, in: 0.38...0.64) { Text("Speed") } minimumValueLabel: { Image(systemName: "tortoise") } maximumValueLabel: { Image(systemName: "hare") } }
                    Button("Hear it") { let v = reader.voice; if reader.state == .reading { reader.playOrPause() }; v.ready(); Task { _ = await v.say("Hey. This is how I sound when I read to you.") { _ in } } }.disabled(reader.state != .idle)
                } header: { Text("Narrator") } footer: { Text("Better voices are free: iPhone Settings, Accessibility, Read & Speak, Voices, English. Download one marked Enhanced or Premium.") }
                Section { Toggle("Show all bubbles it found", isOn: reader.$boxes) } footer: { Text("Blue boxes with the reading order.") }
                Section {
                    Text(reader.report).font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                    Button(copied ? "Copied" : "Copy") { UIPasteboard.general.string = reader.report; copied = true }
                } header: { Text("How fast it is on this iPhone") } footer: { Text("Only times and counts, nothing from what you read.") }
            }.navigationTitle("Settings").navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { dismiss() } }.onAppear { list = Voice.list }
        }.preferredColorScheme(.dark)
    }
}
