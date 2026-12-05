import AppKit

extension TabStrip {
  func contextMenu(for id: String) -> NSMenu? {
    guard let index = group.items.firstIndex(where: { $0.id == id }) else { return nil }

    let menu = NSMenu()
    menu.autoenablesItems = false
    menu.items = [
      actionItem(String(localized: .tabClose), .close(id)),
      actionItem(String(localized: .tabCloseOthers), .closeOthers(id), enabled: group.items.count > 1),
      actionItem(String(localized: .tabCloseRight), .closeRight(id), enabled: index + 1 < group.items.count),
      actionItem(String(localized: .tabCloseLeft), .closeLeft(id), enabled: index > 0),
      .separator(),
      actionItem(String(localized: group.items[index].isPinned ? .tabMenuUnpin : .tabMenuPin), .togglePin(id))
    ]

    if group.previewID == id { menu.insertItem(actionItem(String(localized: .tabKeepOpen), .promote(id)), at: 5) }

    let extra = menuItems(id)

    if !extra.isEmpty { menu.items += [.separator()] + extra }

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

  func overflowMenu() -> NSMenu {
    let menu = NSMenu()
    let dot = TabCell.dotImage?.withSymbolConfiguration(TabCell.dotSize.applying(.init(paletteColors: [.controlAccentColor])))
    dot?.accessibilityDescription = String(localized: .tabActivity)

    for tab in group.items {
      let item = actionItem(tab.title, .select(tab.id))
      item.state = group.selection == tab.id ? .on : .off

      if tab.hasActivity { item.image = dot }

      menu.addItem(item)
    }

    return menu
  }

  @objc func showOverflow() { overflowMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: overflow) }

  private func actionItem(_ title: String, _ action: TabAction, enabled: Bool = true) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: #selector(runMenuAction(_:)), keyEquivalent: "")
    item.target = self
    item.representedObject = action
    item.isEnabled = enabled
    return item
  }

  @objc private func runMenuAction(_ sender: NSMenuItem) {
    if let action = sender.representedObject as? TabAction { onAction(action) }
  }
}
