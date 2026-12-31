import SwiftUI

struct OpenSourceLicenseItem: Identifiable, Hashable {
    let id: String
    let name: String
    let licenseSummary: String
    let resourceFiles: [String]
    let note: String?

    init(
        name: String,
        licenseSummary: String,
        resourceFiles: [String] = [],
        note: String? = nil
    ) {
        self.id = name
        self.name = name
        self.licenseSummary = licenseSummary
        self.resourceFiles = resourceFiles
        self.note = note
    }

    static let allItems: [OpenSourceLicenseItem] = [
        OpenSourceLicenseItem(
            name: "RepoShell",
            licenseSummary: "GPL-3.0-only with Apple App Store Section 7 Additional Permission",
            resourceFiles: ["RepoShell-LICENSE"],
            note: "Copyright (C) 2026 kozakemi."
        ),
        OpenSourceLicenseItem(
            name: "iSH kernel",
            licenseSummary: "GPLv3 with upstream iOS / App Store terms",
            resourceFiles: ["iSH-GPL-3.0", "iSH-LICENSE.IOS"],
            note: "Pinned revision: 2f075626049d989dc9ac350a35c09f0b18930ffc (Lolendor/ish-arm64)."
        ),
        OpenSourceLicenseItem(
            name: "libgit2",
            licenseSummary: "GPL-2.0 with Linking Exception",
            resourceFiles: ["libgit2-COPYING"]
        ),
        OpenSourceLicenseItem(
            name: "libssh2",
            licenseSummary: "BSD-3-Clause",
            resourceFiles: ["libssh2-LICENSE"]
        ),
        OpenSourceLicenseItem(
            name: "OpenSSL",
            licenseSummary: "Apache-2.0",
            resourceFiles: ["OpenSSL-LICENSE"]
        ),
        OpenSourceLicenseItem(
            name: "SwiftTerm",
            licenseSummary: "MIT",
            resourceFiles: ["SwiftTerm-LICENSE"],
            note: "Vendored v1.12.0."
        ),
        OpenSourceLicenseItem(
            name: "Marked",
            licenseSummary: "MIT",
            resourceFiles: ["MARKED-LICENSE", "MARKED-NOTICE"],
            note: "Version 18.2.0."
        ),
        OpenSourceLicenseItem(
            name: "marked-footnote",
            licenseSummary: "MIT",
            resourceFiles: ["MARKED-FOOTNOTE-LICENSE", "MARKED-NOTICE"],
            note: "Version 1.4.0."
        ),
    ]
}

struct OpenSourceLicensesView: View {
    var body: some View {
        List {
            SourceLinks()
            ForEach(OpenSourceLicenseItem.allItems) { item in
                NavigationLink {
                    OpenSourceLicenseDetailView(item: item)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name)
                            .font(.body)
                        Text(item.licenseSummary)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle("Open Source Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct OpenSourceLicenseDetailView: View {
    let item: OpenSourceLicenseItem

    private var combinedText: String {
        var sections: [String] = []
        if let note = item.note {
            sections.append(note)
        }
        for fileName in item.resourceFiles {
            if let text = loadLicenseText(named: fileName) {
                sections.append(text)
            } else {
                sections.append("[\(fileName).txt not found in app bundle]")
            }
        }
        return sections.joined(separator: "\n\n" + String(repeating: "-", count: 40) + "\n\n")
    }

    var body: some View {
        ScrollView {
            Text(combinedText)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func loadLicenseText(named name: String) -> String? {
        if let url = Bundle.main.url(forResource: name, withExtension: "txt", subdirectory: "ThirdPartyLicenses"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        if let url = Bundle.main.url(forResource: name, withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        return nil
    }
}

private struct SourceLinks: View {
    private let repository = URL(string: "https://github.com/kozakemi/RepoShell")!
    private var release: URL {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        else { return repository.appendingPathComponent("releases") }
        return repository.appendingPathComponent("releases/tag/v" + version)
    }

    var body: some View {
        Section("Source Code") {
            Link("RepoShell release and source archives", destination: release)
            Link("iSH kernel source", destination: URL(string: "https://github.com/Lolendor/ish-arm64/tree/2f075626049d989dc9ac350a35c09f0b18930ffc")!)
        }
        Section {
            NavigationLink("Alpine licenses and copyrights") { AlpinePackageList() }
                .accessibilityIdentifier("licenses.alpine")
        }
    }
}

private struct AlpineNotices: Decodable {
    struct Package: Decodable, Identifiable {
        let name, version, origin, license, commit, scope: String
        let documents: [String]
        var id: String { "\(scope).\(name).\(version)" }
        var recipe: URL? {
            URL(string: "https://github.com/alpinelinux/aports/tree/\(commit)/main/\(origin)")
        }
    }

    struct Document: Decodable {
        let source, text: String
    }

    let packages: [Package]
    let documents: [String: Document]

    static let bundled: Self? = {
        guard let url = Bundle.main.url(forResource: "Alpine-Notices", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Self.self, from: data),
              !catalog.packages.isEmpty,
              catalog.packages.allSatisfy({ package in
                  !package.documents.isEmpty && package.documents.allSatisfy { catalog.documents[$0] != nil }
              }) else { return nil }
        return catalog
    }()
}

private struct AlpinePackageList: View {
    @State private var query = ""

    var body: some View {
        Group {
            if let catalog = AlpineNotices.bundled {
                List(catalog.packages.filter { package in
                    query.isEmpty || [package.name, package.origin, package.version, package.scope, package.license]
                        .contains { $0.localizedCaseInsensitiveContains(query) }
                }) { package in
                    NavigationLink {
                        AlpinePackageDetail(package: package, catalog: catalog)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: package.name).font(.headline)
                            Text(verbatim: "\(package.version) · \(package.scope)")
                            Text(verbatim: package.license).foregroundStyle(.secondary)
                        }
                        .font(.footnote)
                    }
                    .accessibilityIdentifier("alpine.\(package.id)")
                }
                .searchable(text: $query, prompt: "Package or license")
            } else {
                ContentUnavailableView("License data unavailable", systemImage: "exclamationmark.triangle")
            }
        }
        .navigationTitle("Alpine Linux")
    }
}

private struct AlpinePackageDetail: View {
    let package: AlpineNotices.Package
    let catalog: AlpineNotices

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Text(verbatim: "\(package.version) · \(package.scope)").foregroundStyle(.secondary)
                Text(verbatim: package.license).font(.headline)
                if let url = package.recipe {
                    Link("Alpine source recipes", destination: url)
                }
                ForEach(package.documents, id: \.self) { ref in
                    if let document = catalog.documents[ref] {
                        Divider()
                        Text(verbatim: document.source).font(.subheadline.bold())
                        Text(verbatim: document.text)
                            .font(.system(.caption, design: .monospaced))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("alpine.text.\(document.source)")
                    }
                }
            }
            .textSelection(.enabled)
            .padding()
        }
        .navigationTitle(package.name)
    }
}

struct TerminalSetupView: View {
    let confirm: () -> Void
    let cancel: () -> Void
    @State private var showLicenses = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "terminal")
                    .font(.largeTitle)
                    .foregroundStyle(.tint)
                Text("Initialize Linux Terminal").font(.title2.bold())
                Text("RepoShell uses iSH to set up Alpine Linux, Git, Vim, nano and OpenSSH on this device. All installation files are included. No download is required.")
                Text("Repositories share one Linux environment. You can keep using Git without setting it up.")
                    .foregroundStyle(.secondary)
                Button("Licenses and Source Code") { showLicenses = true }
                    .accessibilityIdentifier("terminal.licenses")
                Button("Initialize Terminal", action: confirm)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier("terminal.initialize")
                Button("Not Now", action: cancel)
                    .accessibilityIdentifier("terminal.defer")
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 480)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showLicenses) {
            NavigationStack {
                OpenSourceLicensesView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showLicenses = false }
                        }
                    }
            }
        }
    }
}
