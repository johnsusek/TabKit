import AppKit
import QuartzCore

@MainActor
public final class TabStrip: NSView {
  public static let height: CGFloat = 30
  static let trackVerticalInset: CGFloat = 1

  public var onAction: (TabAction) -> Void = { _ in }
  public var showsNewTab = true { didSet { needsLayout = true } }

  private static let dragType = NSPasteboard.PasteboardType("org.mactabs.reorder")
  private static let buttonWidth: CGFloat = 28

  private let track = NSBox()
  private let scroll = NSScrollView()
  private let row = NSView()
  private let overflow = StripButton(symbol: "chevron.down", label: String(localized: "Show All Tabs", bundle: .module))
  private let add = StripButton(symbol: "plus", label: String(localized: "New Tab", bundle: .module))
  private var cells: [String: TabCell] = [:]
  private var group = TabGroup()
  private var order: [String] = []
  private var selectionToReveal: String?
  private var rowLayout: TabRowLayout?
  private var heldLayout: TabRowLayout?
  private var layoutWidth: CGFloat?
  private var animateLayout = false
  private var tracking: NSTrackingArea?
  private var drag: Reorder?

  private struct Reorder {
    let id: String
    let grabOffset: CGFloat
    var index: Int
  }

  public init() {
    super.init(frame: .zero)
    setAccessibilityElement(true)
    setAccessibilityRole(.tabGroup)
    setAccessibilityLabel(String(localized: "Tabs", bundle: .module))

    track.boxType = .custom
    track.borderWidth = 0
    track.fillColor = .systemFill
    track.isHidden = true
    track.setAccessibilityElement(false)
    addSubview(track)

    scroll.drawsBackground = false
    scroll.borderType = .noBorder
    scroll.horizontalScrollElasticity = .none
    scroll.documentView = row
    addSubview(scroll)

    row.wantsLayer = true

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

      cell.removeFromSuperview()
    }

    for item in group.items {
      let cell = cells[item.id] ?? makeCell(item.id)
      cell.apply(item, selected: group.selection == item.id, active: window?.isKeyWindow == true)
    }

    if newOrder.count > order.count { heldLayout = nil }
    if newOrder != order { animateLayout = !order.isEmpty }

    order = newOrder

    if selectionChanged {
      if heldLayout == nil { selectionToReveal = group.selection }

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

    let addWidth = showsNewTab ? min(bounds.width, Self.buttonWidth) : 0
    let available = max(0, bounds.width - addWidth)
    let resized = layoutWidth != available

    if resized { heldLayout = nil }

    layoutWidth = available

    let layout = heldLayout ?? TabRowLayout(availableWidth: available, tabCount: order.count, overflowControlWidth: Self.buttonWidth)
    rowLayout = layout
    scroll.frame = NSRect(x: 0, y: 0, width: layout.viewportWidth, height: bounds.height)
    track.frame = scroll.frame.insetBy(dx: 0, dy: Self.trackVerticalInset)
    track.cornerRadius = track.frame.height / 2
    track.isHidden = order.isEmpty
    row.frame = NSRect(x: 0, y: 0, width: layout.documentWidth, height: bounds.height)
    overflow.frame = NSRect(x: scroll.frame.maxX, y: 0, width: layout.overflowWidth, height: bounds.height)
    add.frame = NSRect(x: overflow.frame.maxX, y: 0, width: addWidth, height: bounds.height)
    add.isHidden = !showsNewTab
    overflow.isHidden = layout.overflowWidth == 0

    var displayed = order

    if let drag, let index = displayed.firstIndex(of: drag.id) {
      displayed.remove(at: index)
      displayed.insert(drag.id, at: min(drag.index, displayed.count))
    }

    let animates = animateLayout && !resized && window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    animateLayout = false
    let pointer = window?.mouseLocationOutsideOfEventStream
    let stripPoint = pointer.map { convert($0, from: nil) }
    let rowPoint = pointer.map { row.convert($0, from: nil) }

    NSAnimationContext.runAnimationGroup { context in
      context.duration = animates ? 0.16 : 0
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)

      for (index, id) in displayed.enumerated() {
        guard let cell = cells[id] else { continue }

        let previous = index > 0 ? displayed[index - 1] : nil
        cell.showsLeadingDivider = previous != nil && id != group.selection && previous != group.selection && id != drag?.id && previous != drag?.id
        let frame = layout.frame(at: index, height: bounds.height)

        if let stripPoint, let rowPoint { cell.updateHover(scroll.frame.contains(stripPoint) && frame.contains(rowPoint)) }

        guard cell.frame != frame else { continue }

        if animates && !cell.frame.isEmpty { cell.animator().frame = frame } else { cell.frame = frame }
      }
    }

    let reveal = selectionToReveal ?? (resized ? group.selection : nil)

    if let reveal, let index = displayed.firstIndex(of: reveal), layout.viewportWidth > 0 {
      row.scrollToVisible(layout.frame(at: index, height: bounds.height))
      selectionToReveal = nil
    }
  }

  public override func updateTrackingAreas() {
    super.updateTrackingAreas()

    if let tracking { removeTrackingArea(tracking) }

    let tracking = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeInKeyWindow, .mouseEnteredAndExited], owner: self)
    addTrackingArea(tracking)
    self.tracking = tracking
  }

  public override func mouseExited(with event: NSEvent) { releaseWidths() }

  func releaseWidths() {
    guard heldLayout != nil else { return }

    heldLayout = nil
    animateLayout = true
    selectionToReveal = group.selection
    needsLayout = true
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
    let active = window?.isKeyWindow == true

    if !active { releaseWidths() }

    for cell in cells.values { cell.isWindowActive = active }
  }

  private func makeCell(_ id: String) -> TabCell {
    let cell = TabCell()
    cells[id] = cell
    row.addSubview(cell)
    cell.titleButton.onPress = { [weak self] in self?.onAction(.select(id)) }
    cell.closeButton.onPress = { [weak self, weak cell] in
      self?.requestClose(id, withPointer: cell?.closeButton.isTrackingMouse == true)
    }
    cell.onMiddleClick = { [weak self] in self?.requestClose(id, withPointer: true) }
    cell.titleButton.onKey = { [weak self] event in self?.handleKey(event, for: id) ?? false }
    cell.titleButton.menuProvider = { [weak self] in self?.menu(for: id) }
    cell.closeButton.menuProvider = cell.titleButton.menuProvider
    cell.pinButton.menuProvider = cell.titleButton.menuProvider
    cell.pinButton.onPress = { [weak self] in self?.onAction(.togglePin(id)) }
    cell.titleButton.onDrag = { [weak self, weak cell] event, start in
      guard let self, let cell else { return }

      beginReorder(id, event: event, start: start, from: cell)
    }
    return cell
  }

  private func requestClose(_ id: String, withPointer: Bool) {
    if withPointer { heldLayout = rowLayout }

    onAction(.close(id))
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

  private func beginReorder(_ id: String, event: NSEvent, start: NSPoint, from cell: TabCell) {
    guard drag == nil, let index = order.firstIndex(of: id) else { return }

    releaseWidths()
    layoutSubtreeIfNeeded()

    let grab = cell.convert(start, from: nil)
    drag = Reorder(id: id, grabOffset: grab.x, index: index)
    let pasteboard = NSPasteboardItem()
    pasteboard.setString(id, forType: Self.dragType)
    let item = NSDraggingItem(pasteboardWriter: pasteboard)
    let image = NSImage(size: cell.bounds.size)

    if let bitmap = cell.bitmapImageRepForCachingDisplay(in: cell.bounds) {
      cell.cacheDisplay(in: cell.bounds, to: bitmap)
      image.addRepresentation(bitmap)
    }

    let point = convert(event.locationInWindow, from: nil)
    item.setDraggingFrame(NSRect(origin: NSPoint(x: point.x - grab.x, y: point.y - grab.y), size: cell.bounds.size), contents: image)
    let session = beginDraggingSession(with: [item], event: event, source: self)
    session.animatesToStartingPositionsOnCancelOrFail = false
    cell.isHidden = true
  }

  private func dropIndex(_ sender: any NSDraggingInfo) -> Int? {
    guard let drag, let rowLayout else { return nil }

    let point = row.convert(sender.draggingLocation, from: nil)
    let center = point.x - drag.grabOffset + rowLayout.tabWidth / 2
    return rowLayout.index(at: center, count: order.count)
  }

  private func updateDrag(_ sender: any NSDraggingInfo) -> NSDragOperation {
    guard sender.draggingSource as? TabStrip === self, drag != nil else { return [] }

    let clip = scroll.contentView
    let point = convert(sender.draggingLocation, from: nil)
    let direction: CGFloat = point.x < scroll.frame.minX + 18 ? -1 : point.x > scroll.frame.maxX - 18 ? 1 : 0

    if direction != 0 {
      let maximum = max(0, row.bounds.width - clip.bounds.width)
      let offset = min(maximum, max(0, clip.bounds.minX + direction * 10))
      clip.scroll(to: NSPoint(x: offset, y: 0))
      scroll.reflectScrolledClipView(clip)
    }

    if let index = dropIndex(sender), drag?.index != index {
      drag?.index = index
      animateLayout = true
      needsLayout = true
    }

    return .move
  }

  public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { updateDrag(sender) }
  public override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { updateDrag(sender) }

  public override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    guard let drag, let index = order.firstIndex(of: drag.id) else { return }

    self.drag?.index = index
    animateLayout = true
    needsLayout = true
  }

  public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    guard sender.draggingSource as? TabStrip === self, let drag, let index = dropIndex(sender) else { return false }

    let otherTabs = order.filter { $0 != drag.id }
    let before = otherTabs.indices.contains(index) ? otherTabs[index] : nil
    onAction(.move(drag.id, before: before))
    return true
  }
}

extension TabStrip: NSDraggingSource {
  public func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
    context == .withinApplication ? .move : []
  }

  public func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    guard let drag else { return }

    self.drag = nil
    cells[drag.id]?.isHidden = false

    if operation == .move { onAction(.select(drag.id)) }

    animateLayout = true
    needsLayout = true
  }
}
