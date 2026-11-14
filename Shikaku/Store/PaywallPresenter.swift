import Foundation
import Observation

/// Owns paywall presentation for the whole app. One sheet at the root beats
/// five copies scattered through the view tree, and gives one place to hang a
/// purchase celebration later. A service, like `PuzzleCache` — not a ViewModel.
///
/// A request names the gate the player hit, or none: Settings' standing
/// "Unlock the whole room" leads with the whole game rather than one feature.
@Observable @MainActor
final class PaywallPresenter {
    private(set) var presented: PaywallRequest?

    func present(_ feature: PaidFeature? = nil) {
        presented = PaywallRequest(feature: feature)
    }

    func dismiss() {
        presented = nil
    }
}

/// What the root sheet shows. `feature == nil` is the door from Settings.
struct PaywallRequest: Identifiable, Equatable {
    let feature: PaidFeature?
    var id: String { feature?.rawValue ?? "wholeRoom" }
}
