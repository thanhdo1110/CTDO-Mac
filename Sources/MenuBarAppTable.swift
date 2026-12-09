import Cocoa
import SwiftUI

struct MenuBarAppTable: NSViewRepresentable {
    @ObservedObject var manager: MenuBarHiderManager
    let items: [MenuBarDrawerItem]

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let table = NSTableView()
        let app = NSTableColumn(identifier: .init("app"))
        app.resizingMask = .autoresizingMask
        app.minWidth = 100
        table.addTableColumn(app)
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.headerView = nil
        table.rowHeight = 40
        table.intercellSpacing = NSSize(width: 0, height: 2)
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .regular
        table.allowsMultipleSelection = false
        table.allowsColumnReordering = false
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.target = context.coordinator
        table.action = #selector(Coordinator.clicked(_:))
        table.doubleAction = #selector(Coordinator.clicked(_:))
        table.setAccessibilityLabel(tr("Ứng dụng Menu Bar", "Menu bar apps"))
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.documentView = table
        table.frame = scroll.bounds
        table.autoresizingMask = [.width]
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let oldIDs = context.coordinator.parent.items.map(\.id)
        let newIDs = items.map(\.id)
        context.coordinator.parent = self
        if oldIDs != newIDs {
            (scroll.documentView as? NSTableView)?.reloadData()
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        private static let cellID = NSUserInterfaceItemIdentifier("MenuBarAppCell")
        var parent: MenuBarAppTable
        init(_ parent: MenuBarAppTable) { self.parent = parent }
        func numberOfRows(in tableView: NSTableView) -> Int { parent.items.count }
        func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
            guard parent.items.indices.contains(row) else { return nil }
            let item = parent.items[row]
            let cell: NSTableCellView
            if let reused = tableView.makeView(withIdentifier: Self.cellID, owner: self) as? NSTableCellView {
                cell = reused
            } else {
                let fresh = NSTableCellView()
                fresh.identifier = Self.cellID
                let icon = NSImageView()
                icon.imageScaling = .scaleProportionallyUpOrDown
                let text = NSTextField(labelWithString: "")
                text.font = .systemFont(ofSize: FS.body, weight: .medium)
                text.lineBreakMode = .byTruncatingTail
                text.maximumNumberOfLines = 1
                for view in [icon, text] { view.translatesAutoresizingMaskIntoConstraints = false; fresh.addSubview(view) }
                NSLayoutConstraint.activate([
                    icon.leadingAnchor.constraint(equalTo: fresh.leadingAnchor, constant: 8),
                    icon.centerYAnchor.constraint(equalTo: fresh.centerYAnchor),
                    icon.widthAnchor.constraint(equalToConstant: 24), icon.heightAnchor.constraint(equalToConstant: 24),
                    text.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
                    text.trailingAnchor.constraint(equalTo: fresh.trailingAnchor, constant: -8),
                    text.centerYAnchor.constraint(equalTo: fresh.centerYAnchor)
                ])
                fresh.imageView = icon
                fresh.textField = text
                cell = fresh
            }
            cell.imageView?.image = item.icon
            cell.textField?.stringValue = item.name
            return cell
        }
        @objc func clicked(_ table: NSTableView) {
            let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
            guard parent.items.indices.contains(row) else { return }
            parent.manager.open(parent.items[row])
        }
    }
}

