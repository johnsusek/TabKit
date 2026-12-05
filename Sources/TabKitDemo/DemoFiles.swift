import AppKit
import TabKit

/// The sidebar's file list. A click previews a file and a double-click keeps it open.
final class DemoFiles: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
  var onOpen: (TabItem, Bool) -> Void = { _, _ in }

  private let files = [("Package.swift", "swift"), ("TabRowLayout.swift", "swift"), ("README.md", "doc.text")]
  private let table = NSTableView()

  override func loadView() {
    let scroll = NSScrollView()
    scroll.drawsBackground = false
    scroll.documentView = table
    view = scroll

    table.addTableColumn(NSTableColumn(identifier: .init("file")))
    table.headerView = nil
    table.style = .sourceList
    table.dataSource = self
    table.delegate = self
    table.target = self
    table.action = #selector(previewFile)
    table.doubleAction = #selector(openFile)
    table.setAccessibilityLabel(String(localized: .filesLabel))
  }

  func numberOfRows(in tableView: NSTableView) -> Int { files.count }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    let (name, symbol) = files[row]
    let cell = NSTableCellView()
    let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
    let label = NSTextField(labelWithString: name)
    label.lineBreakMode = .byTruncatingMiddle
    cell.imageView = icon
    cell.textField = label

    for child in [icon, label] {
      child.translatesAutoresizingMaskIntoConstraints = false
      cell.addSubview(child)
    }

    NSLayoutConstraint.activate([
      icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
      icon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
      icon.widthAnchor.constraint(equalToConstant: 16),
      label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
      label.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -2),
      label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
    ])

    return cell
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    guard NSApp.currentEvent?.type == .keyDown, files.indices.contains(table.selectedRow) else { return }

    open(table.selectedRow, preview: true)
  }

  @objc private func previewFile() {
    if files.indices.contains(table.clickedRow) { open(table.clickedRow, preview: true) }
  }

  @objc private func openFile() {
    if files.indices.contains(table.clickedRow) { open(table.clickedRow, preview: false) }
  }

  private func open(_ row: Int, preview: Bool) {
    let (name, symbol) = files[row]
    onOpen(TabItem(id: name, title: name, icon: .symbol(symbol), fieldText: "~/Demo/\(name)"), preview)
  }
}
