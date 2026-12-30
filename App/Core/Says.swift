import Foundation

/// What the screens say and decide, apart from how they look. Kept out of the screens so that every line can be tested without a Mac.
extension Shot {
    /// `nobody`: Swap places found no person in the photo.
    func headline(nobody: Bool) -> String {
        if nobody { return "Photo saved" }
        return switch outcome {
        case .saved: "Nothing to fix"
        case .asking: "Ready to save"
        case .failed, .refused: "Not saved yet"
        }
    }

    func message(nobody: Bool) -> String {
        if nobody { return "No person was found in this photo, so there is no outline to swap." }
        return switch outcome {
        case .saved: "Saved to Photos. No watermark."
        case .asking: "Your iPhone asks next if the app may add photos. It cannot see your other photos."
        case .failed: "The photo could not be saved. Check that your iPhone has free space."
        case .refused: "Adding to Photos is turned off. You can still share this photo."
        }
    }
}

extension AppModel {
    enum AfterAgain { case warn, price, close }

    /// A photo that is not in Photos is never thrown away without asking.
    func again(after shot: Shot) -> AfterAgain {
        if !shot.saved { return .warn }
        return shouldShowPrice(after: shot) ? .price : .close
    }

    /// The line at the bottom of the camera picture. `over`: it has been up long enough.
    func hint(tipsOpen: Bool, over: Bool) -> String? {
        if tipsOpen { return nil }
        if swapHint { return "Hand over the phone, then stand in the outline" }
        return hintDone || over ? nil : "Drag or pinch the outline"
    }

    /// False for a pose that needs the plan.
    func choose(_ pose: Pose) -> Bool {
        guard access.canUse(pose) else { return false }
        select(pose)
        return true
    }
}

/// The words on the buttons of the camera: what is written there, and what VoiceOver reads.
extension AppModel {
    var timerWords: (shown: String, read: String) {
        timer > 0 ? (String(localized: "\(timer) s"), String(localized: "Timer, \(timer) seconds")) : ("Timer", "Timer, off")
    }
    func timerChoice(_ seconds: Int) -> String { seconds == 0 ? "No timer" : String(localized: "\(seconds) seconds") }
}

extension Camera {
    var flashIcon: String { flash ? "bolt.fill" : "bolt.slash" }
    var flashWords: String { flash ? "Flash, on" : "Flash, off" }
    var switchWords: String { front ? "Use the back camera" : "Use the front camera" }
}

extension Store {
    /// In place of the price, while there is none.
    var noPrice: String { loading ? "Getting the price" : "The price did not load" }
    /// Without a price the button asks Apple again.
    var buyIcon: String { product == nil ? "arrow.clockwise" : "arrow.forward" }

    /// Paid once, but Apple could not take the last payment.
    var closedByPayment: Bool { !paid && plan == .paymentProblem }
    /// Also after a plan ended or a payment failed, because Apple's own page is where to fix that.
    var canManage: Bool { paid || plan != .none }

    func planLine(_ day: (Date) -> String) -> String {
        switch plan {
        case .renews(let date): String(localized: "Renews \(day(date))")
        case .ends(let date): String(localized: "Cancelled. Open until \(day(date))")
        case .paymentProblem: "The last payment failed. Check it under Manage subscription."
        case .none, .ended: "Thank you"
        }
    }

    func note(after outcome: Outcome) -> String? {
        switch outcome {
        case .bought, .cancelled: nil
        case .waiting: "Waiting for approval. The poses open as soon as it is approved."
        case .failed:
            product == nil
                ? "The App Store could not be reached. Check your connection and try again."
                : "The purchase did not finish. If Apple shows a charge, tap Restore."
        }
    }
}

/// Apple's page for changing or cancelling the plan. Now and then it does not come, and Apple says nothing about it.
/// Whoever presses again then gets the same page in the browser, so cancelling always works.
struct PlanPage {
    var open = false
    private var asked = Date.distantPast

    /// True when the page has to open in the browser.
    mutating func press(at now: Date = .now) -> Bool {
        let again = open || now.timeIntervalSince(asked) < 15
        open = !again
        asked = again ? .distantPast : now
        return again
    }
}

/// One wide card, then two rows of two, over and over.
struct PoseCard: Equatable {
    let pose: Pose
    let index: Int

    static func rows(of poses: [Pose]) -> [[PoseCard]] {
        let cards = poses.enumerated().map { PoseCard(pose: $1, index: $0) }
        var out: [[PoseCard]] = [], i = 0
        while i < cards.count {
            let take = i % 5 == 0 ? 1 : 2
            out.append(Array(cards[i..<min(i + take, cards.count)]))
            i += take
        }
        return out
    }
}
