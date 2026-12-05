import AppKit
@testable import MacTabs
import Testing

@MainActor
@Suite struct TabStripTests {
  private func makeStrip(width: CGFloat, tabs ids: [String], showsNewTab: Bool = false) -> TabStrip {
    let strip = TabStrip()
    strip.showsNewTab = showsNewTab
    strip.frame = NSRect(x: 0, y: 0, width: width, height: TabStrip.height)
    strip.onAction = { [weak strip] in strip?.group.apply($0) }

    for id in ids { strip.group.open(.init(id: id, title: id, icon: .symbol("doc"))) }

    strip.layoutSubtreeIfNeeded()
    return strip
  }

  private func frames(_ strip: TabStrip) -> [CGFloat] {
    strip.layoutSubtreeIfNeeded()
    return strip.group.items.compactMap { strip.cells[$0.id]?.frame.minX }
  }

  @Test func narrowStripScrollsTheSelectedTabIntoView() throws {
    let strip = makeStrip(width: 185, tabs: (1...6).map { "tab-\($0)" }, showsNewTab: true)
    let cell = try #require(strip.cells["tab-6"])
    #expect(cell.frame.width == TabRowLayout.minimumTabWidth)
    #expect(strip.scroll.documentVisibleRect.intersects(cell.frame))
    #expect(strip.scroll.documentVisibleRect.minX > 0)
    #expect(!strip.overflow.isHidden)
  }

  @Test func closingTabsRemovesTheirCellsAndTheOverflowButton() {
    let strip = makeStrip(width: TabRowLayout.minimumTabWidth, tabs: ["first", "second"])
    #expect(!strip.overflow.isHidden)

    strip.group.close("second")
    strip.layoutSubtreeIfNeeded()
    #expect(strip.overflow.isHidden)
    #expect(strip.scroll.frame.width == strip.frame.width)
    #expect(strip.cells.keys.sorted() == ["first"])
    #expect(strip.accessibilityTabs()?.count == 1)
  }

  @Test func closingWithThePointerHoldsWidthsUntilThePointerLeaves() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "middle", "last"])
    let last = try #require(strip.cells["last"])
    #expect(frames(strip) == [0, 200, 400])

    strip.requestClose("middle", withPointer: true)
    #expect(strip.group.items.map(\.id) == ["first", "last"])
    #expect(frames(strip) == [0, 200])
    #expect(last.frame.width == 200)

    strip.releaseWidths()
    #expect(frames(strip) == [0, 300])
    #expect(last.frame.width == 300)
  }

  @Test func closingWithoutThePointerResizesAtOnce() {
    let strip = makeStrip(width: 600, tabs: ["first", "middle", "last"])
    strip.requestClose("middle", withPointer: false)
    #expect(frames(strip) == [0, 300])
  }

  @Test func onlyAMiddleClickThatEndsOnTheTabClosesIt() throws {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 600, height: TabStrip.height), styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let strip = makeStrip(width: 600, tabs: ["first", "middle", "last"])
    window.contentView = strip
    strip.layoutSubtreeIfNeeded()

    func click(button: Int, downAt down: CGFloat, upAt up: CGFloat) throws {
      let target = try #require(strip.hitTest(NSPoint(x: down, y: 15)))

      for (type, position) in [(NSEvent.EventType.otherMouseDown, down), (.otherMouseUp, up)] {
        let event = try #require(NSEvent.mouseEvent(with: type, location: NSPoint(x: position, y: 15), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        let cgEvent = try #require(event.cgEvent)
        cgEvent.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button))
        let converted = try #require(NSEvent(cgEvent: cgEvent))

        if type == .otherMouseDown { target.otherMouseDown(with: converted) } else { target.otherMouseUp(with: converted) }
      }
    }

    try click(button: 3, downAt: 300, upAt: 300)
    try click(button: 2, downAt: 300, upAt: 500)
    #expect(strip.group.items.map(\.id) == ["first", "middle", "last"])

    try click(button: 2, downAt: 300, upAt: 300)
    #expect(strip.group.items.map(\.id) == ["first", "last"])
  }

  @Test func hoverRevealsCloseAndPinWithoutMovingTheTitle() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    let cell = try #require(strip.cells["first"])
    cell.isWindowActive = true
    cell.layoutSubtreeIfNeeded()
    let title = cell.titleLabel.frame
    #expect(cell.closeButton.isHidden)
    #expect(cell.pinButton.isHidden)

    cell.isHovered = true
    cell.layoutSubtreeIfNeeded()
    #expect(!cell.closeButton.isHidden)
    #expect(!cell.pinButton.isHidden)
    #expect(cell.titleLabel.frame == title)
    #expect(cell.closeButton.frame.maxX <= cell.convert(title, from: cell.titleLabel.superview).minX)
    #expect(cell.pinButton.frame.minX >= cell.convert(title, from: cell.titleLabel.superview).maxX)

    cell.isWindowActive = false
    #expect(cell.closeButton.isHidden)
  }

  @Test func aPinnedTabShowsItsPinWithoutHover() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    strip.group.setPinned(true, for: "first")
    let cell = try #require(strip.cells["first"])
    #expect(!cell.pinButton.isHidden)
    #expect(cell.closeButton.isHidden)
  }

  @Test func keyboardFocusRevealsTheControls() throws {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 600, height: TabStrip.height), styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    window.contentView = strip
    let cell = try #require(strip.cells["first"])
    cell.isWindowActive = true
    #expect(cell.closeButton.isHidden)

    #expect(window.makeFirstResponder(cell))
    #expect(!cell.closeButton.isHidden)

    #expect(window.makeFirstResponder(cell.pinButton))
    #expect(!cell.closeButton.isHidden)

    #expect(window.makeFirstResponder(nil))
    #expect(cell.closeButton.isHidden)
  }

  @Test func arrowKeysSelectTheNeighborAndStopAtTheEnds() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second", "third"])

    func press(_ key: Int, on id: String) throws -> Bool {
      let characters = String(try #require(UnicodeScalar(key)))
      let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.numericPad, .function], timestamp: 0, windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0))
      return strip.handleKey(event, for: id)
    }

    #expect(try press(NSLeftArrowFunctionKey, on: "third"))
    #expect(strip.group.selection == "second")

    #expect(try press(NSHomeFunctionKey, on: "second"))
    #expect(strip.group.selection == "first")

    #expect(try press(NSLeftArrowFunctionKey, on: "first"))
    #expect(strip.group.selection == "first")

    #expect(try press(NSEndFunctionKey, on: "first"))
    #expect(strip.group.selection == "third")
    #expect(try !press(NSUpArrowFunctionKey, on: "third"))
  }

  @Test func contextMenuOffersWhatAppliesToTheTab() {
    let strip = makeStrip(width: 800, tabs: ["first", "second"])
    strip.group.open(.init(id: "preview", title: "Preview"), preview: true)

    func actions(_ id: String) -> [TabAction] {
      strip.contextMenu(for: id)?.items.compactMap { $0.representedObject as? TabAction } ?? []
    }

    #expect(actions("first") == [.togglePin("first"), .move("first", to: 1), .close("first"), .closeOthers("first")])
    #expect(actions("second") == [.togglePin("second"), .move("second", to: 0), .move("second", to: 2), .close("second"), .closeOthers("second")])
    #expect(actions("preview") == [.promote("preview"), .togglePin("preview"), .move("preview", to: 1), .close("preview"), .closeOthers("preview")])
    #expect(strip.contextMenu(for: "missing") == nil)
  }

  @Test func dividersSeparateTabsExceptBesideTheSelection() {
    let strip = makeStrip(width: 800, tabs: ["first", "second", "third", "fourth"])
    strip.group.select("second")
    strip.layoutSubtreeIfNeeded()
    #expect(strip.group.items.map { strip.cells[$0.id]?.showsLeadingDivider } == [false, false, false, true])
  }

  @Test func aPreviewTitleIsItalicUntilPromoted() throws {
    let strip = makeStrip(width: 600, tabs: [])
    strip.group.open(.init(id: "file", title: "File"), preview: true)
    let cell = try #require(strip.cells["file"])
    #expect(cell.titleLabel.font?.fontDescriptor.symbolicTraits.contains(.italic) == true)

    strip.group.promote("file")
    #expect(cell.titleLabel.font?.fontDescriptor.symbolicTraits.contains(.italic) == false)
  }

  @Test func anInactiveWindowDimsTitleAndIconTogether() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    let cell = try #require(strip.cells["second"])
    cell.isWindowActive = true
    #expect(cell.titleLabel.textColor == .labelColor)
    #expect(cell.titleIcon.contentTintColor == .labelColor)

    cell.isWindowActive = false
    #expect(cell.titleLabel.textColor == .tertiaryLabelColor)
    #expect(cell.titleIcon.contentTintColor == .tertiaryLabelColor)
  }

  @Test func accessibilityExposesTabsAndTheirVisibleControls() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    let cell = try #require(strip.cells["second"])
    #expect(strip.accessibilityTabs()?.count == 2)
    #expect(strip.accessibilitySelectedChildren()?.first as? TabCell === cell)
    #expect(cell.accessibilityLabel() == "second")
    #expect(cell.accessibilityChildren()?.contains { $0 as? NSView === cell.closeButton } == false)

    cell.isWindowActive = true
    cell.isHovered = true
    #expect(cell.accessibilityChildren()?.contains { $0 as? NSView === cell.closeButton } == true)
    #expect(cell.accessibilityChildren()?.contains { $0 as? NSView === cell.pinButton } == true)
  }

  @Test func aSlidingTabFollowsThePointerWhileItsSlotStaysOpen() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second", "third"])
    strip.reorder = Reorder(id: "third", grabOffset: 0, index: 0, slideX: 37)
    strip.needsLayout = true
    #expect(frames(strip) == [200, 400, 37])
    #expect(strip.cells["first"]?.showsLeadingDivider == true)
  }

  @Test func aTornOffTabClosesItsSlotUntilItComesBack() {
    let strip = makeStrip(width: 600, tabs: ["first", "second", "third"])
    strip.reorder = Reorder(id: "first", grabOffset: 0)
    strip.needsLayout = true
    strip.layoutSubtreeIfNeeded()
    #expect(strip.cells["second"]?.frame.minX == 0)
    #expect(strip.cells["third"]?.frame.minX == 200)

    strip.reorder?.index = 1
    strip.needsLayout = true
    strip.layoutSubtreeIfNeeded()
    #expect(strip.cells["second"]?.frame.minX == 0)
    #expect(strip.cells["third"]?.frame.minX == 400)
  }

  @Test func theDragImageIsACapsuleNoWiderThanTheTab() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "a much longer document name that will not fit inside one tab.swift"])
    let short = try #require(strip.cells["first"]).dragImage()
    let long = try #require(strip.cells.values.first { $0.id != "first" }).dragImage()
    #expect(short.size.height == 24)
    #expect(short.size.width < 100)
    #expect(long.size.width <= 300)
  }
}
