@main struct StartupFixtures {
    static func main() {
        func check(_ pass: Bool, _ name: String) {
            precondition(pass, name)
            print("PASS", name)
        }
        var policy = Startup()
        func poll(_ allowed: Bool, marked: Bool = true, window: Bool = true,
                  index: Int? = 1, count: Int = 2, voice: Bool = true) -> Startup.Step {
            policy.advance(marked: marked, window: window, selected: index, count: count,
                           voice: voice, authorized: allowed)
        }
        check(Startup.preferredDisplay(count: 2, windowIndex: 1) == 1, "reader display preferred")
        check(Startup.preferredDisplay(count: 1, windowIndex: 2) == 0, "primary fallback")
        check(Startup.preferredDisplay(count: 0, windowIndex: nil) == nil, "no invented display")
        func screen(_ window: Int?, _ choice: Int = -1) -> Int? {
            Startup.preferredDisplay(count: 2, windowIndex: window, selection: choice)
        }
        check(screen(nil) == 0 && screen(1) == 1, "automatic choice follows attachment")
        check(screen(1, 0) == 0 && screen(0, 3) == nil, "respect manual selection and reject invalid index")
        var moving = Startup()
        moving.appear()
        func onDisplay(_ window: Int?, authorized: Bool) -> Startup.Step {
            moving.advance(marked: true, window: true, selected: screen(window), count: 2,
                           voice: true, authorized: authorized)
        }
        check(onDisplay(nil, authorized: false) == .requestAccess &&
              onDisplay(1, authorized: true) == .start(1), "resolve display at grant")
        policy.appear()
        check(poll(false, window: false) == .waitForWindow, "wait for window")
        check(poll(false) == .requestAccess, "first prompt")
        check(poll(false) == .waitForAccess && poll(false) == .waitForAccess, "no prompt loop")
        check(poll(true) == .start(1) && poll(true) == .idle, "grant starts once")
        policy.stop()
        policy.appear()
        check(poll(true) == .idle, "Stop survives view reappearance")
        policy.retry()
        check(poll(false) == .requestAccess, "explicit retry")
        policy.stop()
        check(poll(true) == .idle, "late grant after Stop")
        policy.retry()
        check(poll(true, index: nil, count: 0) == .noDisplay && poll(true) == .idle, "missing display")
        policy.retry()
        check(poll(true, count: 1) == .noDisplay, "stale index")
        policy.retry()
        check(poll(false, voice: false) == .noVoice, "no voice before permission request")
        policy.retry()
        check(poll(true, marked: false) == .idle, "never auto-start unrestricted region")
        policy.retry()
        check(poll(true, window: false, count: 0) == .noDisplay, "no display before window")
        policy.retry()
        for _ in 1...9 { precondition(poll(false, window: false) == .waitForWindow) }
        check(poll(false, window: false) == .windowUnavailable && !policy.pending, "bounded window wait")
        check(poll(true) == .idle, "late attachment cannot restart after timeout")
        policy.retry()
        check(poll(true, window: false) == .waitForWindow && poll(true) == .start(1), "retry after attachment")
        policy.retry()
        check(poll(false) == .requestAccess && poll(false, window: false) == .waitForWindow &&
              poll(false) == .waitForAccess, "reattachment cannot repeat prompt")
        policy.stop()
        check(poll(true) == .idle, "stop during access wait")
        policy = Startup()
        policy.appear()
        check(poll(true, index: 0) == .start(0), "authorized launch")
    }
}
