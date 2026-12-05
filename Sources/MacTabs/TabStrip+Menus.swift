import AppKit

extension TabStrip {
  func contextMenu(for id: String) -> NSMenu? {
    guard let index = group.items.firstIndex(where: { $0.id == id }) else { return nil }

    let menu = NSMenu()

    if group.previewID == id { menu.addItem(actionItem(String(localized: .tabKeepOpen), .promote(id))) }

    menu.addItem(actionItem(String(localized: group.items[index].isPinned ? .tabUnpin : .tabPin), .togglePin(id)))

    if index > 0 { menu.addItem(actionItem(String(localized: .tabMoveLeft), .move(id, to: index - 1))) }
    if index + 1 < group.items.count { menu.addItem(actionItem(String(localized: .tabMoveRight), .move(id, to: index + 1))) }

    menu.addItem(.separator())
    menu.addItem(actionItem(String(localized: .tabClose), .close(id)))

    if group.items.count > 1 { menu.addItem(actionItem(String(localized: .tabCloseOthers), .closeOthers(id))) }

    return menu
  }

  func handleKey(_ event: NSEvent, for id: String) -> Bool {
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    guard flags.subtracting([.numericPad, .function, .capsLock]).isEmpty else { return false }
    guard let index = group.items.firstIndex(where: { $0.id == id }) else { return false }

    let destination: Int

    switch event.specialKey {
    case .leftArrow: destination = max(0, index - 1)
    case .rightArrow: destination = min(group.items.count - 1, index + 1)
    case .home: destination = 0
    case .end: destination = group.items.count - 1
    default: return false
    }

    let next = group.items[destination].id
    onAction(.select(next))
    window?.makeFirstResponder(cells[next])
    return true
  }

  @objc func showOverflow() {
    let menu = NSMenu()

    for tab in group.items {
      let item = actionItem(tab.title, .select(tab.id))
      item.state = group.selection == tab.id ? .on : .off
      menu.addItem(item)
    }

    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: overflow)
  }

  private func actionItem(_ title: String, _ action: TabAction) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: #selector(runMenuAction(_:)), keyEquivalent: "")
    item.target = self
    item.representedObject = action
    return item
  }

  @objc private func runMenuAction(_ sender: NSMenuItem) {
    if let action = sender.representedObject as? TabAction { onAction(action) }
  }
}
