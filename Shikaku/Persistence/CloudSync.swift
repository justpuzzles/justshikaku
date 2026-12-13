//
//  CloudSync.swift
//  Shikaku
//
//  iCloud key-value sync of progress (1.4), when the player turns it on in
//  Settings. One JSON value under one key; Apple's key-value store carries
//  it between the player's own devices under their Apple Account. Nothing
//  reaches the developer. Pulls when the app comes forward and when another
//  device writes; pushes when the app goes to the background and after every
//  pull that changed something.
//

import Foundation

@MainActor
final class CloudSync {
    static let key = "shikaku.progress.v1"

    private let store: ProgressStore
    private let kvs: NSUbiquitousKeyValueStore
    private var observer: NSObjectProtocol?

    init(store: ProgressStore, kvs: NSUbiquitousKeyValueStore = .default) {
        self.store = store
        self.kvs = kvs
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: kvs, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.pull() }
            }
    }

    var isEnabled: Bool { store.settings.iCloudSync == true }

    /// Takes in what another device wrote, then sends the merged result back
    /// if this device had something the other did not.
    func pull() {
        guard isEnabled else { return }
        kvs.synchronize()
        if let data = kvs.data(forKey: Self.key),
           let remote = try? JSONDecoder().decode(SyncPayload.self, from: data) {
            store.absorb(remote)
            if remote != store.syncPayload { push() }
        } else {
            push()
        }
    }

    func push() {
        guard isEnabled, let data = try? JSONEncoder().encode(store.syncPayload) else { return }
        guard kvs.data(forKey: Self.key) != data else { return }
        kvs.set(data, forKey: Self.key)
        kvs.synchronize()
    }
}
