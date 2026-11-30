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

Do **not** open a public issue, discussion or pull request for a vulnerability.

1. Use the repository host's private security advisory flow (on GitHub:
   **Security → Report a vulnerability**).
2. If private reporting is not enabled on the host, contact the maintainer
   privately using the address in the latest commit and include `RepoShell
   security` in the subject.
3. Include the app version and commit, iOS/iPadOS version, device or simulator,
   reproduction steps, and the impact you believe is possible. A proof of
   concept or a failing test is helpful.
4. Give us a reasonable window to investigate before public disclosure; we aim
   to acknowledge a report within seven days and to agree on a disclosure date
   with you.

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
