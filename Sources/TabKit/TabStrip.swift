import AppKit
import QuartzCore

public final class TabStrip: NSView {
  public static let height: CGFloat = 30
  static let buttonWidth: CGFloat = 28

  public var onAction: (TabAction) -> Void = { _ in }
  public var onNewTab: () -> Void = {}
  /// Items the host adds to the end of a tab's context menu, built fresh for each menu.
  public var menuItems: (String) -> [NSMenuItem] = { _ in [] }
  /// Called on each of the strip's own context menu items with its action, so the host can show its menu bar shortcut on it.
  public var prepareMenuItem: (NSMenuItem, TabAction) -> Void = { _, _ in }
  /// The close buttons' tooltip, such as one with the host's Close Tab shortcut; nil keeps the plain label.
  public var closeToolTip: String? { didSet { cells.values.forEach { $0.closeButton.toolTip = closeToolTip ?? String(localized: .tabClose) } } }
  public var showsNewTab = true { didSet { needsLayout = true } }
  /// The tabs' titles and the address field, larger in a toolbar to match its controls.
  public var titleFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize) {
    didSet {
      field.font = titleFont
      for cell in cells.values { cell.updateAppearance() }
    }
  }
  /// Blurs what's behind the track, for a strip over content, such as one in a toolbar that content scrolls under. Only the
  /// selected tab is glass.
  public var blursBehindTrack = false { didSet { needsLayout = true } }
  /// Whether a tab dragged off the strip floats free, to drop on another strip or outside the app's windows. When false, a dragged
  /// tab only slides along its own row.
  public var allowsTearOff = true
  /// Clicking a selected tab that has a `fieldText` covers the tab with a field holding it, like a browser's address field. Return
  /// reports `.submit`.
  public var editsSelectedTab = false {
    didSet {
      if !editsSelectedTab { endEditing() }

      for cell in cells.values { cell.updateAppearance() }
    }
  }
  /// Called with the field's text as the user types, and with nil once editing ends.
  public var onFieldChange: (String?) -> Void = { _ in }
  /// The address field, for a host's `suggestionsDelegate`.
  public var fieldView: NSTextField { field }
  /// Shown in the empty field, and its accessibility label.
  public var fieldPlaceholder = "" {
    didSet {
      field.placeholderString = fieldPlaceholder
      field.setAccessibilityLabel(fieldPlaceholder)
    }
  }
  /// Sizes the tabs to the window and centers them on `centeringView` as far as the strip allows, like Safari's compact tabs,
  /// instead of stretching them across the strip. A lone tab has no track.
  public var centersTabs = false { didSet { needsLayout = true } }
  /// The view centered tabs center on and size to, such as the panel the strip's toolbar item sits over. Nil uses the window.
  public weak var centeringView: NSView? { didSet { needsLayout = true } }
  /// With `centersTabs`, the selected tab is at least this wide while the strip has room, like Safari's address field.
  public var selectedTabMinimumWidth: CGFloat = 280 { didSet { needsLayout = true } }
  /// Never less than the room the close button, the pin and one tab button need. Centered tabs ignore it and have a minimum of their own.
  public var minimumTabWidth: CGFloat = 150 {
    didSet {
      minimumTabWidth = max(TabCell.minimumWidth, minimumTabWidth)
      guard minimumTabWidth != oldValue else { return }

      heldLayout = nil
      revealsSelection = true
      needsLayout = true
    }
  }

  public var group = TabGroup() {
    didSet {
      group.pinnedTabsLead = resolvedStyle.pinLayout != .inPlace

      if group != oldValue { groupChanged(from: oldValue) }
    }
  }

  /// Overrides the default style; nil goes back to it.
  package var style: TabStyle? {
    didSet {
      guard style != oldValue else { return }

      group.pinnedTabsLead = resolvedStyle.pinLayout != .inPlace

      // A tab the style turns into an icon has no room for the field.
      if let editingID, compactCount(in: [editingID]) > 0 { endEditing() }

      heldLayout = nil
      revealsSelection = true
      invalidateIntrinsicContentSize()
      needsLayout = true

      for cell in cells.values { cell.updateAppearance() }
    }
  }

  package var resolvedStyle: TabStyle { style ?? TabStyle() }

  let scroll = NSScrollView()
  let row = TabRow()
  let overflow = StripButton(symbol: "chevron.down", label: String(localized: .stripShowAllTabs))
  var cells: [String: TabCell] = [:]
  var rowLayout: TabRowLayout?
  var animatesNextLayout = false
  var reorder: Reorder?
  let field = TabField()
  var editingID: String?

  private let track = NSBox()
  private let trackBlur = NSVisualEffectView()
  private let add = StripButton(symbol: "plus", label: String(localized: .stripNewTab))
  private var heldLayout: TabRowLayout?
  private var revealsSelection = false
  private var tracking: NSTrackingArea?
  private var menuMonitor: Any?

  public init() {
    super.init(frame: .zero)
    setAccessibilityElement(true)
    setAccessibilityRole(.tabGroup)
    setAccessibilityLabel(String(localized: .stripLabel))

    track.boxType = .custom
    track.borderWidth = 0
    track.isHidden = true
    track.setAccessibilityElement(false)
    trackBlur.blendingMode = .withinWindow
    trackBlur.material = .headerView
    trackBlur.state = .active
    trackBlur.wantsLayer = true
    trackBlur.layer?.masksToBounds = true
    trackBlur.setAccessibilityElement(false)
    addSubview(trackBlur)
    addSubview(track)

    scroll.drawsBackground = false
    scroll.borderType = .noBorder
    scroll.horizontalScrollElasticity = .none
    scroll.documentView = row
    addSubview(scroll)

    row.wantsLayer = true

    addSubview(overflow)
    field.isHidden = true
    field.font = titleFont
    field.onEnd = { [weak self] in self?.finishEditing(submitting: $0) }
    field.onChange = { [weak self] in self?.onFieldChange($0) }
    row.addSubview(field)
    addSubview(add)
    add.target = self
    add.action = #selector(newTabPressed)
    overflow.target = self
    overflow.action = #selector(showOverflow)
    registerForDraggedTypes([Self.dragType])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  public override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: resolvedStyle.height) }

  // In a toolbar, a press on the strip would otherwise move the window instead of reaching the tab.
  public nonisolated override var mouseDownCanMoveWindow: Bool { false }

  /// A press beside the tabs moves the window, and a double-click there does what a title bar's does.
  public override func mouseDown(with event: NSEvent) {
    guard let window else { return }
    guard event.clickCount == 2 else { return window.performDrag(with: event) }

    switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
    case "Minimize": window.miniaturize(nil)
    case "None": break
    default: window.zoom(nil)
    }
  }

  private func groupChanged(from old: TabGroup) {
    let selectionChanged = old.selection != group.selection
    let hadFocus = (window?.firstResponder as? NSView)?.isDescendant(of: row) == true
    let order = group.items.map(\.id)
    let oldOrder = old.items.map(\.id)

    if let editingID, selectionChanged || !order.contains(editingID) || compactCount(in: [editingID]) > 0 { endEditing() }

    for removed in Set(oldOrder).subtracting(order) { cells.removeValue(forKey: removed)?.removeFromSuperview() }

    for item in group.items {
      if cells[item.id] == nil {
        let cell = TabCell(id: item.id, strip: self)
        cells[item.id] = cell
        row.addSubview(cell)
      }

      cells[item.id]?.apply(item, selected: shownSelection == item.id, active: window?.isKeyWindow == true)
    }

    if order.count > oldOrder.count { heldLayout = nil }
    // Pinning can move the selected tab to the front of the row.
    if group.pinnedTabsLead, !selectionChanged, old.selected?.isPinned != group.selected?.isPinned { revealsSelection = true }
    if order != oldOrder { animatesNextLayout = !oldOrder.isEmpty }

    if selectionChanged {
      if heldLayout == nil { revealsSelection = true }
      if hadFocus, let id = group.selection { window?.makeFirstResponder(cells[id]) }
    }

    let tabs = order.compactMap { cells[$0] }
    setAccessibilityTabs(tabs)
    setAccessibilitySelectedChildren(tabs.filter { $0.isAccessibilitySelected() })

    if selectionChanged, window != nil { NSAccessibility.post(element: self, notification: .selectedChildrenChanged) }

    needsLayout = true
  }

  public override func layout() {
    super.layout()

    let addWidth = showsNewTab ? min(bounds.width, Self.buttonWidth) : 0
    let available = max(0, bounds.width - addWidth)
    let resized = rowLayout?.availableWidth != available

    if resized { heldLayout = nil }

    var tabCount = group.items.count

    if let reorder {
      let isMember = group.items.contains { $0.id == reorder.id }

      if isMember && reorder.index == nil { tabCount -= 1 }
      if !isMember && reorder.index != nil { tabCount += 1 }
    }

    // A lifted tab leaves its slot: the slot stays open at the drop index, or the other tabs refit while the tab floats outside the strip.
    var displayed = group.items.map(\.id)
    var selection = shownSelection

    for (id, cell) in cells { cell.selected = id == selection }

    if let reorder {
      displayed.removeAll { $0 == reorder.id }

      if let index = reorder.index { displayed.insert(reorder.id, at: min(index, displayed.count)) }
    }

    let compactCount = compactCount(in: displayed)

    // Held widths no longer fit once a tab turns into an icon.
    if heldLayout?.compactCount != compactCount { heldLayout = nil }

    let selectedIndex = displayed.firstIndex { $0 == selection }
    var layout = heldLayout ?? makeLayout(availableWidth: available, tabCount: tabCount, compactCount: compactCount, selectedIsCompact: selectedIndex.map { $0 < compactCount } ?? false)
    layout.selectedIndex = selectedIndex
    rowLayout = layout

    if selection == reorder?.id { selection = nil }

    scroll.frame = NSRect(x: layout.viewportX, y: 0, width: layout.viewportWidth, height: bounds.height)
    track.frame = scroll.frame.insetBy(dx: 0, dy: resolvedStyle.trackInset)
    track.cornerRadius = track.frame.height / 2
    track.isHidden = group.items.isEmpty || layout.hasLoneTab
    trackBlur.frame = track.frame
    trackBlur.layer?.cornerRadius = track.cornerRadius
    trackBlur.isHidden = track.isHidden || !blursBehindTrack
    row.frame = NSRect(x: 0, y: 0, width: layout.documentWidth, height: bounds.height)
    overflow.frame = NSRect(x: scroll.frame.maxX, y: 0, width: layout.overflowWidth, height: bounds.height)
    add.frame = NSRect(x: overflow.frame.maxX, y: 0, width: addWidth, height: bounds.height)
    add.isHidden = !showsNewTab
    overflow.isHidden = layout.overflowWidth == 0
    field.isHidden = editingID == nil

    let animates = animatesNextLayout && !resized && window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    animatesNextLayout = false

    NSAnimationContext.runAnimationGroup { context in
      context.duration = animates ? 0.16 : 0
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)

      for (index, id) in displayed.enumerated() {
        guard let cell = cells[id] else { continue }

        let previous = index > 0 ? displayed[index - 1] : nil
        cell.showsLeadingDivider = previous != nil && id != reorder?.id && id != selection && previous != selection
        var frame = layout.frame(at: index, height: bounds.height)

        if id == reorder?.id, let slideX = reorder?.slideX {
          frame.origin.x = slideX
          cell.frame = frame
          continue
        }

        // The field sits over the edited tab, in place of its selection glass.
        if id == editingID {
          let fieldFrame = resolvedStyle.selectionFrame(in: frame)

          if animates { field.animator().frame = fieldFrame } else { field.frame = fieldFrame }
        }

        guard cell.frame != frame else { continue }

        if animates && !cell.frame.isEmpty { cell.animator().frame = frame } else { cell.frame = frame }
      }
    }

    updateHover()

    if revealsSelection || resized, let index = displayed.firstIndex(where: { $0 == group.selection }), layout.viewportWidth > 0 {
      row.scrollToVisible(layout.frame(at: index, height: bounds.height))
      revealsSelection = false
    }
  }

  /// Any tab by id, including one being dragged in from another strip.
  func item(for id: String) -> TabItem? {
    group.items.first { $0.id == id } ?? reorder?.source?.group.items.first { $0.id == id }
  }

  /// How many tabs at the start of the row are pinned and drawn as icons.
  func compactCount(in displayed: [String]) -> Int {
    guard resolvedStyle.pinLayout == .leadingCompact else { return 0 }

    return displayed.prefix { item(for: $0)?.isPinned == true }.count
  }

  /// Keeps a dragged tab among the pinned tabs, or after them, when pinned tabs come first.
  func slot(_ index: Int, forTab id: String, count: Int) -> Int {
    guard resolvedStyle.pinLayout != .inPlace, let dragged = item(for: id) else { return index }

    let others = group.items.filter { $0.id != id && $0.isPinned }.count
    return dragged.isPinned ? min(index, others) : min(max(index, others), max(0, count - 1))
  }

  func makeLayout(availableWidth: CGFloat, tabCount: Int, compactCount: Int = 0, selectedIsCompact: Bool = false) -> TabRowLayout {
    var centered: CenteredTabs?

    if centersTabs, let window {
      var reference = NSRect(x: 0, y: 0, width: window.frame.width, height: 0)

      if let centeringView, centeringView.window === window { reference = centeringView.convert(centeringView.bounds, to: nil) }

      // Safari's compact tabs, measured on macOS 27.2: each is a quarter of the window less about 15pt. Short of room, the
      // selected tab is a third of the window less 149pt, never under 128pt. The style's minimum holds for all of them.
      let center = convert(NSPoint(x: reference.midX, y: 0), from: nil).x
      let minimumWidth = resolvedStyle.centeredMinimumWidth
      let crowdedSelectedWidth = max(minimumWidth, min(selectedTabMinimumWidth, max(128, reference.width / 3 - 149)))
      centered = CenteredTabs(tabWidth: max(minimumWidth, reference.width / 4 - 15.33), selectedMinimumWidth: selectedTabMinimumWidth, crowdedSelectedWidth: crowdedSelectedWidth, center: center)
    }

    return TabRowLayout(availableWidth: availableWidth, tabCount: tabCount, minimumTabWidth: centered == nil ? minimumTabWidth : resolvedStyle.centeredMinimumWidth, overflowControlWidth: Self.buttonWidth, centered: centered, compactCount: compactCount, compactWidth: resolvedStyle.pinnedCompactWidth, selectedIsCompact: selectedIsCompact)
  }

  public override func updateTrackingAreas() {
    super.updateTrackingAreas()

    if let tracking { removeTrackingArea(tracking) }

    let tracking = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeInKeyWindow, .mouseEnteredAndExited, .mouseMoved], owner: self)
    addTrackingArea(tracking)
    self.tracking = tracking
  }

  public override func mouseEntered(with event: NSEvent) { updateHover() }

  public override func mouseMoved(with event: NSEvent) { updateHover() }

  public override func mouseExited(with event: NSEvent) {
    releaseWidths()
    updateHover()
  }

  /// While a torn-off tab floats, the tab `close` would select looks selected, but the group keeps its selection until the drop.
  var shownSelection: String? {
    guard let reorder, reorder.isTornOff, group.selection == reorder.id else { return group.selection }

    var remaining = group
    remaining.close(reorder.id)
    return remaining.selection
  }

  func updateHover() {
    guard let window, let rowLayout else { return }

    let pointer = window.mouseLocationOutsideOfEventStream
    let x = row.convert(pointer, from: nil).x
    let index = rowLayout.index(at: x, count: group.items.count)
    var hovered: String?

    if reorder == nil, scroll.frame.contains(convert(pointer, from: nil)), rowLayout.frame(at: index, height: bounds.height).contains(NSPoint(x: x, y: 0)), group.items.indices.contains(index) { hovered = group.items[index].id }

    for (id, cell) in cells { cell.isHovered = id == hovered }
  }

  func requestClose(_ id: String, withPointer: Bool) {
    // Xcode keeps the widths until the pointer leaves, so the next close button lands under it. Centered tabs refit at once.
    if withPointer && !centersTabs && rowLayout?.compactCount == 0 { heldLayout = rowLayout }

    onAction(.close(id))
  }

  func releaseWidths() {
    guard heldLayout != nil else { return }

    heldLayout = nil
    animatesNextLayout = true
    revealsSelection = true
    needsLayout = true
  }

  public override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateTrackColor()
  }

  // Xcode's track is lighter than systemFill in Light mode but not in Dark. A view added under an unchanged appearance gets no
  // appearance change, so moving to a window sets the color too.
  private func updateTrackColor() {
    track.fillColor = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .systemFill : .secondarySystemFill
  }

  public override func viewWillMove(toWindow newWindow: NSWindow?) {
    super.viewWillMove(toWindow: newWindow)

    if let menuMonitor { NSEvent.removeMonitor(menuMonitor) }

    menuMonitor = nil
    guard let window else { return }

    for notification in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didResizeNotification] {
      NotificationCenter.default.removeObserver(self, name: notification, object: window)
    }
  }

  public override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    updateTrackColor()
    updateActivity()
    guard let window else { return }

    for notification in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      NotificationCenter.default.addObserver(self, selector: #selector(updateActivity), name: notification, object: window)
    }

    // Centered tabs size to the window, which can change without the strip changing size.
    NotificationCenter.default.addObserver(self, selector: #selector(windowDidResize), name: NSWindow.didResizeNotification, object: window)

    // A toolbar takes a right-click on its items for its own menu before the tab sees it.
    menuMonitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
      guard let self, event.window === window, event.type == .rightMouseDown || event.modifierFlags.contains(.control) else { return event }

      var hit = window.contentView?.superview?.hitTest(event.locationInWindow)

      while let view = hit, !(view is TabCell) { hit = view.superview }

      guard let cell = hit as? TabCell, cell.isDescendant(of: self), let menu = contextMenu(for: cell.id) else { return event }

      NSMenu.popUpContextMenu(menu, with: event, for: cell)
      return nil
    }
  }

  @objc private func updateActivity() {
    let active = window?.isKeyWindow == true

    if !active { releaseWidths() }

    for cell in cells.values { cell.isWindowActive = active }

    if active, let selected = group.selected, selected.hasActivity { onAction(.select(selected.id)) }
  }

  @objc private func windowDidResize() {
    if centersTabs { needsLayout = true }
  }

  @objc private func newTabPressed() { onNewTab() }
}

final class TabRow: NSView {
  nonisolated override var mouseDownCanMoveWindow: Bool { false }
}
