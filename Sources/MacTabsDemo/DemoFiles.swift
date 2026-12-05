import AppKit

final class DemoFiles: NSScrollView, NSTableViewDataSource, NSTableViewDelegate {
  var onOpen: (String, Bool) -> Void = { _, _ in }

  private let names = ["Package.swift", "TabRowLayout.swift", "README.md"]
  private let table = NSTableView()

  init() {
    super.init(frame: .zero)
    drawsBackground = false
    table.autoresizingMask = [.width]
    documentView = table

    let column = NSTableColumn(identifier: .init("file"))
    table.addTableColumn(column)
    table.headerView = nil
    table.style = .sourceList
    table.rowHeight = 26
    table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    table.dataSource = self
    table.delegate = self
    table.target = self
    table.action = #selector(previewFile)
    table.doubleAction = #selector(openFile)
    table.setAccessibilityLabel(String(localized: .filesLabel))
    table.reloadData()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  func numberOfRows(in tableView: NSTableView) -> Int { names.count }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    NSTextField(labelWithString: names[row])
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    guard NSApp.currentEvent?.type == .keyDown, names.indices.contains(table.selectedRow) else { return }

    onOpen(names[table.selectedRow], true)
  }

  @objc private func previewFile() {
    if names.indices.contains(table.clickedRow) { onOpen(names[table.clickedRow], true) }
  }

  @objc private func openFile() {
    if names.indices.contains(table.clickedRow) { onOpen(names[table.clickedRow], false) }
  }
}
