import AppKit

/// A tab being dragged: it first slides along the row, then floats as a drag image once the pointer leaves the strip.
struct Reorder {
  let id: String
  let grabOffset: CGFloat
  var index: Int?
  var slideX: CGFloat?
}

extension TabStrip {
  static let dragType = NSPasteboard.PasteboardType("org.mactabs.reorder")

  private static let tearOffDistance: CGFloat = 12

  func beginReorder(of cell: TabCell, grabbedAt start: NSPoint, with event: NSEvent) {
    guard reorder == nil, let window else { return }

    releaseWidths()

    if group.selection != cell.id { onAction(.select(cell.id)) }

    layoutSubtreeIfNeeded()
    guard cells[cell.id] === cell else { return }

    reorder = Reorder(id: cell.id, grabOffset: cell.convert(start, from: nil).x)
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

      let pointerY = convert(pointer, from: nil).y

      if next.type == .leftMouseUp { return endSlide() }
      if next.type == .leftMouseDragged, pointerY < -Self.tearOffDistance || pointerY > bounds.height + Self.tearOffDistance { return tearOff(cell, with: next) }

      slide(to: pointer)
    }
  }

  private func slide(to pointer: NSPoint) {
    guard let reorder, let rowLayout else { return }

    scrollTowardEdge(near: convert(pointer, from: nil))
    let limit = rowLayout.documentWidth - rowLayout.tabWidth
    let slideX = min(max(0, row.convert(pointer, from: nil).x - reorder.grabOffset), limit)
    let index = rowLayout.index(at: slideX + rowLayout.tabWidth / 2, count: group.items.count)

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
    reorder?.index = nil
    reorder?.slideX = nil
    cell.isHidden = true
    animatesNextLayout = true
    needsLayout = true

    let pasteboard = NSPasteboardItem()
    pasteboard.setString(cell.id, forType: Self.dragType)
    let item = NSDraggingItem(pasteboardWriter: pasteboard)
    let image = cell.dragImage()
    let point = convert(event.locationInWindow, from: nil)
    item.setDraggingFrame(NSRect(x: point.x - image.size.width / 2, y: point.y - image.size.height / 2, width: image.size.width, height: image.size.height), contents: image)
    let session = beginDraggingSession(with: [item], event: event, source: self)
    session.animatesToStartingPositionsOnCancelOrFail = false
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
    guard sender.draggingSource as? TabStrip === self, reorder != nil, let rowLayout else { return [] }

    scrollTowardEdge(near: convert(sender.draggingLocation, from: nil))
    let index = rowLayout.index(at: row.convert(sender.draggingLocation, from: nil).x, count: group.items.count)

    if reorder?.index != index {
      reorder?.index = index
      animatesNextLayout = true
      needsLayout = true
    }

    return .move
  }

  public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { updateDrag(sender) }

  public override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { updateDrag(sender) }

  public override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    guard reorder != nil else { return }

    reorder?.index = nil
    animatesNextLayout = true
    needsLayout = true
  }

  public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    guard sender.draggingSource as? TabStrip === self, let reorder, let index = reorder.index else { return false }

    onAction(.move(reorder.id, to: index))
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
    // An empty frame makes the next layout place the tab in its slot without animating it from where it was torn off.
    cells[reorder.id]?.frame = .zero
    cells[reorder.id]?.isHidden = false
    animatesNextLayout = true
    needsLayout = true
  }
}
