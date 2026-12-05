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
}
