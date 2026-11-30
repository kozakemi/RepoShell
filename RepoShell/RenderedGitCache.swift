import Foundation

/// A byte and entry bounded LRU. Stored text is evicted even if an old preview
/// has left navigation; live views keep their own independent state.
struct BoundedTextCache<Key: Hashable> {
    private struct Entry { var text: String; var cost: Int; var access: UInt64 }
    private var entries: [Key: Entry] = [:]
    private var clock: UInt64 = 0
    private(set) var cost = 0
    var count: Int { entries.count }
    let maximumCost: Int
    let maximumCount: Int

    init(maximumCost: Int, maximumCount: Int) {
        self.maximumCost = maximumCost
        self.maximumCount = maximumCount
    }

    mutating func value(for key: Key) -> String? {
        guard var entry = entries[key] else { return nil }
        clock &+= 1; entry.access = clock; entries[key] = entry
        return entry.text
    }
    mutating func insert(_ text: String, for key: Key) {
        remove(key)
        let bytes = text.utf8.count
        guard bytes <= maximumCost, maximumCount > 0 else { return }
        while !entries.isEmpty && (cost > maximumCost - bytes || count >= maximumCount) {
            guard let oldest = entries.min(by: { $0.value.access < $1.value.access })?.key else { break }
            remove(oldest)
        }
        clock &+= 1
        entries[key] = Entry(text: text, cost: bytes, access: clock)
        cost += bytes
    }
    private mutating func remove(_ key: Key) {
        if let old = entries.removeValue(forKey: key) { cost -= old.cost }
    }
    mutating func remove(where matches: (Key) -> Bool) {
        for key in Array(entries.keys) where matches(key) { remove(key) }
    }
    mutating func removeAll() { entries.removeAll(); cost = 0 }
}

enum RenderedGitCache {
    private enum Key: Hashable {
        case commit(String, String)
        case diff(String, String?, String, Int)
        var repo: String {
            switch self { case .commit(let repo, _), .diff(let repo, _, _, _): return repo }
        }
    }
    private static let lock = NSLock()
    private static var cache = BoundedTextCache<Key>(maximumCost: 8 * 1024 * 1024, maximumCount: 64)
    static func commit(repo: URL, oid: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return cache.value(for: .commit(repo.standardizedFileURL.path, oid))
    }
    static func storeCommit(_ text: String, repo: URL, oid: String) {
        lock.lock(); defer { lock.unlock() }
        cache.insert(text, for: .commit(repo.standardizedFileURL.path, oid))
    }
    static func diff(repo: URL, path: String?, scope: String, revision: Int) -> String? {
        lock.lock(); defer { lock.unlock() }
        return cache.value(for: .diff(repo.standardizedFileURL.path, path, scope, revision))
    }
    static func storeDiff(_ text: String, repo: URL, path: String?, scope: String, revision: Int) {
        lock.lock(); defer { lock.unlock() }
        cache.insert(text, for: .diff(repo.standardizedFileURL.path, path, scope, revision))
    }
    static func invalidateDiffs(repo: URL) {
        lock.lock(); defer { lock.unlock() }
        cache.remove { key in
            if case .diff = key { return key.repo == repo.standardizedFileURL.path }
            return false
        }
    }
    static func remove(repo: URL) {
        lock.lock(); defer { lock.unlock() }
        cache.remove { $0.repo == repo.standardizedFileURL.path }
    }
    static func removeAll() {
        lock.lock(); defer { lock.unlock() }
        cache.removeAll()
    }
}
