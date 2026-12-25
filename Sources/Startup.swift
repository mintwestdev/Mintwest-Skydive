// Pure launch policy. No AppKit, capture APIs, audio or persistence.
struct Startup {
    enum Step: Equatable {
        case idle, waitForWindow, windowUnavailable, noDisplay, noVoice, requestAccess, waitForAccess, start(Int)
    }
    private var missingWindowPolls = 0
    private var appeared = false
    private var requested = false
    private(set) var pending = false

    mutating func appear() {
        guard !appeared else { return }
        appeared = true
        pending = true
    }

    mutating func stop() {
        appeared = true
        pending = false
    }

    mutating func retry() {
        appeared = true
        pending = true
        requested = false
        missingWindowPolls = 0
    }

    static func preferredDisplay(count: Int, windowIndex: Int?, selection: Int = -1) -> Int? {
        guard count > 0 else { return nil }
        if selection != -1 { return (0..<count).contains(selection) ? selection : nil }
        if let index = windowIndex, (0..<count).contains(index) { return index }
        return 0
    }

    mutating func advance(marked: Bool, window: Bool, selected: Int?, count: Int,
                          voice: Bool, authorized: Bool) -> Step {
        guard pending else { return .idle }
        guard marked else { stop(); return .idle }
        guard count > 0 else { stop(); return .noDisplay }
        guard window else {
            missingWindowPolls += 1
            if missingWindowPolls < 10 { return .waitForWindow }
            stop()
            return .windowUnavailable
        }
        missingWindowPolls = 0
        guard let selected, (0..<count).contains(selected) else {
            stop()
            return .noDisplay
        }
        guard voice else { stop(); return .noVoice }
        guard authorized else {
            if requested { return .waitForAccess }
            requested = true
            return .requestAccess
        }
        pending = false
        return .start(selected)
    }
}
