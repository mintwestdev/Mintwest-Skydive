// Pure launch policy. No AppKit, capture APIs, audio or persistence.
struct Startup {
    enum Step: Equatable {
        case idle, waitForWindow, noDisplay, noVoice, requestAccess, waitForAccess, start(Int)
    }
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
    }

    static func preferredDisplay(count: Int, windowIndex: Int?) -> Int? {
        guard count > 0 else { return nil }
        if let index = windowIndex, (0..<count).contains(index) { return index }
        return 0
    }

    mutating func advance(marked: Bool, window: Bool, selected: Int?, count: Int,
                          voice: Bool, authorized: Bool) -> Step {
        guard pending else { return .idle }
        guard marked else { stop(); return .idle }
        guard window else { return .waitForWindow }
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
