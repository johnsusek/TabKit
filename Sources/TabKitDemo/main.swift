import AppKit
import TabKit

final class Demo: NSObject, NSApplicationDelegate {
  private var windows: [DemoWindow] = []
  private let playground = Playground()

  func applicationDidFinishLaunching(_ notification: Notification) {
    // System window tabs would add Show Tab Bar to the View menu, beside the demo's own tabs.
    NSWindow.allowsAutomaticWindowTabbing = false

    let examples = [
      TabItem(id: "overview", title: "Overview", icon: .symbol("square.grid.2x2")),
      TabItem(id: "sessions", title: "Sessions", icon: .symbol("bubble.left.and.bubble.right")),
      TabItem(id: "app", title: "AppDelegate.swift", icon: .symbol("swift")),
      TabItem(id: "viewer", title: "Viewer.swift", icon: .symbol("swift"), isEdited: true),
      TabItem(id: "notes", title: "Notes.md", icon: .symbol("doc.text")),
      TabItem(id: "build", title: "Build Log", icon: .symbol("terminal"))
    ].map { item in
      var item = item
      item.fieldText = "~/Demo/\(item.title)"
      return item
    }

    let first = makeWindow()

    first.update { tabs in
      for example in examples { tabs.open(example, selecting: false) }

      tabs.select("viewer")
    }

    installMenu()

    if !first.window.setFrameUsingName("Demo") { first.window.center() }

    first.window.setFrameAutosaveName("Demo")
    first.window.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

  private func makeWindow() -> DemoWindow {
    let window = DemoWindow(playground: playground, onDetach: { [weak self] item, point in self?.detach(item, at: point) }, onClose: { [weak self] closed in self?.windows.removeAll { $0 === closed } })
    windows.append(window)
    return window
  }

  /// Opens a torn-off tab in a new window whose strip sits under the drop point.
  private func detach(_ item: TabItem, at point: NSPoint) {
    let detached = makeWindow()
    detached.update { $0.open(item) }
    detached.window.setFrameTopLeftPoint(NSPoint(x: point.x - 100, y: point.y + 20))
    detached.window.makeKeyAndOrderFront(nil)
  }

  private func installMenu() {
    let main = NSMenu()
    let app = NSMenuItem()
    let file = NSMenuItem()
    let view = NSMenuItem()
    let windowItem = NSMenuItem()
    let windowMenu = NSMenu(title: String(localized: .menuWindow))
    app.submenu = NSMenu(title: String(localized: .appName))
    file.submenu = NSMenu(title: String(localized: .menuFile))
    view.submenu = NSMenu(title: String(localized: .menuView))
    windowItem.submenu = windowMenu
    app.submenu?.addItem(withTitle: String(localized: .menuAppQuit), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    file.submenu?.addItem(withTitle: String(localized: .menuFileNewTab), action: #selector(DemoWindow.newTab), keyEquivalent: "t")
    file.submenu?.addItem(withTitle: String(localized: .menuFileOpenLocation), action: #selector(DemoWindow.openLocation), keyEquivalent: "l")
    file.submenu?.addItem(withTitle: String(localized: .menuFileCloseTab), action: #selector(DemoWindow.closeTab), keyEquivalent: "w")
    view.submenu?.addItem(withTitle: String(localized: .menuViewAddressField), action: #selector(DemoWindow.toggleAddressField), keyEquivalent: "")
    view.submenu?.addItem(withTitle: String(localized: .menuViewTabsInToolbar), action: #selector(DemoWindow.toggleTabsInToolbar), keyEquivalent: "")
    view.submenu?.addItem(withTitle: String(localized: .menuViewContentBehindToolbar), action: #selector(DemoWindow.toggleContentBehindToolbar), keyEquivalent: "")
    view.submenu?.addItem(.separator())
    let inspector = NSMenuItem(title: String(localized: .menuViewShowInspector), action: #selector(DemoWindow.toggleTabInspector), keyEquivalent: "i")
    inspector.keyEquivalentModifierMask = [.control, .command]
    view.submenu?.addItem(inspector)
    let copy = NSMenuItem(title: String(localized: .menuViewCopyTabSettings), action: #selector(DemoWindow.copyTabSettings), keyEquivalent: "c")
    copy.keyEquivalentModifierMask = [.option, .command]
    view.submenu?.addItem(copy)
    view.submenu?.addItem(withTitle: String(localized: .menuViewResetTabSettings), action: #selector(DemoWindow.resetTabSettings), keyEquivalent: "")
    view.submenu?.addItem(.separator())
    let styles = NSMenuItem(title: String(localized: .menuViewToolbarStyle), action: nil, keyEquivalent: "")
    styles.submenu = NSMenu(title: styles.title)
    let styleTitles: [(NSWindow.ToolbarStyle, LocalizedStringResource)] = [(.automatic, .menuViewToolbarStyleAutomatic), (.expanded, .menuViewToolbarStyleExpanded), (.preference, .menuViewToolbarStylePreference), (.unified, .menuViewToolbarStyleUnified), (.unifiedCompact, .menuViewToolbarStyleUnifiedCompact)]

    for (style, title) in styleTitles {
      styles.submenu?.addItem(withTitle: String(localized: title), action: #selector(DemoWindow.chooseToolbarStyle(_:)), keyEquivalent: "").tag = style.rawValue
    }

    view.submenu?.addItem(styles)
    let modes = NSMenuItem(title: String(localized: .menuViewToolbarDisplay), action: nil, keyEquivalent: "")
    modes.submenu = NSMenu(title: modes.title)
    // A shown toolbar turns .labelOnly and .default into .iconAndLabel, so only these two modes differ.
    let modeTitles: [(NSToolbar.DisplayMode, LocalizedStringResource)] = [(.iconAndLabel, .menuViewToolbarDisplayIconAndText), (.iconOnly, .menuViewToolbarDisplayIconOnly)]

    for (mode, title) in modeTitles {
      modes.submenu?.addItem(withTitle: String(localized: title), action: #selector(DemoWindow.chooseToolbarDisplayMode(_:)), keyEquivalent: "").tag = Int(mode.rawValue)
    }

    view.submenu?.addItem(modes)
    view.submenu?.addItem(withTitle: String(localized: .menuViewCustomizeToolbar), action: #selector(NSWindow.runToolbarCustomizationPalette(_:)), keyEquivalent: "")
    windowMenu.addItem(withTitle: String(localized: .menuWindowPreviousTab), action: #selector(DemoWindow.showPreviousTab), keyEquivalent: "{")
    windowMenu.addItem(withTitle: String(localized: .menuWindowNextTab), action: #selector(DemoWindow.showNextTab), keyEquivalent: "}")
    windowMenu.addItem(.separator())
    windowMenu.addItem(withTitle: String(localized: .menuWindowPinTab), action: #selector(DemoWindow.togglePin), keyEquivalent: "")
    windowMenu.addItem(withTitle: String(localized: .menuWindowMoveTabLeft), action: #selector(DemoWindow.moveTabLeft), keyEquivalent: "")
    windowMenu.addItem(withTitle: String(localized: .menuWindowMoveTabRight), action: #selector(DemoWindow.moveTabRight), keyEquivalent: "")
    main.addItem(app)
    main.addItem(file)
    main.addItem(view)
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
