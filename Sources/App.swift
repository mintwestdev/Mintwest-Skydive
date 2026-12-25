import SwiftUI
import ScreenCaptureKit

@main
struct ReplyReaderCatApp: App {
    @StateObject private var monitor = Monitor()
    var body: some Scene {
        Window("Reply Reader Cat", id: "reader") {
            Controls(model: monitor)
                .background(ReaderAnchor(monitor: monitor))
                .onAppear { monitor.appear() }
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
            Text("Both areas require a matching cat pair. Any visible app can supply one.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Uses macOS system speech. The voice may vary. Audio may continue after Stop.")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            Picker("Scan area", selection: $model.useRegion) {
                Text("Whole display").tag(false)
                Text("Selected region").tag(true)
            }.pickerStyle(.segmented).disabled(model.busy)
            if model.useRegion {
                HStack {
                    if let r = model.region {
                        Text("\(Int(r.width)) × \(Int(r.height)) pt at (\(Int(r.minX)), \(Int(r.minY)))")
                    } else { Text("No region selected") }
                    Spacer()
                    Button("Select Region…") { model.choose() }.disabled(model.busy)
                }
            } else {
                Picker("Search display", selection: $model.displayIndex) {
                    Text("Automatic · reader display").tag(-1)
                    ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { index, screen in
                        Text("\(index + 1) · \(screen.localizedName)").tag(index)
                    }
                }.disabled(model.busy)
            }
            if model.busy {
                Text("Checking for a single marked line").font(.headline)
            } else {
                Text("🐱 your reply 🐱")
                    .font(.title3.bold())
            }
            Text(model.useRegion
                ? "Keep controls outside the region. Include one complete marked line with clear margins."
                : "The entire display is scanned. Any matching cat pair could trigger speech.")
                .fixedSize(horizontal: false, vertical: true)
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
                    .disabled(!model.busy && model.useRegion && model.region == nil)
            }
        }.padding(24).frame(width: 450)
    }
}

@MainActor final class Monitor: ObservableObject {
    @Published private var startup = Startup()
    @Published private(set) var waitingForAccess = false
    private var startupTask: Task<Void, Never>?
    var busy: Bool { running || startup.pending }

    func appear() {
        guard !useRegion else { return }
        startup.appear()
        if startup.pending && startupTask == nil { awaitAccess() }
    }

    private func awaitAccess() {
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
        let step = startup.advance(regional: useRegion, window: window != nil,
                                   selected: selected, count: screens.count,
                                   authorized: CGPreflightScreenCaptureAccess())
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
        case .requestAccess:
            status = "Allow Screen Recording for this copy only. Monitoring starts automatically once allowed."
            CGRequestScreenCaptureAccess()
        case .waitForAccess:
            let note = "Waiting for Screen Recording. Check Privacy & Security → Screen & System Audio Recording. An enabled older copy may differ. Reopen this exact app if required. Stop cancels waiting."
            if status != note { status = note }
        case .start(let index):
            guard !useRegion, index == selected else { stop(); return }
            displayIndex = index
            beginReading()
        }
    }

    @Published var useRegion = false {
        didSet { status = useRegion ? "Check the region before starting." : "Choose a display." }
    }
    @Published private(set) var region: CGRect?
    private var controls: NSWindow?
    private var overlays: [Shade] = []
    @Published var displayIndex = -1
    private var sessionID = UUID()
    var target: CGRect? {
        if useRegion { return region }
        let frames = displays
        return frames.indices.contains(displayIndex) ? frames[displayIndex] : nil
    }

    @Published var running = false
    @Published var status = "Preparing Cat pair monitoring…"
    private let session = Session()
    fileprivate weak var readerView: NSView?
    private var readerWindow: NSWindow? { readerView?.window }

    private var displays: [CGRect] {
        guard let primary = NSScreen.screens.first else { return [] }
        return NSScreen.screens.map { displayRect($0.frame, primaryHeight: primary.frame.height) }
    }

    private func allowed(_ rect: CGRect, token: UUID, regional: Bool) -> Bool {
        guard token == sessionID, regional == useRegion, target == rect,
              let primary = NSScreen.screens.first, let window = readerWindow else { return false }
        return validArea(rect, displays: displays, regional: regional,
                         controls: displayRect(window.frame, primaryHeight: primary.frame.height))
    }

    func choose() {
        guard useRegion, !busy, overlays.isEmpty else { return }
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
            else { status = "Check the region and click Start." }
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
        session.stop()
        if running { sessionID = UUID() }
        running = false
        status = "Monitoring stopped. Audio may continue."
    }

    func start() {
        guard !busy else { return }
        if useRegion {
            guard region != nil, overlays.isEmpty else { return }
            beginReading()
            return
        }
        startup.retry()
        awaitAccess()
    }

    private func beginReading() {
        guard let region = target, !running else {
            status = "Select a display and click Start."
            return
        }
        let token = sessionID
        let regional = useRegion
        guard allowed(region, token: token, regional: regional) else {
            status = "Check the scan area and keep controls outside a selected region."
            return
        }
        guard CGPreflightScreenCaptureAccess() else {
            status = "Screen Recording access required. Allow it in System Settings, then reopen."
            return
        }
        running = true
        status = "Waiting for stable baseline…"
        let systemSpeech = NativeSpeech()
        session.begin(allowed: {
            self.running && CGPreflightScreenCaptureAccess() && self.allowed(region, token: token, regional: regional)
        }, read: {
            try Task.checkCancellation()
            let image: CGImage = try await withCheckedThrowingContinuation { continuation in
                SCScreenshotManager.captureImage(in: region) { image, error in
                    continuation.resume(with: captureResult(image, error))
                }
            }
            try Task.checkCancellation()
            // Start the spacing clock only once a fresh screenshot is in hand.
            let received = ContinuousClock.now
            return try await Self.recognize(image, received: received)
        }, speakMarked: { reply in
            systemSpeech.speak(reply)
        }, silence: {
            systemSpeech.cancel()
        }, blocked: {
            let message = "Unclear cat pair. Keep one complete line visible."
            if self.status != message { self.status = message }
        }, ready: {
            let message = "Watching for marked replies"
            if self.status != message { self.status = message }
        }, failed: { invalidRegion in
            self.sessionID = UUID()
            self.running = false
            self.status = invalidRegion
                ? "Stopped. Check Screen Recording access and the scan area. Keep controls outside a selected region."
                : "Capture or OCR failed. Check access and the scan area."
        })
    }

    nonisolated private static func recognize(_ image: CGImage, received: ContinuousClock.Instant) async throws -> Sample {
        try Task.checkCancellation()
        let frame = try CatDetector.read(image)
        try Task.checkCancellation()
        return Sample(frame: frame, received: received)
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
            ("Drag around a complete cat pair on one display    •    Esc to cancel" as NSString)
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
