import Foundation

// Exercise the production loop with synthetic frames and a silent event recorder.
@main struct SessionFixtures {
    enum Failure: Error { case read }

    @MainActor static func main() async {
        let session = Session()
        func classify(_ text: String) -> MarkerFrame {
            MarkerFrame.classify([Observation(text: text, confidence: 1,
                box: CGRect(x: 0.005, y: 0.2, width: 0.99, height: 0.6), aspect: 50)])
        }
        let reply = classify("Synthetic reply")
        let frames: [MarkerFrame] = [.absent, .absent, reply, .rejected, reply, reply,
                                     reply, .rejected, reply, reply, .absent]
        var index = 0
        var events: [String] = []
        let loop = session.begin(allowed: { true }, read: {
            guard index < frames.count else { throw Failure.read }
            defer { index += 1 }
            return Sample(frame: frames[index], received: .now - .seconds(1))
        }, speakMarked: { events.append("say \(index) \($0.text)"); return .dispatched },
           silence: { events.append("stop \(index)") },
           blocked: { events.append("blocked \(index)") }, ready: {},
           failed: { events.append($0 ? "invalid" : "read error") })
        await loop.value
        precondition(events == ["stop 1", "stop 3", "stop 4", "blocked 4", "stop 5",
                                "say 6 Synthetic reply", "stop 8", "blocked 8", "stop 9",
                                "stop 11", "stop 11", "read error"])
        print("PASS silent baseline, interrupted confirmation, one submission, rejection, loss and read failure")

        for cancel in [true, false] {
            events = []
            index = 0
            var valid = true
            let task = session.begin(allowed: { valid }, read: {
                index += 1
                if index == 4 {
                    if cancel { session.stop() } else { valid = false }
                    await Task.yield()
                }
                return Sample(frame: index <= 2 ? .absent : reply, received: .now - .seconds(1))
            }, speakMarked: { _ in fatalError("stale confirmation reached speech") },
               silence: { events.append("stop \(index)") }, ready: {},
               failed: { events.append($0 ? "invalid" : "read error") })
            await task.value
            session.stop()
            precondition(events == ["stop 1", "stop 3", "stop 4"] + (cancel ? [] : ["invalid"]))
            print("PASS late confirmation discarded after", cancel ? "Stop" : "display invalidation")
        }

        // A callback arriving after replacement must neither speak nor stop the new session.
        for empty in [true, false] {
            var replacement: Task<Void, Never>?
            var newReads = 0
            var delivered = 0
            index = 0
            let stale = session.begin(allowed: { true }, read: {
                index += 1
                if index == 4 {
                    replacement = session.begin(allowed: { true }, read: {
                        newReads += 1
                        if newReads > 4 { throw Failure.read }
                        return Sample(frame: newReads <= 2 ? .absent : reply, received: .now - .seconds(1))
                    }, speakMarked: { _ in delivered += 1; return .dispatched },
                       silence: {}, ready: {}, failed: { _ in })
                    await Task.yield()
                    if empty { throw TemporaryReadFailure.emptyCapture }
                }
                return Sample(frame: index <= 2 ? .absent : reply, received: .now - .seconds(1))
            }, speakMarked: { _ in fatalError("old callback spoke") }, silence: {},
               ready: {}, failed: { _ in fatalError("old callback stopped replacement") })
            await stale.value
            await replacement?.value
            precondition(index == 4 && newReads == 5 && delivered == 1)
            print("PASS stale callback after replacement, empty =", empty)
        }

        let screen = CGRect(x: 0, y: 0, width: 900, height: 600)
        let region = CGRect(x: 50, y: 50, width: 500, height: 80)
        let controls = region.offsetBy(dx: 0, dy: 200)
        precondition(validArea(region, displays: [screen], regional: true, controls: controls))
        precondition(!validArea(region, displays: [screen], regional: true, controls: region))
        precondition(!validArea(region, displays: [screen], regional: false, controls: controls))
        precondition(!validArea(region.offsetBy(dx: -51, dy: 0), displays: [screen], regional: true, controls: controls))
        precondition(validArea(screen, displays: [screen], regional: false, controls: controls))
        print("PASS selected area containment, control overlap and whole display distinction")

        let long = classify(String(repeating: "x", count: 120))
        let variant = classify(String(repeating: "X", count: 120))
        for result in [Submission.dispatched, .aborted, .selectionFailed] {
            let sequence: [MarkerFrame] = [.absent, .absent, long, long, .rejected,
                                           long, long, .absent, variant, variant, long, long]
            var attempts = [Int]()
            index = 0
            let task = session.begin(allowed: { true }, read: {
                guard index < sequence.count else { throw Failure.read }
                defer { index += 1 }
                return Sample(frame: sequence[index], received: .now - .seconds(1))
            }, speakMarked: { accepted in
                precondition(accepted.text.count == 120)
                attempts.append(index)
                return result
            }, silence: {}, ready: {}, failed: { _ in })
            await task.value
            precondition(attempts == (result == .selectionFailed ? [4, 7] : [4]))
            print("PASS bounded attempts after", result)
        }

        // A failed preflight can recover once. A dispatch stays reserved even
        // after cancellation and a later equivalent spelling.
        index = 0
        var submissions = [Int]()
        let retryFrames: [MarkerFrame] = [.absent, .absent, reply, reply, reply, .rejected,
                                          reply, reply, .absent, reply, reply,
                                          classify("Synthetic REPLY!"), classify("Synthetic REPLY!")]
        let recovered = session.begin(allowed: { true }, read: {
            guard index < retryFrames.count else { throw Failure.read }
            defer { index += 1 }
            return Sample(frame: retryFrames[index], received: .now - .seconds(1))
        }, speakMarked: { _ in
            submissions.append(index)
            return submissions.count == 1 ? .selectionFailed : .dispatched
        }, silence: {}, ready: {}, failed: { _ in })
        await recovered.value
        precondition(submissions == [4, 8])
        print("PASS failed selection requires fresh confirmation and never replays a dispatch")

        enum Scenario: CaseIterable { case temporary, exhausted, explicit, recognition, stopped, invalid, afterDispatch }
        for scenario in Scenario.allCases {
            index = 0
            var attempts = [Int]()
            var failures = [Bool]()
            var valid = true
            var stops = [Int]()
            let task = session.begin(allowed: { valid }, read: {
                index += 1
                if index > 8 { throw Failure.read }
                switch scenario {
                case .explicit: throw Failure.read
                case .recognition: throw NSError(domain: "SyntheticVision", code: -6662)
                case .exhausted: throw TemporaryReadFailure.emptyCapture
                case .invalid:
                    valid = false
                    throw TemporaryReadFailure.emptyCapture
                case .stopped:
                    session.stop()
                    throw TemporaryReadFailure.emptyCapture
                case .temporary:
                    if index == 4 { throw TemporaryReadFailure.emptyCapture }
                    if index == 5 { throw TemporaryReadFailure.emptyCapture }
                case .afterDispatch:
                    if index == 5 { throw TemporaryReadFailure.emptyCapture }
                }
                return Sample(frame: index <= 2 ? .absent : reply, received: .now - .seconds(1))
            }, speakMarked: { _ in attempts.append(index); return .dispatched },
               silence: { stops.append(index) }, ready: {}, failed: { failures.append($0) })
            await task.value
            switch scenario {
            case .temporary: precondition(attempts == [7] && stops.contains(4) && stops.contains(5))
            case .afterDispatch: precondition(attempts == [4] && stops.contains(5))
            case .exhausted: precondition(index == 3 && attempts.isEmpty && failures == [false])
            case .explicit, .recognition: precondition(index == 1 && failures == [false])
            case .stopped: precondition(index == 1 && failures.isEmpty && attempts.isEmpty)
            case .invalid: precondition(index == 1 && failures == [true] && attempts.isEmpty)
            }
            print("PASS read recovery", scenario)
        }
    }
}
