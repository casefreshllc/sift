import SwiftUI
import AppKit

/// Lets the text boxes drive the results list: ↓/↑ move the highlight, Return opens it.
final class ResultsController: ObservableObject {
    weak var table: NSTableView?
    var openSelected: () -> Void = {}
    /// A ↓/↑ pressed while the list was being rebuilt; applied once the new list is shown.
    var pendingMove: Int?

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

/// A plain AppKit text field that catches ↓/↑ and Return while you type.
struct KeyTextField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var fontSize: CGFloat = NSFont.systemFontSize
    var isEnabled = true
    var focusOnAppear = false
    var onArrow: (Int) -> Void
    var onReturn: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.placeholderString = placeholder
        field.font = .systemFont(ofSize: fontSize)
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.delegate = context.coordinator
        field.stringValue = text
        field.isEnabled = isEnabled
        if focusOnAppear {
            DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        }
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        if field.isEnabled != isEnabled { field.isEnabled = isEnabled }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: KeyTextField
        init(_ parent: KeyTextField) { self.parent = parent }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)):
                parent.onArrow(1)
                return true
            case #selector(NSResponder.moveUp(_:)):
                parent.onArrow(-1)
                return true
            case #selector(NSResponder.insertNewline(_:)):
                parent.onReturn()
                return true
            default:
                return false
            }
        }
    }
}
