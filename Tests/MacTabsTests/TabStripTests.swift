import AppKit
import MacTabs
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
    let row = try #require(scroll.documentView as? NSStackView)
    let selected = try #require(row.arrangedSubviews.last)
    #expect(scroll.documentVisibleRect.intersects(selected.frame))
    #expect(scroll.documentVisibleRect.minX > 0)
    #expect(strip.accessibilitySelectedChildren()?.count == 1)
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
