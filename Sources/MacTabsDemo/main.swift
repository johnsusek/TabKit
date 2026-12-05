import AppKit
import MacTabs

@MainActor
final class Demo: NSObject, NSApplicationDelegate, NSMenuItemValidation {
  private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 370), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
  private let strip = TabStrip()
  private let files = DemoFiles()
  private let selection = NSTextField(labelWithString: "")
  private var count = 0

  func applicationDidFinishLaunching(_ notification: Notification) {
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
    strip.onAction = { [weak self] action in self?.update { $0.apply(action) } }
    strip.onNewTab = { [weak self] in self?.newTab() }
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

    let examples = [
      TabItem(id: "overview", title: "Overview", icon: .symbol("square.grid.2x2")),
      TabItem(id: "sessions", title: "Sessions", icon: .symbol("bubble.left.and.bubble.right")),
      TabItem(id: "app", title: "AppDelegate.swift", icon: .symbol("swift")),
      TabItem(id: "viewer", title: "Viewer.swift", icon: .symbol("swift")),
      TabItem(id: "notes", title: "Notes.md", icon: .symbol("doc.text")),
      TabItem(id: "build", title: "Build Log", icon: .symbol("terminal"))
    ]

    update { tabs in
      for example in examples { tabs.open(example, selecting: false) }

      tabs.select("viewer")
    }

    installMenu()
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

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

  private func update(_ change: (inout TabGroup) -> Void) {
    change(&strip.group)
    selection.stringValue = strip.group.selected?.title ?? String(localized: .contentEmpty)
  }

  private func moveSelectedTab(by offset: Int) {
    guard let id = strip.group.selection, let index = strip.group.items.firstIndex(where: { $0.id == id }) else { return }

    update { $0.move(id, to: index + offset) }
  }

  @objc private func newTab() {
    count += 1
    update { $0.open(.init(id: "tab-\(count)", title: String(localized: .contentUntitled(number: count)), icon: .symbol("doc.text"))) }
  }

  @objc private func closeTab() {
    guard strip.group.selection != nil else { return window.performClose(nil) }

    update { $0.closeSelected() }
  }

  @objc private func showPreviousTab() { update { $0.cycle(-1) } }

  @objc private func showNextTab() { update { $0.cycle(1) } }

  @objc private func moveTabLeft() { moveSelectedTab(by: -1) }

  @objc private func moveTabRight() { moveSelectedTab(by: 1) }

  @objc private func togglePin() {
    guard let id = strip.group.selection else { return }

    update { $0.apply(.togglePin(id)) }
  }

  private func installMenu() {
    let main = NSMenu()
    let app = NSMenuItem()
    let file = NSMenuItem()
    let windowItem = NSMenuItem()
    let windowMenu = NSMenu(title: String(localized: .menuWindow))
    app.submenu = NSMenu(title: String(localized: .appName))
    file.submenu = NSMenu(title: String(localized: .menuFile))
    windowItem.submenu = windowMenu
    app.submenu?.addItem(withTitle: String(localized: .menuAppQuit), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    file.submenu?.addItem(withTitle: String(localized: .menuFileNewTab), action: #selector(newTab), keyEquivalent: "t").target = self
    file.submenu?.addItem(withTitle: String(localized: .menuFileCloseTab), action: #selector(closeTab), keyEquivalent: "w").target = self
    windowMenu.addItem(withTitle: String(localized: .menuWindowPreviousTab), action: #selector(showPreviousTab), keyEquivalent: "{").target = self
    windowMenu.addItem(withTitle: String(localized: .menuWindowNextTab), action: #selector(showNextTab), keyEquivalent: "}").target = self
    windowMenu.addItem(.separator())
    windowMenu.addItem(withTitle: String(localized: .menuWindowPinTab), action: #selector(togglePin), keyEquivalent: "").target = self
    windowMenu.addItem(withTitle: String(localized: .menuWindowMoveTabLeft), action: #selector(moveTabLeft), keyEquivalent: "").target = self
    windowMenu.addItem(withTitle: String(localized: .menuWindowMoveTabRight), action: #selector(moveTabRight), keyEquivalent: "").target = self
    main.addItem(app)
    main.addItem(file)
    main.addItem(windowItem)
    NSApp.mainMenu = main
    NSApp.windowsMenu = windowMenu
  }
}

let application = NSApplication.shared
let demo = Demo()
application.setActivationPolicy(.regular)
application.delegate = demo
application.run()
