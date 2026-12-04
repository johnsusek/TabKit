import MacTabs
import Testing

@Suite struct TabGroupTests {
  @Test func changingPreviewReusesItsPlaceAmongRegularTabs() {
    var group = TabGroup()
    group.open(.init(id: "first", title: "First"))
    group.open(.init(id: "preview-old", title: "Preview old", kind: .preview))
    group.open(.init(id: "second", title: "Second"))
    group.open(.init(id: "preview-new", title: "Preview new", kind: .preview))
    #expect(group.items.map(\.id) == ["first", "preview-new", "second"])
    #expect(group.selection == "preview-new")
  }

  @Test func promotionKeepsIdentityOrderAndSelection() {
    var group = TabGroup()
    group.open(.init(id: "file", title: "File", kind: .preview))
    group.open(.init(id: "other", title: "Other"))
    group.open(.init(id: "file", title: "File"))
    #expect(group.items.map(\.id) == ["file", "other"])
    #expect(group.selected?.kind == .regular)

    group.open(.init(id: "file", title: "File", kind: .preview))
    #expect(group.selected?.kind == .regular)
    #expect(group.preview == nil)
  }

  @Test func pinningAPreviewProtectsItFromReplacement() {
    var group = TabGroup()
    group.open(.init(id: "file", title: "File", kind: .preview))
    group.setPinned(true, for: "file")
    group.open(.init(id: "another", title: "Another", kind: .preview))
    #expect(group.items.map(\.kind) == [.pinned, .preview])

    group.setPinned(false, for: "file")
    #expect(group.items.map(\.kind) == [.regular, .preview])
  }

  @Test func closeSelectsNextThenPreviousAndClearsWhenEmpty() {
    var group = TabGroup()
    group.open(.init(id: "first", title: "First"))
    group.open(.init(id: "middle", title: "Middle"))
    group.open(.init(id: "last", title: "Last"))
    group.select("middle")
    group.close("middle")
    #expect(group.selection == "last")
    group.close("last")
    #expect(group.selection == "first")
    group.close("first")
    #expect(group.selection == nil)
  }

  @Test func movingKeepsSelectionAndIgnoresUnknownDestinations() {
    var group = TabGroup()
    group.open(.init(id: "first", title: "First"))
    group.open(.init(id: "second", title: "Second"))
    group.move("second", before: "first")
    group.move("second", before: "missing")
    #expect(group.items.map(\.id) == ["second", "first"])
    #expect(group.selection == "second")
    group.cycle(-1)
    #expect(group.selection == "first")
  }
}
