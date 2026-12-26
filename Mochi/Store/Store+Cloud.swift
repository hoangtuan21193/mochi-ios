import Foundation

extension Store {
    /// When the app comes to the front: take the iCloud copy if it is newer
    /// than this phone's last save (keeping this one as a timed backup
    /// first), then send this phone's book up. A no-op until sharing is on.
    @MainActor
    func syncWithCloud() async {
        // A book that could not be read is an empty one in memory: sending it
        // up would put the other phone's book over with nothing.
        guard CloudSync.isEnabled, !loadFailed else { return }
        let pushedKey = "cloudPushedAt"
        // Only a book that actually differs replaces this one.
        if let (remote, saved) = try? await CloudSync.pull(), saved > (lastLocalSave ?? .distantPast),
           (try? JSONEncoder().encode(remote)) != (try? JSONEncoder().encode(data)) {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-incoming.json")
            if (try? JSONEncoder().encode(remote).write(to: url, options: .atomic)) != nil, replaceBook(with: url) {
                // What came down is iCloud's copy already: not a change to send back.
                UserDefaults.standard.set(lastLocalSave, forKey: pushedKey)
            }
        }
        // Stamped with when the book was last written here, not when it was
        // sent: an unchanged book sent on every activation would otherwise
        // look newer than the other phone's later edit, not yet sent.
        guard let saved = lastLocalSave,
              saved > (UserDefaults.standard.object(forKey: pushedKey) as? Date ?? .distantPast) else { return }
        if (try? await CloudSync.push(data, savedAt: saved)) != nil {
            UserDefaults.standard.set(saved, forKey: pushedKey)
        }
    }

    /// When this phone last wrote the book, read off the file itself.
    var lastLocalSave: Date? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let attrs = try? FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent("mochi.json").path)
        return attrs?[.modificationDate] as? Date
    }
}
