import SwiftUI
import Network

struct Msg: Decodable { var t: String?; var a: String?; var p: Bool?; var art: String? }

final class Link: ObservableObject {
    @Published var title = "Plug in the cable"
    @Published var artist = ""
    @Published var playing = false
    @Published var art: UIImage?
    private var listener: NWListener?
    private var conn: NWConnection?
    private var buf = Data()

    func start() {
        listener?.cancel()
        let params = NWParameters.tcp
        params.requiredInterfaceType = .loopback   // USB only, not reachable over Wi-Fi
        params.allowLocalEndpointReuse = true
        listener = try? NWListener(using: params, on: 8766)
        listener?.newConnectionHandler = { [weak self] c in
            guard let self = self else { return }
            self.conn?.cancel()
            self.conn = c
            self.buf = Data()
            c.start(queue: .main)
            self.read(c)
        }
        listener?.start(queue: .main)
    }
    func send(_ s: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        conn?.send(content: Data((s + "\n").utf8), completion: .idempotent)
    }
    private func read(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] d, _, done, err in
            guard let self = self, c === self.conn else { return }
            if let d = d { self.buf.append(d) }
            while let i = self.buf.firstIndex(of: 10) {
                self.handle(Data(self.buf[self.buf.startIndex..<i]))
                self.buf.removeSubrange(self.buf.startIndex...i)
            }
            if done || err != nil { self.title = "Plug in the cable"; self.artist = ""; self.art = nil }
            else { self.read(c) }
        }
    }
    private func handle(_ line: Data) {
        guard let m = try? JSONDecoder().decode(Msg.self, from: line) else { return }
        if let t = m.t {
            if t != title { art = nil }
            title = t.isEmpty ? "Nothing playing" : t
            artist = m.a ?? ""
            playing = m.p ?? false
        }
        if let h = m.art {
            let c = Array(h.utf8)
            let bytes = stride(from: 0, to: c.count - 1, by: 2).compactMap { UInt8(String(decoding: c[$0...$0+1], as: UTF8.self), radix: 16) }
            art = UIImage(data: Data(bytes))
        }
    }
}

struct ContentView: View {
    @StateObject var link = Link()
    @Environment(\.scenePhase) var phase
    func key(_ icon: String, _ cmd: String) -> some View {
        Button { link.send(cmd) } label: {
            Image(systemName: icon).font(.title).frame(maxWidth: .infinity, minHeight: 68)
                .background(Color.white.opacity(0.1)).cornerRadius(14)
        }
    }
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            if let a = link.art { Image(uiImage: a).resizable().scaledToFit().cornerRadius(12) }
            Text(link.title).font(.title2.bold()).multilineTextAlignment(.center)
            Text(link.artist).foregroundColor(.secondary)
            Spacer()
            HStack { key("backward.fill", "prev"); key(link.playing ? "pause.fill" : "play.fill", "play"); key("forward.fill", "next") }
            HStack { key("speaker.wave.1.fill", "down"); key("speaker.slash.fill", "mute"); key("speaker.wave.3.fill", "up") }
        }
        .padding(24).foregroundColor(.white).background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { link.start(); UIApplication.shared.isIdleTimerDisabled = true }
        .onChange(of: phase) { p in if p == .active { link.start() } }
    }
}

@main struct RemoteApp: App { var body: some Scene { WindowGroup { ContentView() } } }
