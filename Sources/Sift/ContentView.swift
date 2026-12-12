import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var index: FileIndex
    @State private var extText = ""
    @State private var applyTask: Task<Void, Never>?
    @FocusState private var searchFocused: Bool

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
                TextField("e.g. stl, pdf", text: $extText)
                    .frame(width: 150)
                    .disabled(!index.filterEnabled)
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

            TextField("Search", text: $index.query)
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .focused($searchFocused)
                .padding(.horizontal, 10)
                .padding(.bottom, 10)

            Divider()

            ResultsTable(entries: index.results, query: index.query)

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
            searchFocused = true
        }
    }

    private var status: String {
        if index.folderPath.isEmpty { return "Choose a folder to start." }
        let active = index.activeExtensions
        var types = active.isEmpty ? "all file types" : active.map { "." + $0 }.joined(separator: " ")
        if index.filterEnabled && active.isEmpty { types += " (no types entered yet)" }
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
