import Foundation

/// Answers the terminal's Git credential helper. The guest only receives the
/// account that matches the requested URL. Tokens stay in the Keychain.
enum TerminalGitCredentials {
    private static let lock = NSLock()
    private static var repoName = ""

    static func activate(_ name: String) {
        lock.lock(); repoName = name; lock.unlock()
    }
    static func deactivate() {
        lock.lock(); repoName = ""; lock.unlock()
    }

    struct Answer: Equatable {
        var username: String
        var secret: String
    }

    static func answer(
        request: String,
        repoName: String,
        accounts: [RemoteAccount],
        links: [String: UUID],
        secret: (UUID) -> String?,
        legacy: (String) -> KeychainStore.Item?
    ) -> Answer? {
        let fields = attributes(request)
        let scheme = fields["protocol"]?.lowercased() ?? ""
        guard scheme == "https" || scheme == "http",
              let hostField = fields["host"], !hostField.isEmpty,
              let url = url(scheme: scheme, hostField: hostField, path: fields["path"] ?? "") else { return nil }
        let asked = fields["username"] ?? ""
        var matches = accounts.filter { $0.matches(url.absoluteString) }
        if !asked.isEmpty {
            matches = matches.filter { $0.username == asked || (asked == "oauth2" && $0.provider == .gitlab) }
        }
        let linked = links[repoName].flatMap { id in matches.first { $0.id == id } }
        if let account = linked ?? matches.first,
           let token = secret(account.id)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !token.isEmpty {
            let username = account.provider == .gitlab ? "oauth2" : account.username
            return sanitized(username: username, secret: token)
        }
        guard let host = url.host?.lowercased(), let saved = legacy(host), !saved.secret.isEmpty else { return nil }
        guard asked.isEmpty || saved.username == asked else { return nil }
        let username = saved.username.isEmpty ? asked : saved.username
        return sanitized(username: username, secret: saved.secret)
    }

    private static func sanitized(username: String, secret: String) -> Answer? {
        guard !username.isEmpty, !secret.isEmpty,
              !username.contains("\n"), !username.contains("\r"),
              !secret.contains("\n"), !secret.contains("\r"),
              !username.contains("\0"), !secret.contains("\0") else { return nil }
        return Answer(username: username, secret: secret)
    }

    private static func attributes(_ request: String) -> [String: String] {
        var fields: [String: String] = [:]
        for line in request.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.isEmpty { break }
            guard let eq = line.firstIndex(of: "=") else { continue }
            fields[String(line[..<eq])] = String(line[line.index(after: eq)...])
        }
        return fields
    }

    private static func url(scheme: String, hostField: String, path: String) -> URL? {
        var host = hostField
        var port: Int?
        if let colon = host.lastIndex(of: ":"), host.index(after: colon) < host.endIndex {
            let suffix = host[host.index(after: colon)...]
            if suffix.allSatisfy(\.isNumber), let value = Int(suffix) {
                port = value
                host = String(host[..<colon])
            }
        }
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.port = port
        if !path.isEmpty { components.path = path.hasPrefix("/") ? path : "/" + path }
        return components.url
    }
}

@_cdecl("gp_lookup_git_credential")
func gpLookupGitCredential(
    _ request: UnsafePointer<CChar>?,
    _ username: UnsafeMutablePointer<CChar>?,
    _ userCap: Int,
    _ secret: UnsafeMutablePointer<CChar>?,
    _ secretCap: Int
) -> Int32 {
    guard let request, let username, let secret, userCap > 1, secretCap > 1 else { return -1 }
    let repoName = TerminalGitCredentials.currentRepo
    let accounts = UserDefaults.standard.data(forKey: "reposhell.accounts.v1")
        .flatMap { try? JSONDecoder().decode([RemoteAccount].self, from: $0) } ?? []
    let links = (UserDefaults.standard.dictionary(forKey: "reposhell.repoAccounts.v1") as? [String: String] ?? [:])
        .compactMapValues(UUID.init(uuidString:))
    guard let answer = TerminalGitCredentials.answer(
        request: String(cString: request),
        repoName: repoName,
        accounts: accounts,
        links: links,
        secret: { KeychainStore.loadSecret(accountID: $0) },
        legacy: { KeychainStore.load(host: $0) }
    ) else { return -1 }
    guard answer.username.utf8.count < userCap, answer.secret.utf8.count < secretCap else { return -1 }
    copyCString(answer.username, to: username, capacity: userCap)
    copyCString(answer.secret, to: secret, capacity: secretCap)
    return 0
}

private func copyCString(_ value: String, to buffer: UnsafeMutablePointer<CChar>, capacity: Int) {
    value.withCString { source in
        strncpy(buffer, source, capacity)
        buffer[capacity - 1] = 0
    }
}

extension TerminalGitCredentials {
    static var currentRepo: String {
        lock.lock(); defer { lock.unlock() }
        return repoName
    }

    /// The repository's linked key, and no other. A missing link means the
    /// shell gets no identity.
    static func linkedIdentity(repoName: String, links: [String: UUID], material: (UUID) -> SSHKeyMaterial?) -> SSHKeyMaterial? {
        guard let id = links[repoName] else { return nil }
        guard let key = material(id), !key.privateKey.isEmpty, !key.privateKey.contains("\0") else { return nil }
        if let passphrase = key.passphrase, passphrase.contains("\0") { return nil }
        return key
    }
}

@_cdecl("gp_prepare_ssh_identity")
func gpPrepareSSHIdentity(_ directory: UnsafePointer<CChar>?) -> Int32 {
    guard let directory else { return -1 }
    let links = (UserDefaults.standard.dictionary(forKey: "reposhell.repoSSHKeys.v1") as? [String: String] ?? [:])
        .compactMapValues(UUID.init(uuidString:))
    guard let key = TerminalGitCredentials.linkedIdentity(
        repoName: TerminalGitCredentials.currentRepo,
        links: links,
        material: { id in
            guard let privateKey = KeychainStore.loadSSHKey(id: id), !privateKey.isEmpty else { return nil }
            return SSHKeyMaterial(privateKey: privateKey, passphrase: KeychainStore.loadSSHPassphrase(id: id))
        }
    ) else { return -1 }
    let root = URL(fileURLWithPath: String(cString: directory), isDirectory: true)
    let identity = root.appendingPathComponent("id")
    let pass = root.appendingPathComponent("pass")
    do {
        try Data(key.privateKey.utf8).write(to: identity, options: .noFileProtection)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: identity.path)
        if let passphrase = key.passphrase, !passphrase.isEmpty {
            try Data(passphrase.utf8).write(to: pass, options: .noFileProtection)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: pass.path)
        }
        return 0
    } catch {
        try? FileManager.default.removeItem(at: identity)
        try? FileManager.default.removeItem(at: pass)
        return -1
    }
}
