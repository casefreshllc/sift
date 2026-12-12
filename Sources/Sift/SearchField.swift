import SwiftUI
import AppKit

/// Lets the search box drive the results list: ↓/↑ move the highlight, Return opens it.
final class ResultsController: ObservableObject {
    weak var table: NSTableView?
    var openSelected: () -> Void = {}

    func moveSelection(by delta: Int) {
        guard let table, table.numberOfRows > 0 else { return }
        let current = table.selectedRow
        let next: Int
        if current < 0 {
            next = delta > 0 ? 0 : table.numberOfRows - 1
        } else {
            next = max(0, min(table.numberOfRows - 1, current + delta))
        }
        table.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
        table.scrollRowToVisible(next)
    }
}

/// A plain AppKit text field, so it can catch the arrow and Return keys while you type.
struct SearchField: NSViewRepresentable {
    @Binding var text: String
    let controller: ResultsController

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.placeholderString = "Search"
        field.font = .systemFont(ofSize: 16)
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.delegate = context.coordinator
        field.stringValue = text
        DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SearchField
        init(_ parent: SearchField) { self.parent = parent }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)):
                parent.controller.moveSelection(by: 1)
                return true
            case #selector(NSResponder.moveUp(_:)):
                parent.controller.moveSelection(by: -1)
                return true
            case #selector(NSResponder.insertNewline(_:)):
                parent.controller.openSelected()
                return true
            default:
                return false
            }
        }
    }
}
