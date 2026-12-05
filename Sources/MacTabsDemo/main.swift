import AppKit
import MacTabs

@MainActor
final class Demo: NSObject, NSApplicationDelegate {
  private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 370), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
  private let strip = TabStrip()
  private let files = DemoFiles()
  private let selection = NSTextField(labelWithString: "")
  private var tabs = TabGroup()
  private var count = 0

  func applicationDidFinishLaunching(_ notification: Notification) {
    let root = NSView()
    let header = NSVisualEffectView()
    header.material = .headerView
    header.blendingMode = .withinWindow
    header.state = .followsWindowActiveState

    let content = NSLayoutGuide()
    root.addLayoutGuide(content)
    window.title = "MacTabs Demo"
    window.contentView = root
    window.contentMinSize = NSSize(width: 330, height: 224)
    strip.onAction = { [weak self] in self?.perform($0) }
    files.onOpen = { [weak self] name, preview in self?.openFile(name, preview: preview) }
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
      TabItem(id: "overview", title: "Overview", symbol: "square.grid.2x2"),
      TabItem(id: "sessions", title: "Sessions", symbol: "bubble.left.and.bubble.right"),
      TabItem(id: "app", title: "AppDelegate.swift", symbol: "swift"),
      TabItem(id: "viewer", title: "Viewer.swift", symbol: "swift"),
      TabItem(id: "notes", title: "Notes.md", symbol: "doc.text"),
      TabItem(id: "build", title: "Build Log", symbol: "terminal")
    ]

    for example in examples { tabs.open(example, selecting: false) }

    tabs.select("viewer")
    render()
    installMenu()
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

  private func openFile(_ name: String, preview: Bool) {
    tabs.open(.init(id: name, title: name, symbol: "doc", kind: preview ? .preview : .regular))
    render()
  }

  @objc private func newTab() { perform(.newTab) }

  @objc private func closeTab() {
    guard let id = tabs.selection else { return window.performClose(nil) }

    perform(.close(id))
  }

  private func perform(_ action: TabAction) {
    switch action {
    case .newTab:
      count += 1
      tabs.open(.init(id: "tab-\(count)", title: "Untitled \(count)", symbol: "doc.text"))
    case .select(let id): tabs.select(id)
    case .close(let id): tabs.close(id)
    case .closeOthers(let id): tabs.closeOthers(keeping: id)
    case .togglePin(let id): tabs.setPinned(tabs.items.first { $0.id == id }?.kind != .pinned, for: id)
    case .promote(let id): tabs.promote(id)
    case .move(let id, let before): tabs.move(id, before: before)
    }

    render()
  }

  private func render() {
    strip.render(tabs)
    selection.stringValue = tabs.selected?.title ?? "No Tab Selected"
  }

  private func installMenu() {
    let main = NSMenu()
    let app = NSMenuItem()
    let file = NSMenuItem()
    app.submenu = NSMenu(title: "MacTabs Demo")
    file.submenu = NSMenu(title: "File")
    app.submenu?.addItem(withTitle: "Quit MacTabs Demo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    file.submenu?.addItem(withTitle: "New Tab", action: #selector(newTab), keyEquivalent: "t").target = self
    file.submenu?.addItem(withTitle: "Close Tab", action: #selector(closeTab), keyEquivalent: "w").target = self
    main.addItem(app)
    main.addItem(file)
    NSApp.mainMenu = main
  }
}

let application = NSApplication.shared
let demo = Demo()
application.setActivationPolicy(.regular)
application.delegate = demo
application.run()
