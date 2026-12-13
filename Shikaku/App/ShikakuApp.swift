//
//  ShikakuApp.swift
//  Shikaku
//

import SwiftUI

@main
struct ShikakuApp: App {
    @State private var progress: ProgressStore
    @State private var entitlements: EntitlementStore
    @State private var paywall: PaywallPresenter
    @State private var cache: PuzzleCache
    @State private var mastery: MasteryTracker
    /// Today's day key for every screen, kept current across midnight.
    @State private var clock = TodayClock()
    /// iCloud progress sync, opt-in in Settings (1.4).
    @State private var sync: CloudSync
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        // UI tests launch with -uiTestResetState so audits never inherit a
        // previous test's board or alerts. The DEBUG guard is non-optional:
        // a release build must not carry a switch that wipes a player's data
        // on a spoofed launch argument.
        if ProcessInfo.processInfo.arguments.contains("-uiTestResetState") {
            UserDefaults.standard.removePersistentDomain(
                forName: Bundle.main.bundleIdentifier ?? "de.kaikunze.shikaku")
        }
        #endif
        let progress = ProgressStore()
        _progress = State(initialValue: progress)
        _entitlements = State(initialValue: Self.makeEntitlementStore())
        _paywall = State(initialValue: PaywallPresenter())
        _cache = State(initialValue: PuzzleCache())
        _mastery = State(initialValue: MasteryTracker(store: progress))
        _sync = State(initialValue: CloudSync(store: progress))
        Haptics.enabled = progress.settings.hapticsEnabled
        ReviewPrompt.registerLaunch()
    }

    /// The App Store screenshot run needs the paid screens.
    ///
    /// Wrapped in `#if DEBUG` deliberately: a launch argument that grants the
    /// unlock must not exist in the binary that ships. `ReleaseBuildTests`
    /// checks the flag is read from inside the guard.
    private static func makeEntitlementStore() -> EntitlementStore {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(Self.screenshotUnlockFlag) {
            return EntitlementStore(source: PreviewEntitlementSource(owned: true))
        }
        #endif
        return EntitlementStore()
    }

    /// Outside the `#if` on purpose — the test has to be able to name it.
    static let screenshotUnlockFlag = "-ShikakuScreenshotUnlock"

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Turning sync on merges this device with iCloud at once.
                .onChange(of: progress.settings.iCloudSync) { _, on in
                    if on == true { sync.pull() }
                }
                .environment(progress)
                .environment(entitlements)
                .environment(paywall)
                .environment(cache)
                .environment(mastery)
                .environment(clock)
                // Not on Vision Pro: there the tint fills the toolbar's glass
                // pills, and a bone pill under a bone glyph is blank. Not on
                // Apple TV: system dialogs draw the focused button on a white
                // plate, and bone text on it disappears.
                #if !os(visionOS) && !os(tvOS)
                .tint(Theme.ink)
                #endif
                // One committed world. The app is the lacquered room seen from
                // above, the same view as the icon; a light re-tint of it is a
                // different app. Theme still carries live light values so the
                // appearance can return without touching this file's
                // isolation-critical structure.
                .preferredColorScheme(.dark)
                #if os(macOS)
                .frame(minWidth: 760, minHeight: 600)
                #endif
        }
        #if os(macOS)
        // A window on a desk: the room beside its talk, and the menu bar
        // plays (Undo Mat, Game › Hint).
        .defaultSize(width: 1080, height: 800)
        .commands { GameCommands() }
        #elseif os(visionOS)
        .defaultSize(width: 1180, height: 860)
        #endif
        // No day-change notification reaches a suspended app, so a phone
        // unlocked the next morning would still be on yesterday.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                clock.refresh()
                sync.pull()
            } else if phase == .background {
                sync.push()
            }
        }
    }
}
