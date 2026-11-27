import Foundation
import Darwin

/// Outside the disposable Linux environment and credential directory. Restarting
/// a shell or resetting its packages must not forget an accepted server key.
enum TerminalSSHTrust {
    static func prepare(base: URL) throws -> URL {
        let directory = base.appendingPathComponent("TerminalSSHTrust", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                              attributes: [.posixPermissions: 0o700])
        let root = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard root >= 0 else { throw CocoaError(.fileReadNoPermission) }
        defer { close(root) }
        guard fchmod(root, 0o700) == 0 else { throw CocoaError(.fileWriteNoPermission) }
        let file = openat(root, "known_hosts", O_RDWR | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0o600)
        guard file >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { close(file) }
        var info = stat()
        guard fstat(file, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
              fchmod(file, 0o600) == 0 else { throw CocoaError(.fileWriteNoPermission) }
        return directory.resolvingSymlinksInPath()
    }
}

@_cdecl("gp_prepare_ssh_trust")
func gpPrepareSSHTrust(_ path: UnsafeMutablePointer<CChar>?, _ capacity: Int) -> Int32 {
    guard let path, capacity > 1,
          let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
          let directory = try? TerminalSSHTrust.prepare(base: base), directory.path.utf8.count < capacity else { return -1 }
    directory.path.withCString { _ = strncpy(path, $0, capacity) }
    path[capacity - 1] = 0
    return 0
}
