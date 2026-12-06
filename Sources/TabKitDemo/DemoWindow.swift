import AppKit
import TabKit

/// One demo window: a file sidebar beside a tab strip, which sits above the editor or in the toolbar. Tabs dragged out of the app open in a new window.
final class DemoWindow: NSObject, NSWindowDelegate, NSMenuItemValidation {
  private static var count = 0

  let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 370), styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
  let strip = TabStrip()
  private let files = DemoFiles()
  private let editor = NSView()
  /// The editor's text, which scrolls under the toolbar when `contentBehindToolbar` is on.
  private let page = NSTextView.scrollableTextView()
  private var pageTop: NSLayoutConstraint?
  var contentBehindToolbar = true { didSet { updatePageTop() } }
  private let onDetach: (TabItem, NSPoint) -> Void
  private let onClose: (DemoWindow) -> Void

  init(onDetach: @escaping (TabItem, NSPoint) -> Void, onClose: @escaping (DemoWindow) -> Void) {
    self.onDetach = onDetach
    self.onClose = onClose
    super.init()

    let content = NSViewController()
    content.view = editor

    let sidebar = NSSplitViewItem(sidebarWithViewController: files)
    sidebar.minimumThickness = 180
    sidebar.maximumThickness = 320
    let split = NSSplitViewController()
    split.addSplitViewItem(sidebar)
    split.addSplitViewItem(NSSplitViewItem(viewController: content))

    window.title = String(localized: .appName)
    window.contentViewController = split
    window.setContentSize(NSSize(width: 1200, height: 370))
    window.contentMinSize = NSSize(width: 560, height: 224)
    window.isReleasedWhenClosed = false
    window.delegate = self
    strip.onAction = { [weak self] action in self?.perform(action) }
    strip.onNewTab = { [weak self] in self?.newTab() }
    strip.menuItems = { [weak self] id in self?.extraItems(for: id) ?? [] }
    strip.fieldPlaceholder = String(localized: .fieldPlaceholder)
    // In the toolbar, a narrow window leaves the strip this wide and its own overflow menu takes over, rather than the toolbar's.
    strip.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true
    files.onOpen = { [weak self] item, preview in self?.update { $0.open(item, preview: preview) } }
    (page.documentView as? NSTextView)?.isEditable = false
    (page.documentView as? NSTextView)?.textContainerInset = NSSize(width: 16, height: 12)
    page.translatesAutoresizingMaskIntoConstraints = false
    editor.addSubview(page)

    NSLayoutConstraint.activate([
      page.leadingAnchor.constraint(equalTo: editor.leadingAnchor),
      page.trailingAnchor.constraint(equalTo: editor.trailingAnchor),
      page.bottomAnchor.constraint(equalTo: editor.bottomAnchor)
    ])

    placeStripInEditor()
    update { _ in }

    // Set last: a saved configuration with the strip in it moves the strip out of the editor.
    let toolbar = NSToolbar(identifier: "DemoToolbar")
    toolbar.delegate = self
    toolbar.allowsUserCustomization = true
    toolbar.autosavesConfiguration = true
    toolbar.displayMode = .iconOnly
    window.toolbarStyle = .unified
    window.toolbar = toolbar
  }

  func placeStripInEditor() {
    strip.removeFromSuperview()
    strip.translatesAutoresizingMaskIntoConstraints = false
    editor.addSubview(strip)
    strip.hasGlassTrack = false
    strip.titleFont = .systemFont(ofSize: NSFont.smallSystemFontSize)
    strip.loneTabWidth = nil

    NSLayoutConstraint.activate([
      strip.topAnchor.constraint(equalTo: editor.safeAreaLayoutGuide.topAnchor, constant: 8),
      strip.leadingAnchor.constraint(equalTo: editor.leadingAnchor, constant: 8),
      strip.trailingAnchor.constraint(equalTo: editor.trailingAnchor, constant: -8)
    ])

    updatePageTop()
  }

  /// Below the strip while it sits in the editor; otherwise under the toolbar or below it.
  func updatePageTop() {
    pageTop?.isActive = false
    // An opaque titlebar would cover the text that scrolls under the toolbar.
    window.titlebarAppearsTransparent = contentBehindToolbar && strip.superview !== editor

    if strip.superview === editor {
      pageTop = page.topAnchor.constraint(equalTo: strip.bottomAnchor, constant: 8)
    } else if contentBehindToolbar {
      pageTop = page.topAnchor.constraint(equalTo: editor.topAnchor)
    } else {
      pageTop = page.topAnchor.constraint(equalTo: editor.safeAreaLayoutGuide.topAnchor)
    }

    pageTop?.isActive = true
  }

  func update(_ change: (inout TabGroup) -> Void) {
    change(&strip.group)
    let title = strip.group.selected?.title ?? String(localized: .contentEmpty)
    let text = NSMutableAttributedString(string: title + "\n", attributes: [.font: NSFont.systemFont(ofSize: 19, weight: .medium), .foregroundColor: NSColor.labelColor])
    let lines = (1...200).map(String.init).joined(separator: "\n")
    text.append(NSAttributedString(string: lines, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor]))
    (page.documentView as? NSTextView)?.textStorage?.setAttributedString(text)
  }

  private func perform(_ action: TabAction) {
    switch action {
    case .detach(let id, let point):
      guard let item = strip.group.items.first(where: { $0.id == id }) else { return }

      update { $0.close(id) }
      onDetach(item, point)
    case .submit(let id, let text):
      guard !text.isEmpty else { return }

      update {
        $0.setTitle((text as NSString).lastPathComponent, for: id)
        $0.setFieldText(text, for: id)
      }
    default: update { $0.apply(action) }
    }
  }

  private func extraItems(for id: String) -> [NSMenuItem] {
    let edited = strip.group.items.first { $0.id == id }?.isEdited == true
    let item = NSMenuItem(title: String(localized: edited ? .menuTabMarkSaved : .menuTabMarkEdited), action: #selector(toggleEdited(_:)), keyEquivalent: "")
    item.target = self
    item.representedObject = id
    return [item]
  }

  @objc private func toggleEdited(_ sender: NSMenuItem) {
    if let id = sender.representedObject as? String { toggleEdited(id: id) }
  }

  @objc func toggleSelectedEdited() {
    if let id = strip.group.selection { toggleEdited(id: id) }
  }

  private func toggleEdited(id: String) {
    guard let item = strip.group.items.first(where: { $0.id == id }) else { return }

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
    case #selector(openLocation): return strip.editsSelectedTab && index != nil
    case #selector(toggleSafariStyleTabs):
      item.state = strip.editsSelectedTab ? .on : .off
      return true
    case #selector(toggleTabsInToolbar):
      item.state = showsTabsInToolbar ? .on : .off
      return true
    case #selector(toggleContentBehindToolbar):
      item.state = contentBehindToolbar ? .on : .off
      return showsTabsInToolbar
    case #selector(chooseToolbarDisplayMode(_:)):
      item.state = window.toolbar?.displayMode.rawValue == UInt(item.tag) ? .on : .off
      return true
    case #selector(chooseToolbarStyle(_:)):
      item.state = window.toolbarStyle.rawValue == item.tag ? .on : .off
      return true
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
    strip.beginEditing()
  }

  @objc func openLocation() { strip.beginEditing() }

  @objc func toggleSafariStyleTabs() { strip.editsSelectedTab.toggle() }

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
