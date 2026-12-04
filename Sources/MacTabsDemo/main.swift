import AppKit
import MacTabs

@MainActor
final class Demo: NSObject, NSApplicationDelegate {
  private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 350), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
  private let strip = TabStrip()
  private let selection = NSTextField(labelWithString: "")
  private var tabs = TabGroup()
  private var count = 0

  func applicationDidFinishLaunching(_ notification: Notification) {
    let root = NSView()
    let files = NSStackView(views: ["main.swift", "TabGroup.swift", "TabStrip.swift"].map { filename in
      let button = NSButton(title: filename, target: self, action: #selector(preview(_:)))
      button.bezelStyle = .rounded
      return button
    })
    let keep = NSButton(title: "Keep Open", target: self, action: #selector(keepSelected))
    window.title = "MacTabs Demo"
    window.contentView = root
    window.contentMinSize = NSSize(width: 300, height: 200)
    strip.onAction = { [weak self] in self?.perform($0) }

    for child in [strip, files, selection, keep] {
      child.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(child)
    }

    NSLayoutConstraint.activate([
      strip.topAnchor.constraint(equalTo: root.topAnchor),
      strip.leadingAnchor.constraint(equalTo: root.leadingAnchor),
      strip.trailingAnchor.constraint(equalTo: root.trailingAnchor),
      files.topAnchor.constraint(equalTo: strip.bottomAnchor, constant: 20),
      files.centerXAnchor.constraint(equalTo: root.centerXAnchor),
      selection.centerXAnchor.constraint(equalTo: root.centerXAnchor),
      selection.centerYAnchor.constraint(equalTo: root.centerYAnchor),
      keep.topAnchor.constraint(equalTo: selection.bottomAnchor, constant: 12),
      keep.centerXAnchor.constraint(equalTo: root.centerXAnchor)
    ])

    for _ in 0..<6 { addTab() }

    render()
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

  @objc private func preview(_ sender: NSButton) {
    tabs.open(.init(id: sender.title, title: sender.title, symbol: "doc", kind: .preview))
    render()
  }

  @objc private func keepSelected() {
    if let id = tabs.selection { perform(.promote(id)) }
  }

  private func addTab() {
    count += 1
    tabs.open(.init(id: "tab-\(count)", title: "Tab \(count)", symbol: "doc.text"))
  }

  private func perform(_ action: TabAction) {
    switch action {
    case .newTab: addTab()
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
}

let application = NSApplication.shared
let demo = Demo()
application.setActivationPolicy(.regular)
application.delegate = demo
application.run()
