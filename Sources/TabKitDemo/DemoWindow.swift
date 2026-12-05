import AppKit
import TabKit

/// One demo window: a tab strip over a file list. Tabs dragged out of the app open in a new window.
@MainActor
final class DemoWindow: NSObject, NSWindowDelegate, NSMenuItemValidation {
  private static var count = 0

  let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 370), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
  let strip = TabStrip()
  private let files = DemoFiles()
  private let selection = NSTextField(labelWithString: "")
  private let onDetach: (TabItem, NSPoint) -> Void
  private let onClose: (DemoWindow) -> Void

  init(onDetach: @escaping (TabItem, NSPoint) -> Void, onClose: @escaping (DemoWindow) -> Void) {
    self.onDetach = onDetach
    self.onClose = onClose
    super.init()

    let root = NSView()
    let header = NSVisualEffectView()
    header.material = .headerView
    header.blendingMode = .withinWindow
    header.state = .followsWindowActiveState

    let content = NSLayoutGuide()
    root.addLayoutGuide(content)
    window.title = String(localized: .appName)
    window.contentView = root
    window.contentMinSize = NSSize(width: 330, height: 224)
    window.isReleasedWhenClosed = false
    window.delegate = self
    strip.onAction = { [weak self] action in self?.perform(action) }
    strip.onNewTab = { [weak self] in self?.newTab() }
    strip.menuItems = { [weak self] id in self?.extraItems(for: id) ?? [] }
    files.onOpen = { [weak self] name, preview in self?.update { $0.open(.init(id: name, title: name, icon: .symbol("doc")), preview: preview) } }
    selection.font = .systemFont(ofSize: 19, weight: .medium)
    selection.lineBreakMode = .byTruncatingMiddle

    for child in [header, files, selection] {
      child.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(child)
    }

    strip.translatesAutoresizingMaskIntoConstraints = false
    header.addSubview(strip)

    NSLayoutConstraint.activate([
      header.topAnchor.constraint(equalTo: root.topAnchor),
      header.leadingAnchor.constraint(equalTo: root.leadingAnchor),
      header.trailingAnchor.constraint(equalTo: root.trailingAnchor),
      strip.topAnchor.constraint(equalTo: header.topAnchor, constant: 8),
      strip.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 8),
      strip.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -8),
      strip.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -8),
      files.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 4),
      files.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
      files.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
      files.widthAnchor.constraint(equalToConstant: 170),
      content.leadingAnchor.constraint(equalTo: files.trailingAnchor, constant: 12),
      content.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
      content.topAnchor.constraint(equalTo: files.topAnchor),
      content.bottomAnchor.constraint(equalTo: files.bottomAnchor),
      selection.centerYAnchor.constraint(equalTo: content.centerYAnchor),
      selection.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      selection.widthAnchor.constraint(lessThanOrEqualTo: content.widthAnchor)
    ])
  }

  func update(_ change: (inout TabGroup) -> Void) {
    change(&strip.group)
    selection.stringValue = strip.group.selected?.title ?? String(localized: .contentEmpty)
  }

  private func perform(_ action: TabAction) {
    guard case .detach(let id, let point) = action, let item = strip.group.items.first(where: { $0.id == id }) else { return update { $0.apply(action) } }

    update { $0.close(id) }
    onDetach(item, point)
  }

  private func extraItems(for id: String) -> [NSMenuItem] {
    let edited = strip.group.items.first { $0.id == id }?.isEdited == true
    let item = NSMenuItem(title: String(localized: edited ? .menuTabMarkSaved : .menuTabMarkEdited), action: #selector(toggleEdited(_:)), keyEquivalent: "")
    item.target = self
    item.representedObject = id
    return [item]
  }

  @objc private func toggleEdited(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String, let item = strip.group.items.first(where: { $0.id == id }) else { return }

    update { $0.setEdited(!item.isEdited, for: id) }
  }

  func windowWillClose(_ notification: Notification) { onClose(self) }

  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    let tabs = strip.group
    let index = tabs.items.firstIndex { $0.id == tabs.selection }

    switch item.action {
    case #selector(closeTab): return tabs.selected?.isPinned != true
    case #selector(moveTabLeft): return index.map { $0 > 0 } ?? false
    case #selector(moveTabRight): return index.map { $0 + 1 < tabs.items.count } ?? false
    case #selector(showPreviousTab), #selector(showNextTab): return tabs.items.count > 1 && index != nil
    case #selector(togglePin):
      item.title = String(localized: tabs.selected?.isPinned == true ? .menuWindowUnpinTab : .menuWindowPinTab)
      return index != nil
    default: return true
    }
  }

  private func moveSelectedTab(by offset: Int) {
    guard let id = strip.group.selection, let index = strip.group.items.firstIndex(where: { $0.id == id }) else { return }

    update { $0.move(id, to: index + offset) }
  }

  @objc func newTab() {
    Self.count += 1
    update { $0.open(.init(id: "tab-\(Self.count)", title: String(localized: .contentUntitled(number: Self.count)), icon: .symbol("doc.text"))) }
  }

  @objc func closeTab() {
    guard strip.group.selection != nil else { return window.performClose(nil) }

    update { $0.closeSelected() }
  }

  @objc func showPreviousTab() { update { $0.cycle(-1) } }

  @objc func showNextTab() { update { $0.cycle(1) } }

  @objc func moveTabLeft() { moveSelectedTab(by: -1) }

  @objc func moveTabRight() { moveSelectedTab(by: 1) }

  @objc func togglePin() {
    guard let id = strip.group.selection else { return }

    update { $0.apply(.togglePin(id)) }
  }
}
