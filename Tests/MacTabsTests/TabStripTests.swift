import AppKit
@testable import MacTabs
import Testing

@MainActor
@Suite struct TabStripTests {
  @Test func narrowStripScrollsSelectedTabIntoView() throws {
    let strip = TabStrip()
    strip.frame = NSRect(x: 0, y: 0, width: 185, height: TabStrip.height)
    var group = TabGroup()

    for index in 1...6 { group.open(.init(id: "tab-\(index)", title: "Document \(index)")) }

    strip.render(group)
    strip.layoutSubtreeIfNeeded()

    let scroll = try #require(strip.subviews.compactMap { $0 as? NSScrollView }.first)
    let selected = try #require(strip.accessibilityTabs()?.last as? NSButton)
    let cell = try #require(selected.superview)
    #expect(scroll.documentVisibleRect.intersects(cell.frame))
    #expect(scroll.documentVisibleRect.minX > 0)
    #expect(strip.accessibilitySelectedChildren()?.count == 1)
  }

  @Test func middleClickClosesTheTabAndHoldsWidthsUntilThePointerLeaves() throws {
    let strip = TabStrip()
    strip.showsNewTab = false
    strip.frame = NSRect(x: 0, y: 0, width: 600, height: TabStrip.height)
    var group = TabGroup()
    group.open(.init(id: "first", title: "One"))
    group.open(.init(id: "middle", title: "A much longer document name"))
    group.open(.init(id: "last", title: "Three"))
    strip.onAction = { [weak strip] action in
      guard case .close(let id) = action else { return }

      group.close(id)
      strip?.render(group)
    }

    strip.render(group)
    strip.layoutSubtreeIfNeeded()
    let cells = strip.accessibilityTabs()?.compactMap { ($0 as? NSButton)?.superview } ?? []
    #expect(cells.map { $0.frame.width } == [200, 200, 200])

    let title = try #require(strip.accessibilityTabs()?[1] as? NSButton)
    let inside = NSPoint(x: 300, y: 15)
    let outside = NSPoint(x: 500, y: 15)
    let down = try mouseEvent(.otherMouseDown, at: inside)
    title.otherMouseDown(with: down)
    title.otherMouseUp(with: try mouseEvent(.otherMouseUp, at: outside))
    #expect(group.items.map(\.id) == ["first", "middle", "last"])

    title.otherMouseDown(with: down)
    title.otherMouseUp(with: try mouseEvent(.otherMouseUp, at: inside))
    strip.layoutSubtreeIfNeeded()
    #expect(group.items.map(\.id) == ["first", "last"])
    let last = try #require(cells.last)
    #expect(last.frame.minX == 200)
    #expect(last.frame.width == 200)

    strip.releaseWidths()
    strip.layoutSubtreeIfNeeded()
    #expect(last.frame.minX == 300)
    #expect(last.frame.width == 300)
  }

  private func mouseEvent(_ type: NSEvent.EventType, at location: NSPoint) throws -> NSEvent {
    let event = try #require(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    let cgEvent = try #require(event.cgEvent)
    cgEvent.setIntegerValueField(.mouseEventButtonNumber, value: Int64(CGMouseButton.center.rawValue))
    return try #require(NSEvent(cgEvent: cgEvent))
  }

  @Test func hoverRevealsControlsWithoutMovingTheTitle() {
    let cell = TabCell()
    cell.frame = NSRect(x: 0, y: 0, width: 180, height: TabStrip.height)
    cell.apply(.init(id: "file", title: "File"), selected: true, active: true)
    cell.layoutSubtreeIfNeeded()
    let titleFrame = cell.titleButton.frame
    #expect(cell.closeButton.isHidden)
    #expect(cell.pinButton.isHidden)

    cell.updateHover(true)
    cell.layoutSubtreeIfNeeded()
    #expect(!cell.closeButton.isHidden)
    #expect(!cell.pinButton.isHidden)
    #expect(cell.titleButton.frame == titleFrame)

    cell.apply(.init(id: "file", title: "File", kind: .pinned), selected: true, active: true)
    cell.updateHover(false)
    #expect(cell.closeButton.isHidden)
    #expect(!cell.pinButton.isHidden)
  }

  @Test func selectionUsesNativeGlassOverOneTrack() throws {
    let strip = TabStrip()
    strip.frame = NSRect(x: 0, y: 0, width: 480, height: TabStrip.height)
    var group = TabGroup()
    group.open(.init(id: "first", title: "First"))
    group.open(.init(id: "second", title: "Second"))
    strip.render(group)
    strip.layoutSubtreeIfNeeded()

    let track = try #require(strip.subviews.compactMap { $0 as? NSBox }.first)
    let cells = try #require(strip.accessibilityTabs()?.compactMap { ($0 as? NSButton)?.superview })
    let glass = cells.compactMap { $0.subviews.compactMap { $0 as? NSGlassEffectView }.first }
    #expect(!track.isHidden)
    #expect(track.fillColor == .systemFill)
    #expect(track.frame.minX == strip.bounds.minX)
    #expect(track.frame.height == strip.bounds.height - 2 * TabStrip.trackVerticalInset)
    #expect(glass.map(\.isHidden) == [true, false])
    #expect(glass.last?.style == .regular)

    group.select("first")
    strip.render(group)
    #expect(glass.map(\.isHidden) == [false, true])

    strip.render(TabGroup())
    strip.layoutSubtreeIfNeeded()
    #expect(track.isHidden)
  }

  @Test func inactiveTabDimsItsTitleAndIconTogether() throws {
    let cell = TabCell()
    let item = TabItem(id: "file", title: "File", symbol: "doc", kind: .pinned)
    let button = cell.titleButton

    cell.apply(item, selected: true, active: true)
    #expect(button.imageHugsTitle)
    #expect(button.image?.isTemplate == true)
    #expect(button.contentTintColor == .labelColor)

    cell.isWindowActive = false
    let selectedColor = try #require(button.attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)
    #expect(selectedColor == .tertiaryLabelColor)
    #expect(button.contentTintColor == selectedColor)

    cell.apply(item, selected: false, active: false)
    let unselectedColor = try #require(button.attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)
    #expect(unselectedColor == .quaternaryLabelColor)
    #expect(button.contentTintColor == unselectedColor)
    #expect(cell.pinButton.contentTintColor == unselectedColor)
  }

  @Test func dragCrossesSlotsAtTheMidpointBetweenTabCenters() {
    let layout = TabRowLayout(availableWidth: 600, tabCount: 3, overflowControlWidth: 28)
    #expect(layout.index(at: -10, count: 3) == 0)
    #expect(layout.index(at: 199, count: 3) == 0)
    #expect(layout.index(at: 201, count: 3) == 1)
    #expect(layout.index(at: 401, count: 3) == 2)
    #expect(layout.index(at: 700, count: 3) == 2)
  }

  @Test func previewTitleBecomesUprightAfterPromotion() throws {
    let strip = TabStrip()
    var group = TabGroup()
    group.open(.init(id: "file", title: "File", kind: .preview))
    strip.render(group)

    let button = try #require(strip.accessibilityTabs()?.first as? NSButton)
    let previewFont = try #require(button.attributedTitle.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
    #expect(previewFont.fontDescriptor.symbolicTraits.contains(.italic))

    group.promote("file")
    strip.render(group)

    let fullFont = try #require(button.attributedTitle.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
    #expect(!fullFont.fontDescriptor.symbolicTraits.contains(.italic))
  }

  @Test func closingTabsRemovesTheirViewsAndTheOverflowButton() throws {
    let strip = TabStrip()
    strip.showsNewTab = false
    strip.frame = NSRect(x: 0, y: 0, width: 180, height: TabStrip.height)
    var group = TabGroup()
    group.open(.init(id: "first", title: "First"))
    group.open(.init(id: "preview", title: "Preview", kind: .preview))

    strip.render(group)
    strip.layoutSubtreeIfNeeded()

    let scroll = try #require(strip.subviews.compactMap { $0 as? NSScrollView }.first)
    #expect(scroll.frame.width < strip.frame.width)

    group.close("preview")
    strip.render(group)
    strip.layoutSubtreeIfNeeded()
    #expect(scroll.frame.width == strip.frame.width)
    #expect(strip.accessibilityTabs()?.count == 1)
  }
}
