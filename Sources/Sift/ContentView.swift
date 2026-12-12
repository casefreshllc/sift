import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var index: FileIndex
    @State private var extText = ""
    @State private var applyTask: Task<Void, Never>?
    @StateObject private var results = ResultsController()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button("Choose Folder…", action: pickFolder)
                Text(index.folderPath.isEmpty ? "No folder selected" : index.folderPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.secondary)
                    .help(index.folderPath)
                Spacer(minLength: 12)
                Toggle("Only these file types:", isOn: Binding(
                    get: { index.filterEnabled },
                    set: { index.setFilterEnabled($0) }
                ))
                .toggleStyle(.checkbox)
                KeyTextField(
                    text: $extText,
                    placeholder: "e.g. stl, pdf",
                    isEnabled: index.filterEnabled,
                    onArrow: { delta in
                        // Apply what was typed right away instead of waiting for the pause.
                        applyTask?.cancel()
                        if index.setExtensions(extText) {
                            results.pendingMove = delta   // list is rebuilding; move once it's shown
                        } else {
                            results.moveSelection(by: delta)
                        }
                    },
                    onReturn: { results.openSelected() }
                )
                    .frame(width: 150)
                    .onChange(of: extText) { newValue in
                        // Apply as you type, after a short pause so each keystroke doesn't trigger a rescan.
                        applyTask?.cancel()
                        applyTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 300_000_000)
                            guard !Task.isCancelled else { return }
                            index.setExtensions(newValue)
                        }
                    }
            }
            .padding(10)

            KeyTextField(
                text: $index.query,
                placeholder: "Search",
                fontSize: 16,
                focusOnAppear: true,
                onArrow: { results.moveSelection(by: $0) },
                onReturn: { results.openSelected() }
            )
                .padding(.horizontal, 10)
                .padding(.bottom, 10)

            Divider()

            ResultsTable(entries: index.results, query: index.query,
                         listVersion: index.listVersion, controller: results)

            Divider()

            HStack {
                Text(status)
                Spacer()
                if index.isScanning { ProgressView().controlSize(.small) }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
        }
        .onAppear {
            extText = index.extensionsText
        }
    }

    private var status: String {
        if index.folderPath.isEmpty { return "Choose a folder to start." }
        if index.filterEnabled && index.extensions.isEmpty {
            return "No files shown · type a file type, or uncheck the box to see all files"
        }
        let active = index.activeExtensions
        let types = active.isEmpty ? "all file types" : active.map { "." + $0 }.joined(separator: " ")
        let count = index.query.isEmpty
            ? "\(index.all.count.formatted()) files"
            : "\(index.results.count.formatted()) of \(index.all.count.formatted()) files"
        return "\(count) · \(types)" + (index.isScanning ? " · Scanning…" : "")
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        if !index.folderPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: index.folderPath)
        }
        if panel.runModal() == .OK, let url = panel.url {
            index.setFolder(url.path)
        }
    }
}
