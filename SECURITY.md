# Security policy

RepoShell runs a bundled Linux userspace, a Git implementation and SSH tooling
inside an iOS app. Security reports about that boundary are welcome, as are
reports about credential handling and the file provider.

## Supported versions

| Version | Supported |
| --- | --- |
| 0.1.x | Yes |
| Older snapshots | No |

## Reporting a vulnerability

Open an issue on the repository's GitHub Issues tab (or use GitHub's
**Security → Report a vulnerability** flow if you prefer private reporting):

1. Include the app version and commit, iOS/iPadOS version, device or simulator,
   reproduction steps, and the impact you believe is possible. A proof of
   concept or a failing test is helpful.
2. We aim to acknowledge reports within seven days.

Please do not include live credentials, private repositories or personal data in
a report. Use disposable fixtures.

## In scope

- The embedded terminal runtime (`Vendor/IshRuntime/`, `Prototypes/`): memory
  safety, sandbox escape, host filesystem exposure.
- Credential storage and SSH host-key trust (`KeychainStore`, `TerminalSSHTrust`,
  GitHub/GitLab authentication).
- Git operations and path handling in local repositories, clones and imports.
- The File Provider extension and shared container boundaries.
- Bundled libraries: libgit2, libssh2, OpenSSL, iSH and the Alpine packages.

## Out of scope

- Issues that require a jailbroken device, a modified app binary, or an
  attacker who already controls the device.
- GPLv3 licensing questions (see the README).
- Denial of service through deliberately enormous repositories without a
  concrete memory-safety or data-loss angle.
- Third-party services (GitHub, GitLab) and their own security policies.

## Safe harbour

Good-faith research that follows this policy will not be pursued or reported as
abuse. We will credit reporters in the release notes unless you ask to stay
anonymous.
