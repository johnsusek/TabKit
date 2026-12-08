import TabKit
import Testing

@Suite struct TabGroupTests {
  private func group(_ ids: String...) -> TabGroup {
    var group = TabGroup()

    for id in ids { group.open(.init(id: id, title: id)) }

    return group
  }

  @Test func openSelectsUnlessToldNotTo() {
    var group = TabGroup()
    group.open(.init(id: "first", title: "First"), selecting: false)
    #expect(group.selection == "first")

    group.open(.init(id: "second", title: "Second"), selecting: false)
    #expect(group.selection == "first")

    group.open(.init(id: "third", title: "Third"))
    #expect(group.selection == "third")
  }

  @Test func closeSelectsThePreviousTabOrTheNextAtTheLeadingEdge() {
    var group = group("first", "middle", "last")
    group.select("middle")
    group.close("middle")
    #expect(group.selection == "first")
    group.close("first")
    #expect(group.selection == "last")
    group.close("last")
    #expect(group.selection == nil)
  }

  @Test func closeSelectedLeavesAPinnedTabOpen() {
    var group = group("first", "second")
    group.setPinned(true, for: "second")
    #expect(group.closeSelected() == nil)
    #expect(group.items.map(\.id) == ["first", "second"])

    group.setPinned(false, for: "second")
    #expect(group.closeSelected()?.id == "second")
    #expect(group.selection == "first")
  }

  @Test func closeStillClosesAPinnedTab() {
    var group = group("first", "second")
    group.setPinned(true, for: "second")
    group.close("second")
    #expect(group.items.map(\.id) == ["first"])
  }

  @Test func closeOthersKeepsPinnedTabsAndSelectsTheKeptTab() {
    var group = group("pinned", "kept", "closed")
    group.setPinned(true, for: "pinned")
    group.open(.init(id: "other", title: "Other"))
    group.closeOthers(keeping: "kept")
    #expect(group.items.map(\.id) == ["pinned", "kept"])
    #expect(group.selection == "kept")
  }

  @Test func closingToOneSideKeepsPinnedTabsAndTheOtherSide() {
    var right = group("first", "pinned", "kept", "closed", "last")
    right.setPinned(true, for: "last")
    right.closeRight(of: "kept")
    #expect(right.items.map(\.id) == ["first", "pinned", "kept", "last"])
    #expect(right.selection == "last")

    var left = group("first", "pinned", "kept", "last")
    left.setPinned(true, for: "pinned")
    left.select("first")
    left.closeLeft(of: "kept")
    #expect(left.items.map(\.id) == ["pinned", "kept", "last"])
    #expect(left.selection == "kept")
  }

  @Test func moveClampsToTheRowAndKeepsTheSelection() {
    var group = group("first", "second", "third")
    group.move("third", to: 0)
    #expect(group.items.map(\.id) == ["third", "first", "second"])

    group.move("third", to: 99)
    #expect(group.items.map(\.id) == ["first", "second", "third"])

    group.move("missing", to: 0)
    #expect(group.items.map(\.id) == ["first", "second", "third"])
    #expect(group.selection == "third")
  }

  @Test func cycleWrapsInBothDirections() {
    var group = group("first", "second", "third")
    group.cycle(1)
    #expect(group.selection == "first")
    group.cycle(-1)
    #expect(group.selection == "third")
    group.cycle(-4)
    #expect(group.selection == "second")
  }

  @Test func titleAndIconChangeInPlace() {
    var group = group("first", "second")
    group.setTitle("Renamed", for: "first")
    group.setIcon(.symbol("doc"), for: "first")
    #expect(group.items.map(\.title) == ["Renamed", "second"])
    #expect(group.items.first?.icon == .symbol("doc"))
    #expect(group.selection == "second")
  }

  @Test func insertKeepsAndSelectsTheTabAndReplacesItsTwin() {
    var group = group("first", "second")
    group.open(.init(id: "third", title: "Third"))
    group.insert(.init(id: "third", title: "Moved", isEdited: true), at: 0)
    #expect(group.items.map(\.id) == ["third", "first", "second"])
    #expect(group.items.first?.isEdited == true)
    #expect(group.selection == "third")

    group.insert(.init(id: "far", title: "Far"), at: 99)
    #expect(group.items.last?.id == "far")
  }

  @Test func aRestoredPinnedTabOpensKept() {
    var group = TabGroup()
    group.open(.init(id: "pinned", title: "Pinned", isPinned: true))
    #expect(group.items.first?.isPinned == true)
  }

  @Test func applyPerformsEachAction() {
    var group = group("first", "second", "third")
    group.open(.init(id: "fourth", title: "Fourth"))

    group.apply(.select("first"))
    #expect(group.selection == "first")

    group.apply(.togglePin("second"))
    #expect(group.items.map(\.isPinned) == [false, true, false, false])

    group.apply(.togglePin("second"))
    #expect(group.items.map(\.isPinned) == [false, false, false, false])

    group.apply(.move("fourth", to: 0))
    #expect(group.items.map(\.id) == ["fourth", "first", "second", "third"])

    group.apply(.closeLeft("first"))
    #expect(group.items.map(\.id) == ["first", "second", "third"])

    group.apply(.closeRight("second"))
    #expect(group.items.map(\.id) == ["first", "second"])

    group.apply(.adopt(.init(id: "adopted", title: "Adopted"), at: 1))
    #expect(group.items.map(\.id) == ["first", "adopted", "second"])
    #expect(group.selection == "adopted")

    group.apply(.detach("adopted", at: .zero))
    group.apply(.release("adopted"))
    #expect(group.items.map(\.id) == ["first", "second"])

    group.apply(.closeOthers("second"))
    group.apply(.close("second"))
    #expect(group.items.isEmpty)
  }

  @Test func activityMarksAnyTabAndClearsWhenSelected() {
    var group = TabGroup()
    group.open(.init(id: "first", title: "first"))
    group.open(.init(id: "second", title: "second"))
    group.setActivity(true, for: "second")
    #expect(group.items.last?.hasActivity == true)

    group.select("second")
    #expect(group.items.last?.hasActivity == false)

    group.setActivity(true, for: "first")
    #expect(group.items.first?.hasActivity == true)

    group.close("second")
    #expect(group.selection == "first")
    #expect(group.items.first?.hasActivity == false)
  }

  @Test func openingASelectedTabWithActivityClearsIt() throws {
    var other = TabGroup()
    other.open(.init(id: "busy", title: "Busy"))
    other.open(.init(id: "idle", title: "Idle"))
    other.setActivity(true, for: "busy")
    let busy = try #require(other.items.first)

    var group = TabGroup()
    group.open(busy)
    #expect(group.selection == "busy")
    #expect(group.selected?.hasActivity == false)
  }
}
