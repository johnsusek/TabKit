@testable import TabKit
import Testing

@Suite struct TabRowLayoutTests {
  @Test func tabsShareTheWidthWhileTheyFit() {
    let layout = TabRowLayout(availableWidth: 600, tabCount: 3, minimumTabWidth: 190, overflowControlWidth: 28)
    #expect(layout.tabWidth == 200)
    #expect(layout.overflowWidth == 0)
    #expect(layout.viewportWidth == 600)
    #expect(layout.documentWidth == 600)
    #expect(layout.frame(at: 2, height: 30).minX == 400)
  }

  @Test func tabsStopAtTheMinimumWidthAndMakeRoomForTheOverflowButton() {
    let layout = TabRowLayout(availableWidth: 400, tabCount: 3, minimumTabWidth: 190, overflowControlWidth: 28)
    #expect(layout.tabWidth == 190)
    #expect(layout.overflowWidth == 28)
    #expect(layout.viewportWidth == 372)
    #expect(layout.documentWidth == 570)
  }

  @Test func aPointMapsToTheSlotUnderItClampedToTheRow() {
    let layout = TabRowLayout(availableWidth: 600, tabCount: 3, minimumTabWidth: 190, overflowControlWidth: 28)
    #expect(layout.index(at: -10, count: 3) == 0)
    #expect(layout.index(at: 199, count: 3) == 0)
    #expect(layout.index(at: 201, count: 3) == 1)
    #expect(layout.index(at: 401, count: 3) == 2)
    #expect(layout.index(at: 700, count: 3) == 2)
  }

  @Test func aLoneTabTakesItsWidthCenteredAsFarAsTheRowAllows() {
    let centered = TabRowLayout(availableWidth: 600, tabCount: 1, minimumTabWidth: 190, overflowControlWidth: 28, loneTabWidth: 280, loneTabCenter: 300)
    #expect(centered.hasLoneTab)
    #expect(centered.frame(at: 0, height: 30).minX == 160)
    #expect(centered.index(at: 300, count: 1) == 0)

    let clamped = TabRowLayout(availableWidth: 600, tabCount: 1, minimumTabWidth: 190, overflowControlWidth: 28, loneTabWidth: 280, loneTabCenter: 550)
    #expect(clamped.frame(at: 0, height: 30).maxX == 600)

    let narrow = TabRowLayout(availableWidth: 200, tabCount: 1, minimumTabWidth: 190, overflowControlWidth: 28, loneTabWidth: 280, loneTabCenter: 100)
    #expect(!narrow.hasLoneTab)
    #expect(narrow.tabWidth == 200)

    let two = TabRowLayout(availableWidth: 600, tabCount: 2, minimumTabWidth: 190, overflowControlWidth: 28, loneTabWidth: 280, loneTabCenter: 300)
    #expect(!two.hasLoneTab)
    #expect(two.tabWidth == 300)
  }
}
