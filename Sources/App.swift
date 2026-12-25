import SwiftUI
import ScreenCaptureKit
import AVFoundation

@main
struct ReplyReaderCatApp: App {
    @StateObject private var monitor = Monitor()
    var body: some Scene {
        Window("Reply Reader Cat", id: "reader") {
            Controls(model: monitor)
                .background(ReaderAnchor(monitor: monitor))
                .onAppear { monitor.appear() }
                .onReceive(NotificationCenter.default.publisher(for: AVSpeechSynthesizer.availableVoicesDidChangeNotification)) { _ in
                    monitor.refreshVoices()
                }
                .onDisappear { monitor.stop() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    monitor.stop()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
                    monitor.reset()
                }
        }
        .windowResizability(.contentSize)
    }
}

// Follow the actual SwiftUI controls even when another window is key.
// Reading view.window during polling also handles attachment after onAppear.
private struct ReaderAnchor: NSViewRepresentable {
    let monitor: Monitor

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        monitor.readerView = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        monitor.readerView = view
    }
}

struct Controls: View {
    @ObservedObject var model: Monitor
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "waveform.circle.fill").font(.system(size: 42)).foregroundStyle(.teal)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Skydive replies").font(.title2.bold())
                    Text("English • On-device OCR").foregroundStyle(.secondary)
                }
            }
            Toggle("Experimental system speech · marked replies only", isOn: Binding(
                get: { model.native }, set: model.chooseNative
            )).disabled(model.busy || !model.marked)
            if model.native {
                Text("Uses the Mac’s system speech path. Voice may differ from Siri. Stop requests cancellation, but audio may continue. No native preview.")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Picker("Voice", selection: Binding(get: { model.selectedID }, set: model.selectVoice)) {
                            if model.voices.isEmpty { Text("No English voice").tag("") }
                            ForEach(model.voices) { voice in Text(voice.label).tag(voice.id) }
                        }
                        .disabled(model.busy || model.voices.isEmpty)
                        Button(model.previewing ? "Stop Preview" : "Preview") {
                            model.togglePreview()
                        }
                        .disabled(model.busy || (model.voices.isEmpty && !model.previewing))
                    }
                    if let note = model.voiceNote {
                        Text(note).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Picker("Input", selection: $model.marked) {
                Text("Cat pair").tag(true)
                Text("Region • all text").tag(false)
            }.pickerStyle(.segmented).disabled(model.busy || model.native)
            if model.marked {
                Picker("Search display", selection: $model.displayIndex) {
                    Text("Automatic · reader display").tag(-1)
                    ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { index, screen in
                        Text("\(index + 1) · \(screen.localizedName)").tag(index)
                    }
                }.disabled(model.busy)
                if model.busy {
                    Text("Checking for a single marked line").font(.headline)
                } else {
                    Text("🐱 your reply 🐱")
                        .font(.title3.bold())
                }
                Text(model.running
                    ? "Scanning the whole display. Any matching cat pair could trigger speech."
                    : "Use one short line with spaces on a plain background. The entire display is scanned. Cat pairs are not proof of authorship.")
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                GroupBox {
                    HStack {
                        Image(systemName: "viewfinder")
                        if let r = model.region {
                            Text("\(Int(r.width)) × \(Int(r.height)) pt at (\(Int(r.minX)), \(Int(r.minY)))").monospacedDigit()
                        } else { Text("No region selected") }
                        Spacer()
                        Button("Select Region…") { model.choose() }.disabled(model.busy)
                    }.padding(8)
                }
                Text("Reads any new text here, including other tabs and private notifications. No marker check.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !model.busy && !model.native {
                Text("Preview checks the voice only. Start reads new replies aloud after a silent baseline.")
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            if model.waitingForAccess {
                Text("This copy: " + Bundle.main.bundleURL.path)
                    .textSelection(.enabled).font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Circle().fill(model.running ? Color.teal : .secondary).frame(width: 9, height: 9)
                Text(model.status).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(model.busy ? "Stop" : "Start") {
                    if model.busy { model.stop() } else { model.start() }
                }.buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(!model.busy && !model.marked && model.target == nil)
            }
        }.padding(24).frame(width: 450)
    }
}

@MainActor final class Monitor: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var native = false

    func chooseNative(_ enabled: Bool) {
        guard !running, marked else { return }
        stopPreview()
        native = enabled
        status = enabled ? "Experimental system speech selected." : "AVFoundation selected."
    }

    @Published private(set) var voices: [VoiceOption] = []
    @Published private(set) var selectedID = ""
    @Published private(set) var previewing = false
    @Published private var saveFailed = false
    private let preference = VoicePreference(file: Bundle.main.bundleURL
        .deletingLastPathComponent().appendingPathComponent(".replyreader-cat-voice"))
    private var preferred: String?
    private var preview: AVSpeechSynthesizer?

    override init() {
        super.init()
        preferred = preference.load()
        refreshVoices()
    }

    var voiceNote: String? {
        if voices.isEmpty { return "No supported English voice is available on this Mac." }
        if saveFailed { return "Couldn’t save this voice. The choice applies to this launch only." }
        if let preferred, preferred != selectedID {
            return "Saved voice unavailable. Using the displayed voice for now."
        }
        return nil
    }

    func refreshVoices() {
        voices = VoiceOption.installed()
        selectedID = voices.first { $0.id == preferred }?.id ?? voices.first?.id ?? ""
        if !native && voices.isEmpty { stopPreview(); if running { stop() } }
    }

    func selectVoice(_ id: String) {
        guard !running, voices.contains(where: { $0.id == id }) else { return }
        stopPreview()
        preferred = id
        selectedID = id
        do {
            try preference.save(id)
            saveFailed = false
        } catch { saveFailed = true }
    }

    private func speak(_ text: String, through speaker: AVSpeechSynthesizer) {
        guard let (choice, voice) = VoiceOption.resolve(preferred, in: voices, lookup: {
            AVSpeechSynthesisVoice(identifier: $0)
        }) else {
            stop()
            refreshVoices()
            status = "Speech unavailable. Try Preview before restarting."
            return
        }
        selectedID = choice.id
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        speaker.speak(utterance)
    }

    func togglePreview() {
        guard !native, !running else { return }
        if previewing { stopPreview(); return }
        refreshVoices()
        guard !voices.isEmpty else { return }
        let sample = AVSpeechSynthesizer()
        sample.delegate = self
        preview = sample
        previewing = true
        speak("Hi there. Here's how your replies will sound.", through: sample)
    }

    private func stopPreview() {
        preview?.delegate = nil
        preview?.stopSpeaking(at: .immediate)
        preview = nil
        previewing = false
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finishedPreview(synthesizer)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finishedPreview(synthesizer)
    }

    private nonisolated func finishedPreview(_ synthesizer: AVSpeechSynthesizer) {
        Task { @MainActor [weak self] in
            guard let self, self.preview === synthesizer else { return }
            self.preview = nil
            self.previewing = false
        }
    }

    @Published private var startup = Startup()
    @Published private(set) var waitingForAccess = false
    private var startupTask: Task<Void, Never>?
    var busy: Bool { running || startup.pending }

    func appear() {
        startup.appear()
        if startup.pending && startupTask == nil { awaitAccess() }
    }

    private func awaitAccess() {
        stopPreview()
        refreshVoices()
        startupTask = Task { [weak self] in
            while !Task.isCancelled, self?.startup.pending == true {
                self?.checkStartup()
                guard self?.startup.pending == true else { return }
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
    }

    private func checkStartup() {
        guard startup.pending, !running else { return }
        let screens = NSScreen.screens
        // The anchor can attach before window.screen settles. Keep automatic
        // selection provisional while awaiting consent, then pin it for this run.
        let window = readerWindow
        let preferred = window?.screen.flatMap { screens.firstIndex(of: $0) }
        let selected = Startup.preferredDisplay(count: screens.count, windowIndex: preferred,
                                                selection: displayIndex)
        let step = startup.advance(marked: marked, window: window != nil,
                                   selected: selected, count: screens.count,
                                   voice: native || !voices.isEmpty, authorized: CGPreflightScreenCaptureAccess())
        let waiting = step == .requestAccess || step == .waitForAccess
        if waitingForAccess != waiting { waitingForAccess = waiting }
        switch step {
        case .idle: break
        case .waitForWindow:
            status = "Connecting to the reader window…"
        case .windowUnavailable:
            status = "Reader window unavailable. Click Start to retry. No capture started."
        case .noDisplay:
            displayIndex = -1
            status = "No usable display. Connect a display, then click Start."
        case .noVoice:
            status = "No English voice available. Choose a speech option, then click Start."
        case .requestAccess:
            status = "Allow Screen Recording for this copy only. Monitoring starts automatically once allowed."
            CGRequestScreenCaptureAccess()
        case .waitForAccess:
            let note = "Waiting for Screen Recording. Check Privacy & Security → Screen & System Audio Recording. An enabled older copy may differ. Reopen this exact app if required. Stop cancels waiting."
            if status != note { status = note }
        case .start(let index):
            guard marked, index == selected else { stop(); return }
            displayIndex = index
            beginReading()
        }
    }

    @Published var marked = true {
        didSet { status = marked ? "Choose a display and set up the marker." : "Check the region before starting." }
    }
    @Published var displayIndex = -1
    private var sessionID = UUID()
    var target: CGRect? {
        if !marked { return region }
        let frames = displays
        return frames.indices.contains(displayIndex) ? frames[displayIndex] : nil
    }

    @Published var region: CGRect?
    @Published var running = false
    @Published var status = "Preparing Cat pair monitoring…"
    private let session = Session()
    private var controls: NSWindow?
    private var overlays: [Shade] = []
    fileprivate weak var readerView: NSView?
    private var readerWindow: NSWindow? { readerView?.window }

    private var displays: [CGRect] {
        guard let primary = NSScreen.screens.first else { return [] }
        return NSScreen.screens.map { displayRect($0.frame, primaryHeight: primary.frame.height) }
    }

    private func allowed(_ rect: CGRect, token: UUID?) -> Bool {
        guard let primary = NSScreen.screens.first, let window = readerWindow,
              captureBounds(rect, displays: displays) == rect else { return false }
        if let token {
            return marked && token == self.sessionID && target == rect && displays.contains(rect)
        }
        guard !marked else { return false }
        return !displayRect(window.frame, primaryHeight: primary.frame.height).intersects(rect)
    }

    func choose() {
        stopPreview()
        guard let readerWindow else { status = "Reader window unavailable."; return }
        controls = readerWindow
        controls?.orderOut(nil)
        overlays = NSScreen.screens.map { screen in
            let shade = Shade(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            shade.setFrame(screen.frame, display: false)
            shade.isReleasedWhenClosed = false
            shade.level = .screenSaver
            shade.isOpaque = false
            shade.backgroundColor = .clear
            shade.isMovable = false
            shade.finish = { [weak self] selection in self?.finish(selection) }
            let surface = Selection(frame: NSRect(origin: .zero, size: screen.frame.size))
            shade.contentView = surface
            shade.makeKeyAndOrderFront(nil)
            shade.makeFirstResponder(surface)
            return shade
        }
    }

    private func finish(_ selection: CGRect?) {
        overlays.forEach { $0.orderOut(nil) }
        overlays.removeAll()
        if let selection, let primary = NSScreen.screens.first {
            region = captureBounds(displayRect(selection, primaryHeight: primary.frame.height), displays: displays)
            if region == nil { status = "Select a larger region on one display." }
            else {
            status = "Start when existing text is settled." }
        }
        controls?.makeKeyAndOrderFront(nil)
        controls = nil
    }

    func reset() {
        if !overlays.isEmpty { finish(nil) }
        stop()
        region = nil
        displayIndex = -1
        status = "Display changed. Check your selection and click Start."
    }

    func stop() {
        startup.stop()
        waitingForAccess = false
        startupTask?.cancel()
        startupTask = nil
        stopPreview()
        session.stop()
        if running && marked { sessionID = UUID() }
        running = false
        status = native ? "Monitoring stopped. Audio may continue." : "Stopped."
    }

    func start() {
        guard !busy else { return }
        if marked {
            startup.retry()
            awaitAccess()
        } else if !native {
            beginReading()
        }
    }

    private func beginReading() {
        guard let region = target, !running, !native || marked else {
            status = "No capture area. Select a display or region and click Start."
            return
        }
        let token = marked ? sessionID : nil
        stopPreview()
        if !native {
            refreshVoices()
            guard !voices.isEmpty else { return }
        }
        guard allowed(region, token: token) else {
            status = "Move controls outside the selection or reselect the region."
            return
        }
        guard CGPreflightScreenCaptureAccess() else {
            status = "Screen Recording access required. Allow it in System Settings, then reopen."
            if !marked { CGRequestScreenCaptureAccess() }
            return
        }
        running = true
        status = "Waiting for stable baseline…"
        let useNative = native
        let systemSpeech = useNative ? NativeSpeech() : nil
        let speaker = useNative ? nil : AVSpeechSynthesizer()
        session.begin(allowed: {
            self.running && self.native == useNative && self.allowed(region, token: token)
        }, read: {
            try Task.checkCancellation()
            let image = try await SCScreenshotManager.captureImage(in: region)
            try Task.checkCancellation()
            // Start the spacing clock only once a fresh screenshot is in hand.
            let received = ContinuousClock.now
            return try await Self.recognize(image, token: token, received: received)
        }, speakRegion: { text in
            guard token == nil, let speaker else { self.stop(); return }
            self.speak(text, through: speaker)
        }, speakMarked: { reply in
            guard token != nil else { self.stop(); return }
            if let systemSpeech {
                systemSpeech.speak(reply)
            } else if let speaker {
                self.speak(reply.text, through: speaker)
            }
        }, silence: {
            systemSpeech?.cancel()
            speaker?.stopSpeaking(at: .immediate)
        }, blocked: {
            let message = "Unclear cat pair. Keep one complete line visible."
            if self.status != message { self.status = message }
        }, ready: {
            let message = token == nil ? "Watching for new text" : "Watching for marked replies"
            if self.status != message { self.status = message }
        }, failed: { invalidRegion in
            if token != nil { self.sessionID = UUID() }
            self.running = false
            self.status = invalidRegion
                ? "Stopped. Check the selection and control window position."
                : "Capture or OCR failed. Check access and reselect the region."
        })
    }

    nonisolated private static func recognize(_ image: CGImage, token: UUID?, received: ContinuousClock.Instant) async throws -> Sample {
        try Task.checkCancellation()
        if token != nil {
            let frame = try CatDetector.read(image)
            try Task.checkCancellation()
            return .marked(frame, received: received)
        }
        return .region(try OCR.lines(in: image))
    }
}

final class Shade: NSWindow {
    var finish: ((CGRect?) -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { finish?(nil) }
}

final class Selection: NSView {
    private var anchor = CGPoint.zero
    private var box = CGRect.zero
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { (window as? Shade)?.finish?(nil) }
    }
    override func mouseDown(with event: NSEvent) {
        anchor = event.locationInWindow
        box = .zero
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        let p = event.locationInWindow
        box = CGRect(x: min(anchor.x, p.x), y: min(anchor.y, p.y),
                     width: abs(p.x-anchor.x), height: abs(p.y-anchor.y)).intersection(bounds)
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        guard box.width >= 30, box.height >= 15, let shade = window as? Shade else { return }
        shade.finish?(shade.convertToScreen(box))
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.45).setFill()
        bounds.fill(using: .copy)
        if box.isEmpty {
            ("Drag around replies on one display    •    Esc to cancel" as NSString)
                .draw(at: CGPoint(x: 32, y: bounds.height - 80),
                      withAttributes: [.foregroundColor: NSColor.white, .font: NSFont.boldSystemFont(ofSize: 18)])
        } else {
            NSColor.clear.setFill()
            box.fill(using: .copy)
            NSColor.systemTeal.setStroke()
            let border = NSBezierPath(rect: box)
            border.lineWidth = 3
            border.stroke()
        }
    }
}
