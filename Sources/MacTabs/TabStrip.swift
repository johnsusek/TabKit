import AppKit

@MainActor
public final class TabStrip: NSView {
  public static let height: CGFloat = 30

  public var onAction: (TabAction) -> Void = { _ in }
  public var showsNewTab = true { didSet { needsLayout = true } }

  private static let dragType = NSPasteboard.PasteboardType("org.mactabs.reorder")
  private static let buttonWidth: CGFloat = 28

  private let scroll = NSScrollView()
  private let row = NSStackView()
  private let overflow = StripButton(symbol: "chevron.down", label: String(localized: "Show All Tabs", bundle: .module))
  private let add = StripButton(symbol: "plus", label: String(localized: "New Tab", bundle: .module))
  private var cells: [String: TabCell] = [:]
  private var group = TabGroup()
  private var order: [String] = []
  private var selectionToReveal: String?
  private var draggingID: String?
  private var insertionX: CGFloat?

  public init() {
    super.init(frame: .zero)
    setAccessibilityElement(true)
    setAccessibilityRole(.tabGroup)
    setAccessibilityLabel(String(localized: "Tabs", bundle: .module))

    scroll.drawsBackground = false
    scroll.borderType = .noBorder
    scroll.horizontalScrollElasticity = .none
    scroll.documentView = row
    addSubview(scroll)

    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 1
    row.detachesHiddenViews = false

    addSubview(overflow)
    addSubview(add)
    add.onPress = { [weak self] in self?.onAction(.newTab) }
    overflow.onPress = { [weak self] in self?.showOverflow() }
    registerForDraggedTypes([Self.dragType])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  public override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.height) }

  public func render(_ group: TabGroup) {
    guard self.group != group else { return }

    let selectionChanged = self.group.selection != group.selection
    let hadFocus = (window?.firstResponder as? NSView)?.isDescendant(of: row) == true
    self.group = group
    let newOrder = group.items.map(\.id)

    for removed in Set(order).subtracting(newOrder) {
      guard let cell = cells.removeValue(forKey: removed) else { continue }

      row.removeArrangedSubview(cell)
      cell.removeFromSuperview()
    }

    for (index, item) in group.items.enumerated() {
      let cell = cells[item.id] ?? makeCell(item.id)
      cell.apply(item, selected: group.selection == item.id, active: window?.isKeyWindow == true)

      if row.arrangedSubviews.indices.contains(index), row.arrangedSubviews[index] === cell { continue }

      if cell.superview === row { row.removeArrangedSubview(cell) }

      row.insertArrangedSubview(cell, at: index)
    }

    order = newOrder
    if selectionChanged {
      selectionToReveal = group.selection

      if hadFocus, let id = group.selection { window?.makeFirstResponder(cells[id]?.titleButton) }
    }

    let children = order.compactMap { cells[$0]?.titleButton }
    setAccessibilityTabs(children)
    setAccessibilitySelectedChildren(children.filter { $0.isAccessibilitySelected() })

    if selectionChanged, window != nil { NSAccessibility.post(element: self, notification: .selectedChildrenChanged) }

    needsLayout = true
  }

  public override func layout() {
    super.layout()

    let documentWidth = row.fittingSize.width.rounded(.up)
    let addWidth = showsNewTab ? Self.buttonWidth : 0
    let needsOverflow = documentWidth > bounds.width - addWidth
    let overflowWidth = needsOverflow ? Self.buttonWidth : 0
    let viewport = max(0, bounds.width - addWidth - overflowWidth)
    scroll.frame = NSRect(x: 0, y: 0, width: viewport, height: bounds.height)
    row.frame = NSRect(x: 0, y: 0, width: documentWidth, height: bounds.height)
    add.frame = NSRect(x: viewport + overflowWidth, y: 0, width: addWidth, height: bounds.height)
    overflow.frame = NSRect(x: viewport, y: 0, width: overflowWidth, height: bounds.height)
    add.isHidden = !showsNewTab
    overflow.isHidden = !needsOverflow

    if let id = selectionToReveal, let cell = cells[id], viewport > 0 {
      row.layoutSubtreeIfNeeded()
      row.scrollToVisible(cell.frame)
      selectionToReveal = nil
    }

    needsDisplay = true
  }

  public override func draw(_ dirtyRect: NSRect) {
    NSColor.separatorColor.setFill()
    NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()

    if let insertionX {
      NSColor.controlAccentColor.setFill()
      NSRect(x: insertionX - 1, y: 3, width: 2, height: bounds.height - 6).fill()
    }
  }

  public override func viewWillMove(toWindow newWindow: NSWindow?) {
    super.viewWillMove(toWindow: newWindow)

    guard let window else { return }

    NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: window)
    NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
  }

  public override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    updateActivity()
    guard let window else { return }

    for notification in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      NotificationCenter.default.addObserver(self, selector: #selector(updateActivity), name: notification, object: window)
    }
  }

  @objc private func updateActivity() {
    for cell in cells.values { cell.isWindowActive = window?.isKeyWindow == true }
  }

  private func makeCell(_ id: String) -> TabCell {
    let cell = TabCell()
    cells[id] = cell
    cell.titleButton.onPress = { [weak self] in self?.onAction(.select(id)) }
    cell.closeButton.onPress = { [weak self] in self?.onAction(.close(id)) }
    cell.titleButton.onKey = { [weak self] event in self?.handleKey(event, for: id) ?? false }
    cell.titleButton.menuProvider = { [weak self] in self?.menu(for: id) }
    cell.closeButton.menuProvider = cell.titleButton.menuProvider
    cell.pinButton.menuProvider = cell.titleButton.menuProvider
    cell.pinButton.onPress = { [weak self] in self?.onAction(.togglePin(id)) }
    cell.titleButton.onDrag = { [weak self, weak cell] event in
      guard let self, let cell else { return }

      beginReorder(id, event: event, from: cell)
    }
    return cell
  }

  private func handleKey(_ event: NSEvent, for id: String) -> Bool {
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    guard flags.subtracting([.numericPad, .function, .capsLock]).isEmpty else { return false }
    guard let index = order.firstIndex(of: id) else { return false }

    let destination: Int

    switch event.specialKey {
    case .leftArrow: destination = max(0, index - 1)
    case .rightArrow: destination = min(order.count - 1, index + 1)
    case .home: destination = 0
    case .end: destination = order.count - 1
    default: return false
    }

    let next = order[destination]
    onAction(.select(next))
    window?.makeFirstResponder(cells[next]?.titleButton)
    return true
  }

  private func menu(for id: String) -> NSMenu? {
    guard let index = group.items.firstIndex(where: { $0.id == id }) else { return nil }

    let item = group.items[index]
    let menu = NSMenu()

    if item.kind == .preview { menu.addItem(actionItem(String(localized: "Keep Tab Open", bundle: .module), .promote(id))) }

    let pin = item.kind == .pinned ? String(localized: "Unpin Tab", bundle: .module) : String(localized: "Pin Tab", bundle: .module)
    menu.addItem(actionItem(pin, .togglePin(id)))

    if index > 0 {
      menu.addItem(actionItem(String(localized: "Move Tab Left", bundle: .module), .move(id, before: order[index - 1])))
    }

    if index + 1 < order.count {
      let before = index + 2 < order.count ? order[index + 2] : nil
      menu.addItem(actionItem(String(localized: "Move Tab Right", bundle: .module), .move(id, before: before)))
    }

    menu.addItem(.separator())
    menu.addItem(actionItem(String(localized: "Close Tab", bundle: .module), .close(id)))

    if order.count > 1 { menu.addItem(actionItem(String(localized: "Close Other Tabs", bundle: .module), .closeOthers(id))) }

    return menu
  }

  private func showOverflow() {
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

  private func beginReorder(_ id: String, event: NSEvent, from cell: TabCell) {
    guard draggingID == nil else { return }

    draggingID = id
    let pasteboard = NSPasteboardItem()
    pasteboard.setString(id, forType: Self.dragType)
    let item = NSDraggingItem(pasteboardWriter: pasteboard)
    let image = NSImage(size: cell.bounds.size)

    if let bitmap = cell.bitmapImageRepForCachingDisplay(in: cell.bounds) {
      cell.cacheDisplay(in: cell.bounds, to: bitmap)
      image.addRepresentation(bitmap)
    }

    let point = convert(event.locationInWindow, from: nil)
    item.setDraggingFrame(NSRect(origin: NSPoint(x: point.x - 24, y: point.y - 14), size: cell.bounds.size), contents: image)
    beginDraggingSession(with: [item], event: event, source: self)
  }

  private func dropTarget(_ sender: any NSDraggingInfo) -> (before: String?, coordinate: CGFloat) {
    let point = row.convert(sender.draggingLocation, from: nil)
    let destination = order.compactMap { id in cells[id].map { (id, $0.frame) } }.first { point.x < $0.1.midX }
    let coordinate = destination?.1.minX ?? row.bounds.maxX
    return (destination?.0, convert(NSPoint(x: coordinate, y: 0), from: row).x)
  }

  private func updateDrag(_ sender: any NSDraggingInfo) -> NSDragOperation {
    guard sender.draggingSource as? TabStrip === self, draggingID != nil else { return [] }

    let clip = scroll.contentView
    let point = convert(sender.draggingLocation, from: nil)
    let direction: CGFloat = point.x < 18 ? -1 : point.x > scroll.frame.maxX - 18 ? 1 : 0

    if direction != 0 {
      let maximum = max(0, row.bounds.width - clip.bounds.width)
      let offset = min(maximum, max(0, clip.bounds.minX + direction * 10))
      clip.scroll(to: NSPoint(x: offset, y: 0))
      scroll.reflectScrolledClipView(clip)
    }

    insertionX = min(max(1, dropTarget(sender).coordinate), scroll.frame.maxX - 1)
    needsDisplay = true
    return .move
  }

  public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { updateDrag(sender) }
  public override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { updateDrag(sender) }

  public override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    insertionX = nil
    needsDisplay = true
  }

  public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    guard sender.draggingSource as? TabStrip === self, let draggingID else { return false }

    onAction(.move(draggingID, before: dropTarget(sender).before))
    return true
  }
}

extension TabStrip: NSDraggingSource {
  public func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
    context == .withinApplication ? .move : []
  }

  public func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    draggingID = nil
    insertionX = nil
    needsDisplay = true
  }
}
