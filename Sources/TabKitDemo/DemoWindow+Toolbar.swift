import AppKit

extension NSToolbarItem.Identifier {
  static let tabs = Self("tabs")
  static let newTab = Self("newTab")
  static let pinTab = Self("pinTab")
  static let markEdited = Self("markEdited")
}

/// The toolbar can hold the tab strip. Removing the strip from the toolbar, from the View menu or by customizing, puts it back
/// above the editor, so the window works either way. Toolbars with one identifier share their items, so every window follows.
extension DemoWindow: NSToolbarDelegate, NSToolbarItemValidation {
  var showsTabsInToolbar: Bool { window.toolbar?.items.contains { $0.itemIdentifier == .tabs } == true }

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [.toggleSidebar, .sidebarTrackingSeparator, .pinTab, .markEdited, .flexibleSpace, .inspectorTrackingSeparator, .toggleInspector] }

  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.toggleSidebar, .sidebarTrackingSeparator, .tabs, .newTab, .pinTab, .markEdited, .space, .flexibleSpace, .inspectorTrackingSeparator, .toggleInspector]
  }

  func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
    let item = NSToolbarItem(itemIdentifier: identifier)
    item.target = self

    switch identifier {
    case .tabs:
      item.label = String(localized: .toolbarTabs)
      item.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: nil)
      // The toolbar's glass platter would show the tabs through a portal that drops their move animations, so the strip draws its own glass.
      item.isBordered = false
    case .newTab:
      item.label = String(localized: .toolbarNewTab)
      item.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
      item.action = #selector(newTab)
    case .pinTab:
      item.label = String(localized: .toolbarPin)
      item.image = NSImage(systemSymbolName: "pin", accessibilityDescription: nil)
      item.action = #selector(togglePin)
    case .markEdited:
      item.label = String(localized: .toolbarEdited)
      item.image = NSImage(systemSymbolName: "circle", accessibilityDescription: nil)
      item.action = #selector(toggleSelectedEdited)
    default: return nil
    }

    item.paletteLabel = item.label
    return item
  }

  // The strip joins the item only once the item is really added, so a palette drag that ends elsewhere leaves it in the editor.
  func toolbarWillAddItem(_ notification: Notification) {
    guard notification.object as? NSToolbar === window.toolbar, let item = notification.userInfo?[NSToolbarUserInfoKey.itemKey.rawValue] as? NSToolbarItem, item.itemIdentifier == .tabs else { return }

    strip.removeFromSuperview()
    // A glass track blurs the text that scrolls under the toolbar, where a fill would let it show through the tabs.
    strip.blursBehindTrack = true
    strip.titleFont = .systemFont(ofSize: NSFont.systemFontSize)
    strip.centersTabs = true
    playground.revision += 1
    item.view = strip
    updatePageTop()
    // A visible title holds its space and pushes the whole strip into the toolbar's overflow menu.
    window.titleVisibility = .hidden
  }

  func toolbarDidRemoveItem(_ notification: Notification) {
    guard notification.object as? NSToolbar === window.toolbar, let item = notification.userInfo?[NSToolbarUserInfoKey.itemKey.rawValue] as? NSToolbarItem, item.itemIdentifier == .tabs else { return }

    placeStripInEditor()
    window.titleVisibility = .visible
  }

  func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
    let selected = strip.group.selected

    switch item.itemIdentifier {
    case .pinTab:
      item.image = NSImage(systemSymbolName: selected?.isPinned == true ? "pin.fill" : "pin", accessibilityDescription: nil)
      item.toolTip = String(localized: selected?.isPinned == true ? .menuWindowUnpinTab : .menuWindowPinTab)
      return selected != nil
    case .markEdited:
      item.image = NSImage(systemSymbolName: selected?.isEdited == true ? "circle.fill" : "circle", accessibilityDescription: nil)
      item.toolTip = String(localized: selected?.isEdited == true ? .menuTabMarkSaved : .menuTabMarkEdited)
      return selected != nil
    default: return true
    }
  }

  @objc func toggleTabsInToolbar() {
    guard let toolbar = window.toolbar else { return }
    guard !showsTabsInToolbar else { return toolbar.removeItem(identifier: .tabs) }

    let separator = toolbar.items.firstIndex { $0.itemIdentifier == .sidebarTrackingSeparator }
    toolbar.insertItem(withItemIdentifier: .tabs, at: separator.map { $0 + 1 } ?? 0)
  }

  @objc func toggleContentBehindToolbar() { contentBehindToolbar.toggle() }

  /// Each Toolbar Style menu item's tag is the raw value of its style.
  @objc func chooseToolbarStyle(_ sender: NSMenuItem) {
    if let style = NSWindow.ToolbarStyle(rawValue: sender.tag) { window.toolbarStyle = style }
  }

  /// Each Toolbar Display menu item's tag is the raw value of its mode. Toolbars with one identifier share it, so every window follows.
  @objc func chooseToolbarDisplayMode(_ sender: NSMenuItem) {
    if let mode = NSToolbar.DisplayMode(rawValue: UInt(sender.tag)) { window.toolbar?.displayMode = mode }
  }
}
