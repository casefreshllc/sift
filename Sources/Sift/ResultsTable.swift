import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Table that opens the highlighted file(s) when Return is pressed.
final class KeyTableView: NSTableView {
    var onReturn: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        // 36 = Return, 76 = Enter on the number pad
        if event.keyCode == 36 || event.keyCode == 76 {
            onReturn?()
        } else {
            super.keyDown(with: event)
        }
    }
}

/// A plain NSTableView: it only draws the rows on screen, so even 100k+ results stay instant.
struct ResultsTable: NSViewRepresentable {
    let entries: [FileEntry]
    let query: String
    let listVersion: Int
    let controller: ResultsController

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let table = KeyTableView()
        table.style = .fullWidth
        table.rowHeight = 20
        table.usesAlternatingRowBackgroundColors = true
        table.allowsMultipleSelection = true
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle

        let columns: [(String, String, CGFloat)] = [
            ("name", "Name", 300),
            ("folder", "Folder", 260),
            ("size", "Size", 80),
            ("modified", "Date Modified", 150),
        ]
        for (id, title, width) in columns {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            col.title = title
            col.width = width
            col.minWidth = 50
            table.addTableColumn(col)
        }

        let c = context.coordinator
        c.table = table
        table.dataSource = c
        table.delegate = c
        table.target = c
        table.doubleAction = #selector(Coordinator.openFiles(_:))
        table.menu = c.makeMenu()
        table.setDraggingSourceOperationMask(.copy, forLocal: false)
        table.onReturn = { [weak c] in c?.openSelectedFiles() }
        controller.table = table
        controller.openSelected = { [weak c] in c?.openSelectedFiles() }

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        return scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        let c = context.coordinator
        let queryChanged = c.lastQuery != query
        let listRebuilt = c.lastListVersion != listVersion
        c.entries = entries
        c.lastQuery = query
        c.lastListVersion = listVersion
        guard let table = c.table else { return }
        table.reloadData()
        if queryChanged || listRebuilt {
            table.deselectAll(nil)
            if !entries.isEmpty { table.scrollRowToVisible(0) }
        }
        // An arrow key pressed in the file types box while the list was rebuilding.
        if listRebuilt, let move = controller.pendingMove {
            controller.pendingMove = nil
            controller.moveSelection(by: move)
        }
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var entries: [FileEntry] = []
        var lastQuery = ""
        var lastListVersion = -1
        weak var table: NSTableView?

        private var iconCache: [String: NSImage] = [:]
        private static let dateFormatter: DateFormatter = {
            let f = DateFormatter()
            f.dateStyle = .short
            f.timeStyle = .short
            return f
        }()

        func numberOfRows(in tableView: NSTableView) -> Int { entries.count }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let tableColumn, row < entries.count else { return nil }
            let id = tableColumn.identifier
            let cell = (tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView) ?? makeCell(id)
            let e = entries[row]
            switch id.rawValue {
            case "name":
                cell.textField?.stringValue = e.name
                cell.imageView?.image = icon(for: e.ext)
            case "folder":
                cell.textField?.stringValue = e.folder
            case "size":
                cell.textField?.stringValue = ByteCountFormatter.string(fromByteCount: e.size, countStyle: .file)
            default:
                cell.textField?.stringValue = Self.dateFormatter.string(from: e.modified)
            }
            cell.toolTip = id.rawValue == "name" || id.rawValue == "folder" ? e.path : nil
            return cell
        }

        private func makeCell(_ id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
            let cell = NSTableCellView()
            cell.identifier = id
            let tf = NSTextField(labelWithString: "")
            tf.lineBreakMode = .byTruncatingMiddle
            tf.translatesAutoresizingMaskIntoConstraints = false
            if id.rawValue == "size" { tf.alignment = .right }
            cell.addSubview(tf)
            cell.textField = tf

            var cons = [
                tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            ]
            if id.rawValue == "name" {
                let iv = NSImageView()
                iv.translatesAutoresizingMaskIntoConstraints = false
                cell.addSubview(iv)
                cell.imageView = iv
                cons += [
                    iv.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                    iv.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                    iv.widthAnchor.constraint(equalToConstant: 16),
                    iv.heightAnchor.constraint(equalToConstant: 16),
                    tf.leadingAnchor.constraint(equalTo: iv.trailingAnchor, constant: 5),
                ]
            } else {
                cons.append(tf.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4))
            }
            NSLayoutConstraint.activate(cons)
            return cell
        }

        private func icon(for ext: String) -> NSImage {
            if let cached = iconCache[ext] { return cached }
            let type = UTType(filenameExtension: ext) ?? .data
            let img = NSWorkspace.shared.icon(for: type)
            iconCache[ext] = img
            return img
        }

        // Drag files out of the list (into Finder, a browser upload box, etc.)
        func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
            guard row < entries.count else { return nil }
            return URL(fileURLWithPath: entries[row].path) as NSURL
        }

        // MARK: Actions

        func makeMenu() -> NSMenu {
            let menu = NSMenu()
            for (title, action) in [
                ("Open", #selector(openFiles(_:))),
                ("Show in Finder", #selector(revealFiles(_:))),
                ("Copy Path", #selector(copyPaths(_:))),
            ] {
                let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
                item.target = self
                menu.addItem(item)
            }
            return menu
        }

        private func targets() -> [FileEntry] {
            guard let table else { return [] }
            var rows = table.selectedRowIndexes
            let clicked = table.clickedRow
            if clicked >= 0 && !rows.contains(clicked) { rows = IndexSet(integer: clicked) }
            return rows.compactMap { $0 < entries.count ? entries[$0] : nil }
        }

        @objc func openFiles(_ sender: Any?) {
            for e in targets() { NSWorkspace.shared.open(URL(fileURLWithPath: e.path)) }
        }

        /// Return key: opens exactly the highlighted rows (never a stale clicked row). Does nothing if none.
        func openSelectedFiles() {
            guard let table else { return }
            for row in table.selectedRowIndexes where row < entries.count {
                NSWorkspace.shared.open(URL(fileURLWithPath: entries[row].path))
            }
        }

        @objc func revealFiles(_ sender: Any?) {
            let urls = targets().map { URL(fileURLWithPath: $0.path) }
            if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
        }

        @objc func copyPaths(_ sender: Any?) {
            let paths = targets().map(\.path)
            guard !paths.isEmpty else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(paths.joined(separator: "\n"), forType: .string)
        }
    }
}
