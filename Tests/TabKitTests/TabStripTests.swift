import AppKit
@testable import TabKit
import Testing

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
    #expect(cell.frame.width == strip.minimumTabWidth)
    #expect(strip.scroll.documentVisibleRect.intersects(cell.frame))
    #expect(strip.scroll.documentVisibleRect.minX > 0)
    #expect(!strip.overflow.isHidden)
  }

  @Test func closingTabsRemovesTheirCellsAndTheOverflowButton() {
    let strip = makeStrip(width: TabStrip().minimumTabWidth, tabs: ["first", "second"])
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

  @Test func crowdedCenteredTabsShowOnlyTheirIcons() throws {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 700, height: TabStrip.height), styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let strip = makeStrip(width: 400, tabs: ["first", "second", "third", "fourth"])
    strip.centersTabs = true
    window.contentView = NSView()
    window.contentView?.addSubview(strip)
    strip.layoutSubtreeIfNeeded()

    let selected = try #require(strip.group.selection.flatMap { strip.cells[$0] })
    let others = strip.cells.values.filter { $0 !== selected }
    #expect(selected.frame.width == 128)
    #expect(!selected.titleLabel.isHidden)
    #expect(others.allSatisfy { $0.titleLabel.isHidden && $0.frame.width < 95 })

    let hovered = try #require(others.first)
    hovered.isWindowActive = true
    hovered.isHovered = true
    #expect(hovered.titleIcon.isHidden)
    #expect(!hovered.closeButton.isHidden)
    #expect(hovered.closeButton.frame.midX == hovered.bounds.midX)

    let close = hovered.closeButton.frame
    let origin = hovered.frame.origin
    #expect(hovered.hitTest(NSPoint(x: origin.x + close.midX, y: origin.y + close.midY)) === hovered.closeButton)
    #expect(hovered.hitTest(NSPoint(x: origin.x + close.minX - 2, y: origin.y + close.midY)) === hovered)
    #expect(hovered.hitTest(NSPoint(x: origin.x + close.maxX + 2, y: origin.y + close.midY)) === hovered)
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

  @Test func hoverControlsTruncateATitleThatJustFitsInsteadOfSlidingIt() throws {
    let strip = makeStrip(width: 600, tabs: [])
    strip.group.open(.init(id: "plan", title: "new-conversation-screen-plan.md", icon: .symbol("doc"), buttons: [.init(id: "reload", symbol: "arrow.clockwise", label: "Reload")]))
    strip.layoutSubtreeIfNeeded()
    let cell = try #require(strip.cells["plan"])
    cell.isWindowActive = true

    for width in stride(from: CGFloat(150), through: 400, by: 10) {
      cell.isHovered = false
      cell.frame.size.width = width
      cell.layoutSubtreeIfNeeded()
      let stack = try #require(cell.titleLabel.superview)
      let restingMinX = stack.frame.minX

      cell.isHovered = true
      cell.layoutSubtreeIfNeeded()
      #expect(stack.frame.minX >= restingMinX - 0.5, "width \(width)")
      let reload = try #require(cell.buttons.first)
      #expect(stack.frame.maxX <= reload.frame.minX, "width \(width)")
    }
  }

  @Test func hoverRevealsCloseWithoutMovingAShortTitle() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    let cell = try #require(strip.cells["first"])
    cell.isWindowActive = true
    cell.layoutSubtreeIfNeeded()
    let title = cell.titleLabel.frame
    #expect(cell.closeButton.isHidden)

    cell.isHovered = true
    cell.layoutSubtreeIfNeeded()
    #expect(!cell.closeButton.isHidden)
    #expect(cell.titleLabel.frame == title)
    #expect(cell.closeButton.frame.maxX <= cell.convert(title, from: cell.titleLabel.superview).minX)

    cell.isWindowActive = false
    #expect(cell.closeButton.isHidden)
  }

  @Test func hostButtonsSitAtTheTrailingEndOnHoverAndReportPresses() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    var pressed: [TabAction] = []
    strip.onAction = { pressed.append($0) }
    strip.group.setButtons([.init(id: "reload", symbol: "arrow.clockwise", label: "Reload"), .init(id: "share", symbol: "square.and.arrow.up", label: "Share")], for: "first")
    let cell = try #require(strip.cells["first"])
    cell.isWindowActive = true
    cell.layoutSubtreeIfNeeded()
    let reload = try #require(cell.buttons.first)
    let share = try #require(cell.buttons.last)
    #expect(reload.isHidden && share.isHidden)

    cell.isHovered = true
    cell.layoutSubtreeIfNeeded()
    let title = cell.convert(cell.titleLabel.frame, from: cell.titleLabel.superview)
    #expect(!reload.isHidden && !share.isHidden)
    #expect(reload.frame.maxX <= cell.bounds.maxX)
    #expect(share.frame.maxX <= reload.frame.minX)
    #expect(share.frame.minX >= title.maxX)
    #expect(cell.hitTest(NSPoint(x: reload.frame.midX, y: reload.frame.midY)) === reload)

    reload.performClick(nil)
    #expect(pressed == [.button("first", id: "reload")])
  }

  @Test func safariStyleControlsFollowTheTitleSizeAndTheCapsuleEnds() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    strip.titleFont = .systemFont(ofSize: 13)
    strip.group.setButtons([.init(id: "reload", symbol: "arrow.clockwise", label: "Reload")], for: "first")
    let cell = try #require(strip.cells["first"])
    strip.editsSelectedTab = true
    cell.layoutSubtreeIfNeeded()
    let glass = TabCell.glassFrame(in: cell.bounds)
    let reload = try #require(cell.buttons.first)
    #expect(cell.closeButton.frame.midX == glass.minX + glass.height / 2 + 1)
    #expect(reload.frame.midX == glass.maxX - glass.height / 2 - 1)
    #expect(cell.closeButton.image?.size == NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 10, weight: .medium))?.size)

    strip.editsSelectedTab = false
    cell.layoutSubtreeIfNeeded()
    #expect(cell.closeButton.frame.midX == 13)
  }

  @Test func aLongTitleRunsUnderHiddenButtonsAndKeepsClearOfShownOnes() throws {
    let strip = makeStrip(width: 300, tabs: [])
    strip.titleFont = .systemFont(ofSize: 13)
    strip.editsSelectedTab = true
    strip.group.open(.init(id: "long", title: String(repeating: "Long title ", count: 20), buttons: [.init(id: "reload", symbol: "arrow.clockwise", label: "Reload")]))
    strip.layoutSubtreeIfNeeded()
    let cell = try #require(strip.cells["long"])
    cell.isWindowActive = true
    cell.layoutSubtreeIfNeeded()
    let reload = try #require(cell.buttons.first)
    let stack = try #require(cell.titleLabel.superview)
    #expect(stack.frame.maxX > reload.frame.minX)

    cell.isHovered = true
    cell.layoutSubtreeIfNeeded()
    #expect(stack.frame.maxX <= reload.frame.minX - 2)
  }

  @Test func aPinnedTabShowsItsPinAtTheTrailingEndBesideTheCloseButton() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    strip.group.setPinned(true, for: "first")
    let cell = try #require(strip.cells["first"])
    cell.isWindowActive = true
    cell.isHovered = true
    cell.layoutSubtreeIfNeeded()
    #expect(!cell.pinButton.isHidden)
    #expect(!cell.closeButton.isHidden)
    #expect(cell.pinButton.frame.midX > cell.bounds.midX)

    cell.pinButton.performClick(nil)
    #expect(cell.pinButton.isHidden)
    #expect(strip.group.items.first?.isPinned == false)
  }

  @Test func unpinningMovesKeyboardFocusFromThePinToTheCloseButton() throws {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 600, height: TabStrip.height), styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    window.contentView = strip
    let cell = try #require(strip.cells["first"])
    let item = try #require(strip.group.items.first)
    var pinned = strip.group
    pinned.setPinned(true, for: "first")
    let pinnedItem = try #require(pinned.items.first)

    cell.apply(pinnedItem, selected: false, active: true)
    cell.isHovered = true
    #expect(window.makeFirstResponder(cell.pinButton))

    cell.apply(item, selected: false, active: true)
    #expect(window.firstResponder === cell.closeButton)
    #expect(!cell.closeButton.isHidden)
    #expect(cell.pinButton.isHidden)
  }

  @Test func aPinnedTabHidesItsPinWithoutHover() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    strip.group.setPinned(true, for: "first")
    let cell = try #require(strip.cells["first"])
    cell.isWindowActive = true
    #expect(cell.pinButton.isHidden)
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

    #expect(window.makeFirstResponder(cell.closeButton))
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
    strip.group.open(.init(id: "third", title: "Third"))

    func actions(_ id: String, enabled: Bool) -> [TabAction] {
      strip.contextMenu(for: id)?.items.filter { $0.isEnabled == enabled }.compactMap { $0.representedObject as? TabAction } ?? []
    }

    #expect(strip.contextMenu(for: "first")?.items.last?.isSeparatorItem == false)
    #expect(actions("first", enabled: true) == [.close("first"), .closeOthers("first"), .closeRight("first"), .togglePin("first")])
    #expect(actions("first", enabled: false) == [.closeLeft("first")])
    #expect(actions("second", enabled: true) == [.close("second"), .closeOthers("second"), .closeRight("second"), .closeLeft("second"), .togglePin("second")])
    #expect(actions("third", enabled: false) == [.closeRight("third")])
    #expect(strip.contextMenu(for: "missing") == nil)
  }

  @Test func dividersSeparateTabsExceptBesideTheSelection() {
    let strip = makeStrip(width: 800, tabs: ["first", "second", "third", "fourth"])
    strip.group.select("second")
    strip.layoutSubtreeIfNeeded()
    #expect(strip.group.items.map { strip.cells[$0.id]?.showsLeadingDivider } == [false, false, false, true])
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
    #expect(cell.accessibilityChildren()?.first as? NSCell === cell.cell)
    #expect(cell.cell?.accessibilityChildren()?.isEmpty == true)

    cell.isWindowActive = true
    cell.isHovered = true
    #expect(cell.accessibilityChildren()?.count == 1)
    #expect(cell.cell?.accessibilityChildren()?.count == 1)
    #expect(cell.cell?.accessibilityChildren()?.first as? NSCell === cell.closeButton.cell)
  }

  @Test func aSlidingTabFollowsThePointerWhileItsSlotStaysOpen() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second", "third"])
    strip.reorder = Reorder(id: "third", grab: .zero, index: 0, slideX: 37)
    strip.needsLayout = true
    #expect(frames(strip) == [200, 400, 37])
    #expect(strip.cells["first"]?.showsLeadingDivider == true)
  }

  @Test func theOtherTabsFillTheStripWhileATabFloatsOutside() {
    let strip = makeStrip(width: 600, tabs: ["first", "second", "third"])
    strip.reorder = Reorder(id: "first", grab: .zero)
    strip.needsLayout = true
    strip.layoutSubtreeIfNeeded()
    #expect(strip.cells["second"]?.frame == NSRect(x: 0, y: 0, width: 300, height: TabStrip.height))
    #expect(strip.cells["third"]?.frame == NSRect(x: 300, y: 0, width: 300, height: TabStrip.height))
  }

  @Test func aFloatingTabOpensASlotUnderItsCenterAndDropsThere() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second", "third"])
    strip.group.select("first")
    strip.reorder = Reorder(id: "first", grab: NSPoint(x: 150, y: 15), isTornOff: true)
    strip.cells["first"]?.isHidden = true
    strip.needsLayout = true
    strip.layoutSubtreeIfNeeded()

    // Grabbed 150 into a 200 wide tab, so the tab's center trails the pointer by 50.
    #expect(strip.draggingEntered(FakeDrag(source: strip, location: NSPoint(x: 440, y: 15))) == .move)
    strip.layoutSubtreeIfNeeded()
    #expect(strip.cells["second"]?.frame.minX == 0)
    #expect(strip.cells["third"]?.frame.minX == 400)

    #expect(strip.draggingUpdated(FakeDrag(source: strip, location: NSPoint(x: 460, y: 15))) == .move)
    strip.layoutSubtreeIfNeeded()
    #expect(strip.cells["third"]?.frame.minX == 200)

    strip.draggingExited(nil)
    strip.layoutSubtreeIfNeeded()
    #expect(strip.cells["third"]?.frame == NSRect(x: 300, y: 0, width: 300, height: TabStrip.height))

    let drop = FakeDrag(source: strip, location: NSPoint(x: 460, y: 15))
    #expect(strip.draggingEntered(drop) == .move)
    #expect(strip.performDragOperation(drop))
    strip.draggingSession(spareSession, endedAt: .zero, operation: .move)
    #expect(strip.group.items.map(\.id) == ["second", "third", "first"])
    #expect(strip.group.selection == "first")
    #expect(frames(strip) == [0, 200, 400])
    #expect(strip.cells["first"]?.isHidden == false)
  }

  @Test func aTabDroppedOnAnotherStripMovesThere() throws {
    let source = makeStrip(width: 600, tabs: ["first", "second"])
    let target = makeStrip(width: 600, tabs: ["third", "fourth"])
    source.group.setPinned(true, for: "first")
    source.reorder = Reorder(id: "first", grab: NSPoint(x: 100, y: 15))
    #expect(target.draggingEntered(FakeDrag(source: source, location: NSPoint(x: 320, y: 15))) == .move)
    target.layoutSubtreeIfNeeded()
    #expect(target.cells["third"]?.frame == NSRect(x: 0, y: 0, width: 200, height: TabStrip.height))
    #expect(target.cells["fourth"]?.frame.minX == 400)

    target.draggingExited(nil)
    target.layoutSubtreeIfNeeded()
    #expect(target.reorder == nil)
    #expect(frames(target) == [0, 300])

    let drop = FakeDrag(source: source, location: NSPoint(x: 320, y: 15))
    #expect(target.draggingEntered(drop) == .move)
    #expect(target.performDragOperation(drop))
    source.draggingSession(spareSession, endedAt: .zero, operation: .move)
    #expect(target.group.items.map(\.id) == ["third", "first", "fourth"])
    #expect(target.group.selected?.isPinned == true)
    #expect(frames(target) == [0, 200, 400])
    #expect(source.group.items.map(\.id) == ["second"])
    #expect(source.reorder == nil)
  }

  @Test func aDropOutsideTheAppDetachesTheTab() {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    var actions: [TabAction] = []
    strip.onAction = { actions.append($0) }
    strip.reorder = Reorder(id: "first", grab: .zero)
    strip.draggingSession(spareSession, endedAt: NSPoint(x: -20_000, y: -20_000), operation: [])
    #expect(actions == [.detach("first", at: NSPoint(x: -20_000, y: -20_000))])
    #expect(strip.cells["first"]?.isHidden == false)
  }

  @Test func anEditedTabShowsADotUntilItsControlsAppear() throws {
    let strip = makeStrip(width: 600, tabs: ["first"])
    let cell = try #require(strip.cells["first"])
    #expect(cell.dot.isHidden)

    strip.group.setEdited(true, for: "first")
    cell.isWindowActive = true
    #expect(!cell.dot.isHidden)
    #expect(cell.dot.contentTintColor == .secondaryLabelColor)
    #expect(cell.accessibilityHelp() == "Edited")

    cell.isHovered = true
    #expect(cell.dot.isHidden)
    #expect(!cell.closeButton.isHidden)
  }

  @Test func aSmallerMinimumWidthFitsMoreTabsBeforeOverflow() {
    let strip = makeStrip(width: 320, tabs: ["first", "second", "third"])
    #expect(!strip.overflow.isHidden)

    strip.minimumTabWidth = 100
    strip.layoutSubtreeIfNeeded()
    #expect(strip.overflow.isHidden)
    #expect(frames(strip) == [0, 320.0 / 3, 640.0 / 3])
  }

  @Test func aBackgroundTabShowsAnActivityDotUntilSelected() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    let cell = try #require(strip.cells["first"])
    strip.group.setActivity(true, for: "first")
    cell.isWindowActive = true
    #expect(!cell.dot.isHidden)
    #expect(cell.dot.contentTintColor == .controlAccentColor)

    strip.group.setEdited(true, for: "first")
    cell.isWindowActive = true
    #expect(!cell.dot.isHidden)
    #expect(cell.dot.contentTintColor == .secondaryLabelColor)
    #expect(cell.accessibilityHelp() == "New activity and Edited")

    cell.isHovered = true
    #expect(cell.dot.isHidden)
    #expect(!cell.closeButton.isHidden)

    strip.group.select("first")
    cell.isWindowActive = true
    cell.isHovered = false
    #expect(!cell.dot.isHidden)
    #expect(cell.dot.contentTintColor == .secondaryLabelColor)
  }

  @Test func theOverflowMenuMarksTabsWithActivity() throws {
    let strip = makeStrip(width: 300, tabs: ["first", "second", "third"])
    strip.group.setActivity(true, for: "first")
    let items = strip.overflowMenu().items
    let dot = try #require(items.first?.image)
    #expect(dot.size == TabCell.dotImage?.size)
    #expect(items.dropFirst().allSatisfy { $0.image == nil })
    #expect(items.last?.state == .on)
  }

  @Test func aTornOffTabShowsItsNeighborSelectedWithoutSelectingIt() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second", "third"])
    strip.group.setActivity(true, for: "second")
    strip.reorder = Reorder(id: "third", grab: .zero, isTornOff: true)
    strip.needsLayout = true
    strip.layoutSubtreeIfNeeded()
    #expect(strip.cells["second"]?.selected == true)
    #expect(strip.group.selection == "third")

    strip.draggingSession(spareSession, endedAt: .zero, operation: [])
    strip.layoutSubtreeIfNeeded()
    #expect(strip.cells["second"]?.selected == false)
    #expect(strip.cells["third"]?.selected == true)
    #expect(strip.group.items[1].hasActivity)
  }

  @Test func aZeroMinimumWidthIsRaisedToFitTheControls() throws {
    let strip = makeStrip(width: 0, tabs: ["first", "second"])
    strip.minimumTabWidth = 0
    strip.layoutSubtreeIfNeeded()
    strip.updateHover()
    #expect(strip.minimumTabWidth == TabCell.minimumWidth)

    let cell = try #require(strip.cells["second"])
    #expect(cell.selected)
    cell.frame.size.width = strip.minimumTabWidth
    cell.layoutSubtreeIfNeeded()
    #expect(cell.closeButton.frame.maxX <= cell.bounds.maxX)
  }

  @Test func reassigningTheSameMinimumWidthKeepsHeldWidths() {
    let strip = makeStrip(width: 600, tabs: ["first", "middle", "last"])
    strip.requestClose("middle", withPointer: true)
    let width = strip.minimumTabWidth
    strip.minimumTabWidth = width
    #expect(frames(strip) == [0, 200])
  }

  @Test func raisingTheMinimumWidthRevealsTheSelection() {
    let strip = makeStrip(width: 600, tabs: ["first", "second", "third"])
    strip.minimumTabWidth = 400
    strip.layoutSubtreeIfNeeded()
    #expect(strip.scroll.documentVisibleRect.minX > 0)
  }

  @Test func aTabsToolTipFallsBackToItsTitle() throws {
    let strip = makeStrip(width: 600, tabs: ["main.swift"])
    let cell = try #require(strip.cells["main.swift"])
    #expect(cell.toolTip == "main.swift")

    strip.group.setToolTip("Sources/App/main.swift", for: "main.swift")
    #expect(cell.toolTip == "Sources/App/main.swift")
  }

  @Test func theHostAddsItemsAfterTheTabsOwn() {
    let strip = makeStrip(width: 600, tabs: ["first"])
    strip.menuItems = { [NSMenuItem(title: "Reveal \($0)", action: nil, keyEquivalent: "")] }
    let items = strip.contextMenu(for: "first")?.items ?? []
    #expect(items.suffix(2).map(\.isSeparatorItem) == [true, false])
    #expect(items.last?.title == "Reveal first")
  }

  @Test func theDragImageIsACapsuleNoWiderThanTheTab() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "a much longer document name that will not fit inside one tab.swift"])
    let short = try #require(strip.cells["first"]).dragImage()
    let long = try #require(strip.cells.values.first { $0.id != "first" }).dragImage()
    #expect(short.size.height == 24)
    #expect(short.size.width < 100)
    #expect(long.size.width <= 300)
  }

  @Test func pressesInAToolbarReachTheStripInsteadOfMovingTheWindow() throws {
    let strip = makeStrip(width: 600, tabs: ["first", "second"], showsNewTab: true)
    let cell = try #require(strip.cells["first"])
    let views: [NSView] = [strip, strip.row, cell, strip.overflow]
    #expect(views.allSatisfy { !$0.mouseDownCanMoveWindow })
    #expect(cell.acceptsFirstMouse(for: nil))
  }

  private func makeEditingStrip(actions: @escaping (TabAction) -> Void = { _ in }) -> (TabStrip, NSWindow) {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 600, height: TabStrip.height), styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let strip = makeStrip(width: 600, tabs: ["first", "second"])
    strip.editsSelectedTab = true
    strip.onAction = { [weak strip] in
      actions($0)
      strip?.group.apply($0)
    }
    strip.group.setFieldText("example.com/first", for: "first")
    window.contentView = strip
    strip.layoutSubtreeIfNeeded()
    return (strip, window)
  }

  @Test func clickingTheSelectedTabTurnsItIntoAField() throws {
    let (strip, window) = makeEditingStrip()
    let first = try #require(strip.cells["first"])

    first.performClick(nil)
    #expect(strip.group.selection == "first")
    #expect(!strip.isEditing)

    first.performClick(nil)
    strip.layoutSubtreeIfNeeded()
    #expect(strip.isEditing)
    #expect(!strip.field.isHidden)
    #expect(strip.field.frame == first.frame.insetBy(dx: 2, dy: 3))
    #expect(!strip.scroll.isHidden)
    #expect(strip.field.stringValue == "example.com/first")
    #expect(strip.field.currentEditor()?.selectedRange == NSRange(location: 0, length: 17))
    #expect(window.firstResponder === strip.field.currentEditor())
    let editorFrame = try #require(strip.field.currentEditor()?.superview?.frame)
    #expect(editorFrame.minX == TabField.clearWidth)
    #expect(abs(editorFrame.midY - strip.field.bounds.midY) < 1)
  }

  @Test func returnSubmitsTheFieldAndEscapeCancelsIt() throws {
    var actions: [TabAction] = []
    let (strip, window) = makeEditingStrip { actions.append($0) }
    strip.group.select("first")
    actions = []

    strip.beginEditing()
    let editor = try #require(strip.field.currentEditor() as? NSTextView)
    editor.insertText("typed", replacementRange: editor.selectedRange())
    editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    strip.layoutSubtreeIfNeeded()
    #expect(actions == [.submit("first", text: "typed")])
    #expect(!strip.isEditing)
    #expect(strip.field.isHidden)
    #expect(window.firstResponder === window)

    strip.beginEditing()
    #expect(strip.field.stringValue == "example.com/first")
    try #require(strip.field.currentEditor() as? NSTextView).doCommand(by: #selector(NSResponder.cancelOperation(_:)))
    #expect(actions.count == 1)
    #expect(!strip.isEditing)
  }

  @Test func theClearButtonEmptiesTheFieldThenCancels() {
    let (strip, _) = makeEditingStrip()
    strip.group.select("first")
    strip.beginEditing()

    strip.field.clearButton.performClick(nil)
    #expect(strip.isEditing)
    #expect(strip.field.currentEditor()?.string == "")

    strip.field.clearButton.performClick(nil)
    #expect(!strip.isEditing)
  }

  @Test func changingTheSelectionOrClosingTheTabEndsEditing() {
    let (strip, _) = makeEditingStrip()
    strip.group.select("first")
    strip.beginEditing()
    #expect(strip.isEditing)

    strip.group.select("second")
    #expect(!strip.isEditing)

    strip.group.select("first")
    strip.beginEditing()
    #expect(strip.isEditing)
    strip.group.close("first")
    #expect(!strip.isEditing)
  }

  @Test func aTabWithoutFieldTextHasNoField() throws {
    let (strip, _) = makeEditingStrip()
    let second = try #require(strip.cells["second"])
    strip.group.select("second")

    second.performClick(nil)
    strip.beginEditing()
    #expect(!strip.isEditing)
    #expect(strip.group.selection == "second")
  }

  @Test func withoutEditingAClickOnTheSelectedTabKeepsTheTabs() throws {
    let (strip, _) = makeEditingStrip()
    strip.editsSelectedTab = false
    try #require(strip.cells["second"]).performClick(nil)
    strip.beginEditing()
    strip.layoutSubtreeIfNeeded()
    #expect(!strip.isEditing)
    #expect(strip.field.isHidden)
  }
}

// Kept alive for the whole run: deallocating a session that never dragged logs a CoreDrag error.
private let spareSession = NSDraggingSession()

private final class FakeDrag: NSObject, NSDraggingInfo {
  let source: TabStrip
  let draggingLocation: NSPoint
  var draggingFormation = NSDraggingFormation.none
  var animatesToDestination = false
  var numberOfValidItemsForDrop = 1

  init(source: TabStrip, location: NSPoint) {
    self.source = source
    draggingLocation = location
  }

  var draggingDestinationWindow: NSWindow? { source.window }
  var draggingSourceOperationMask: NSDragOperation { .move }
  var draggedImageLocation: NSPoint { draggingLocation }
  var draggedImage: NSImage? { nil }
  var draggingPasteboard: NSPasteboard { NSPasteboard(name: .drag) }
  var draggingSource: Any? { source }
  var draggingSequenceNumber: Int { 0 }
  var springLoadingHighlight: NSSpringLoadingHighlight { .none }

  func slideDraggedImage(to screenPoint: NSPoint) {}
  func enumerateDraggingItems(options enumOpts: NSDraggingItemEnumerationOptions = [], for view: NSView?, classes classArray: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:], using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
  func resetSpringLoading() {}
}
