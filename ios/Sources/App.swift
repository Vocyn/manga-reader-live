import SwiftUI

@main
struct MangaLive: App {
    @StateObject private var shell = Shell()
    var body: some Scene { WindowGroup { Main(shell: shell) } }
}

struct Main: View {
    @ObservedObject var shell: Shell
    @Environment(\.scenePhase) private var phase
    var body: some View {
        Screen(shell: shell)
            .ignoresSafeArea()
            .background(Color(uiColor: Shell.color(shell.room)).ignoresSafeArea())
            .preferredColorScheme(shell.bright ? .light : .dark)
            .onChange(of: phase) { _, p in if p == .background { shell.reader.pause() } }
            .task { await Check.run(shell) }
    }
}

struct Screen: UIViewRepresentable {
    let shell: Shell
    func makeUIView(context: Context) -> Stack { shell.stack }
    func updateUIView(_ v: Stack, context: Context) {}
}
