import AppKit

/// A tab being dragged: it first slides along the row, then floats as a drag image once the pointer leaves the strip. Over another
/// strip it opens a slot there too, with `source` set to the strip it came from.
struct Reorder {
  let id: String
  let grab: NSPoint
  var index: Int?
  var slideX: CGFloat?
  weak var source: TabStrip?
  var isTornOff = false
  /// Another strip took the tab, so the strip it came from releases it when the drag ends.
  var adopted = false
}

extension TabStrip {
  static let dragType = NSPasteboard.PasteboardType("org.tabkit.reorder")

  private static let tearOffDistance: CGFloat = 7

  func beginReorder(of cell: TabCell, grabbedAt start: NSPoint, with event: NSEvent) {
    guard reorder == nil, let window else { return }

    releaseWidths()

    if group.selection != cell.id { onAction(.select(cell.id)) }

    layoutSubtreeIfNeeded()
    guard cells[cell.id] === cell else { return }

    reorder = Reorder(id: cell.id, grab: cell.convert(start, from: nil))
    cell.layer?.zPosition = 1
    NSEvent.startPeriodicEvents(afterDelay: 0.05, withPeriod: 0.05)

    defer {
      cell.layer?.zPosition = 0
      NSEvent.stopPeriodicEvents()
    }

    var pointer = event.locationInWindow
    slide(to: pointer)

    while let next = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged, .periodic]) {
      if next.type != .periodic { pointer = next.locationInWindow }

      if next.type == .leftMouseUp { return endSlide() }

      let reach = bounds.insetBy(dx: -Self.tearOffDistance, dy: resolvedStyle.trackInset - Self.tearOffDistance)

      if next.type == .leftMouseDragged, allowsTearOff, !reach.contains(convert(pointer, from: nil)) { return tearOff(cell, with: next) }

      slide(to: pointer)
    }
  }

  private func slide(to pointer: NSPoint) {
    guard let reorder, let rowLayout else { return }

    scrollTowardEdge(near: convert(pointer, from: nil))
    let width = cells[reorder.id]?.frame.width ?? rowLayout.tabWidth
    let slideX = min(max(0, row.convert(pointer, from: nil).x - reorder.grab.x), rowLayout.documentWidth - width)
    let index = slot(rowLayout.slot(forTabAt: slideX, width: width, count: group.items.count), forTab: reorder.id, count: group.items.count)

    if index != reorder.index { animatesNextLayout = true }

    self.reorder?.index = index
    self.reorder?.slideX = slideX
    needsLayout = true
  }

  private func endSlide() {
    guard let reorder else { return }

    self.reorder = nil
    animatesNextLayout = true
    needsLayout = true

    if let index = reorder.index, group.items.firstIndex(where: { $0.id == reorder.id }) != index { onAction(.move(reorder.id, to: index)) }
  }

  private func tearOff(_ cell: TabCell, with event: NSEvent) {
    guard let reorder else { return }

    // The capsule stays centered where the tab's center would be, so its icon and title do not jump.
    let image = cell.dragImage()
    let point = convert(event.locationInWindow, from: nil)
    let center = NSPoint(x: point.x - reorder.grab.x + cell.bounds.midX, y: point.y - reorder.grab.y + cell.bounds.midY)
    let pasteboard = NSPasteboardItem()
    pasteboard.setString(cell.id, forType: Self.dragType)
    let item = NSDraggingItem(pasteboardWriter: pasteboard)
    item.setDraggingFrame(NSRect(x: center.x - image.size.width / 2, y: center.y - image.size.height / 2, width: image.size.width, height: image.size.height), contents: image)

    self.reorder?.index = nil
    self.reorder?.slideX = nil
    self.reorder?.isTornOff = true
    cell.isHidden = true
    animatesNextLayout = true
    needsLayout = true

    // The system's slide back holds up the end of the session for seconds when the drop lands outside the app, so a cancelled tab fades back in instead.
    beginDraggingSession(with: [item], event: event, source: self).animatesToStartingPositionsOnCancelOrFail = false
  }

  private func scrollTowardEdge(near point: NSPoint) {
    var step: CGFloat = 0

    if point.x < scroll.frame.minX + 18 { step = -10 }
    if point.x > scroll.frame.maxX - 18 { step = 10 }

    guard step != 0 else { return }

    let clip = scroll.contentView
    let maximum = max(0, row.bounds.width - clip.bounds.width)
    clip.scroll(to: NSPoint(x: min(maximum, max(0, clip.bounds.minX + step)), y: 0))
    scroll.reflectScrolledClipView(clip)
  }

  private func updateDrag(_ sender: any NSDraggingInfo) -> NSDragOperation {
    guard let source = sender.draggingSource as? TabStrip, let dragged = source.reorder, let rowLayout else { return [] }

    if source !== self, reorder == nil { reorder = Reorder(id: dragged.id, grab: dragged.grab, source: source) }

    guard let reorder, reorder.id == dragged.id else { return [] }

    scrollTowardEdge(near: convert(sender.draggingLocation, from: nil))
    let arrives = reorder.source != nil && !group.items.contains { $0.id == reorder.id }
    let count = group.items.count + (arrives ? 1 : 0)
    var displayed = group.items.map(\.id).filter { $0 != reorder.id }
    displayed.insert(reorder.id, at: min(reorder.index ?? displayed.count, displayed.count))
    let compactCount = compactCount(in: displayed)
    let slots = makeLayout(availableWidth: rowLayout.availableWidth, tabCount: count, compactCount: compactCount, selectedIsCompact: displayed.prefix(compactCount).contains { $0 == shownSelection })
    let width = self.compactCount(in: [reorder.id]) > 0 ? slots.compactWidth : slots.tabWidth
    let index = slot(slots.slot(forTabAt: row.convert(sender.draggingLocation, from: nil).x - reorder.grab.x, width: width, count: count), forTab: reorder.id, count: count)

    if reorder.index != index {
      self.reorder?.index = index
      animatesNextLayout = true
      needsLayout = true
    }

    return .move
  }

  public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { updateDrag(sender) }

  public override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { updateDrag(sender) }

  public override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    guard let reorder else { return }

    if reorder.source == nil { self.reorder?.index = nil } else { self.reorder = nil }

    animatesNextLayout = true
    needsLayout = true
  }

  public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    guard let reorder, let index = reorder.index else { return false }

    guard let source = reorder.source else {
      guard sender.draggingSource as? TabStrip === self else { return false }

      onAction(.move(reorder.id, to: index))
      return true
    }

    self.reorder = nil
    needsLayout = true
    guard sender.draggingSource as? TabStrip === source, let item = source.group.items.first(where: { $0.id == reorder.id }) else { return false }

    source.reorder?.adopted = true
    onAction(.adopt(item, at: index))
    return true
  }
}

extension TabStrip: NSDraggingSource {
  public func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
    context == .withinApplication ? .move : []
  }

  public func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    guard let reorder else { return }

    self.reorder = nil
    animatesNextLayout = true
    needsLayout = true
    let detaches = operation.isEmpty && NSApp.window(withWindowNumber: NSWindow.windowNumber(at: screenPoint, belowWindowWithWindowNumber: 0)) == nil

    if let cell = cells[reorder.id] {
      // An empty frame makes the next layout place the tab in its slot without animating it from where it was torn off.
      cell.frame = .zero
      cell.isHidden = false

      if operation.isEmpty && !detaches {
        cell.alphaValue = 0

        NSAnimationContext.runAnimationGroup { context in
          context.duration = 0.16
          cell.animator().alphaValue = 1
        }
      }
    }

    if reorder.adopted { return onAction(.release(reorder.id)) }
    if detaches { onAction(.detach(reorder.id, at: screenPoint)) }
  }
}
