//
//  SettingsView.swift
//  Shikaku
//
//  Restore lives HERE, unconditionally — not only inside the paywall sheet,
//  which only opens when you hit a wall. Anyone who reinstalled needs a
//  place to restore from.
//

import SwiftUI

struct SettingsView: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(EntitlementStore.self) private var entitlements
    @Environment(PaywallPresenter.self) private var paywall

    var body: some View {
        List {
            Section("Play") {
                // Only a phone taps back; elsewhere the switch would do nothing.
                #if os(iOS)
                Toggle("Haptics", isOn: hapticsBinding)
                #endif
                Toggle("Show mistakes", isOn: errorFeedbackBinding)
            }
            Section {
                Toggle("Sync with iCloud", isOn: iCloudBinding)
            } footer: {
                Text("Daily times and streak, best times, the mastery path and seals, kept the same on every device signed in to your Apple Account. Apple carries them; nothing reaches the developer.")
            }
            Section {
                NavigationLink { ModeGuideList() } label: {
                    Text("Ways to play")
                }
            } footer: {
                Text("Every mode, and how each one ends.")
            }
            Section {
                if entitlements.isUnlocked {
                    Label("Full game unlocked", systemImage: "checkmark.seal")
                        .foregroundStyle(Theme.inkSoft)
                } else {
                    // A standing door to the purchase, so it is never only
                    // behind a locked feature (App Review 2.1(b), visionOS 1.2).
                    Button("Unlock the whole room") { paywall.present() }
                        .disabled(entitlements.purchaseState.isBusy)
                    Button {
                        Task { await entitlements.restore() }
                    } label: {
                        HStack(spacing: 6) {
                            if entitlements.purchaseState == .restoring {
                                ProgressView().controlSize(.small)
                            }
                            Text(entitlements.purchaseState == .restoring
                                 ? "Checking with the App Store…" : "Restore purchase")
                        }
                    }
                    .disabled(entitlements.purchaseState.isBusy)
                }
            } footer: {
                // The restore used to finish in silence: no spinner, no
                // "nothing to restore", no error. The store's own note goes here.
                switch entitlements.purchaseState {
                case .note(let text), .failed(let text):
                    Text(text)
                default:
                    Text("The Whole Room is a one-time purchase, shared with your family.")
                }
            }
            // A television has no browser to open an App Store link in.
            #if !os(tvOS)
            Section("More Just Puzzles") {
                ForEach(Self.siblings, id: \.appID) { app in
                    if let url = URL(string: "https://apps.apple.com/app/id\(app.appID)") {
                        Link(destination: url) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.name).foregroundStyle(Theme.ink)
                                Text(app.blurb).font(.footnote).foregroundStyle(Theme.inkSoft)
                            }
                        }
                        .accessibilityHint("Opens the App Store")
                    }
                }
            }
            #endif
            Section {
                // Guideline 5.1.1(i): the policy is reachable inside the app.
                // A television cannot open a page, so it shows the address.
                #if os(tvOS)
                LabeledContent("Privacy policy", value: Self.privacyAddress)
                    .readableRow()
                #else
                if let url = URL(string: "https://" + Self.privacyAddress) {
                    Link("Privacy policy", destination: url)
                }
                #endif
                LabeledContent("Version", value: Bundle.main.shortVersion)
                    .readableRow()
            }
        }
        .navigationTitle("Settings")
        .groundListBackground()
        .background(Theme.floor)
    }

    /// The other Just Puzzles games on sale. Plain App Store links: no
    /// tracking, no prompt, nothing that interrupts play.
    /// Off the phone, only the siblings already on sale for that platform.
    #if os(iOS)
    private static let siblings: [(name: String, blurb: String, appID: String)] = [
        ("Just Kakuro", "Sums in a crossword grid", "6796701026"),
        ("Just Hashi", "Bridges between numbered islands", "6799235188"),
        ("Just Nurikabe", "Shade the sea around numbered islands", "6816718565"),
        ("Numeriqo", "Calcudoku, taught step by step", "6749287069"),
    ]
    #elseif os(visionOS)
    private static let siblings: [(name: String, blurb: String, appID: String)] = [
        ("Just Kakuro", "Sums in a crossword grid", "6796701026"),
        ("Just Hashi", "Bridges between numbered islands", "6799235188"),
    ]
    #else
    // Mac: Hashi and Nurikabe are on sale there since 1.2 (Apple TV shows no list).
    private static let siblings: [(name: String, blurb: String, appID: String)] = [
        ("Just Kakuro", "Sums in a crossword grid", "6796701026"),
        ("Just Hashi", "Bridges between numbered islands", "6799235188"),
        ("Just Nurikabe", "Shade the sea around numbered islands", "6816718565"),
    ]
    #endif

    static let privacyAddress = "kaikunze.de/justshikaku/justshikaku-privacy.html"

    private var hapticsBinding: Binding<Bool> {
        Binding(
            get: { progress.settings.hapticsEnabled },
            set: { newValue in
                progress.settings.hapticsEnabled = newValue
                // Applied on change AND at launch — only-on-change is how a
                // setting ends up doing nothing.
                Haptics.enabled = newValue
            })
    }

    private var iCloudBinding: Binding<Bool> {
        Binding(
            get: { progress.settings.iCloudSync == true },
            set: { newValue in progress.settings.iCloudSync = newValue })
    }

    private var errorFeedbackBinding: Binding<Bool> {
        Binding(
            get: { progress.settings.errorFeedback },
            set: { newValue in progress.settings.errorFeedback = newValue })
    }
}

extension Bundle {
    var shortVersion: String {
        (infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
    }
}
