import Foundation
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

  @Test func centeredTabsTakeTheirWidthCenteredAsFarAsTheRowAllows() {
    let centered = TabRowLayout(availableWidth: 1000, tabCount: 2, minimumTabWidth: 190, overflowControlWidth: 28, centered: CenteredTabs(tabWidth: 300, selectedMinimumWidth: 280, crowdedSelectedWidth: 128, center: 500))
    #expect(!centered.hasLoneTab)
    #expect(centered.viewportWidth == 600)
    #expect(centered.viewportX == 200)
    #expect(centered.documentWidth == 600)

    let clamped = TabRowLayout(availableWidth: 1000, tabCount: 2, minimumTabWidth: 190, overflowControlWidth: 28, centered: CenteredTabs(tabWidth: 300, selectedMinimumWidth: 280, crowdedSelectedWidth: 128, center: 900))
    #expect(clamped.viewportX == 400)

    let crowded = TabRowLayout(availableWidth: 500, tabCount: 2, minimumTabWidth: 190, overflowControlWidth: 28, centered: CenteredTabs(tabWidth: 300, selectedMinimumWidth: 280, crowdedSelectedWidth: 128, center: 250))
    #expect(crowded.tabWidth == 250)
    #expect(crowded.viewportX == 0)
  }

  @Test func theSelectedCenteredTabKeepsItsMinimumWhileThereIsRoom() {
    var layout = TabRowLayout(availableWidth: 1000, tabCount: 3, minimumTabWidth: 190, overflowControlWidth: 28, centered: CenteredTabs(tabWidth: 200, selectedMinimumWidth: 280, crowdedSelectedWidth: 128, center: 500))
    layout.selectedIndex = 1
    #expect(layout.viewportWidth == 680)
    #expect(layout.frame(at: 1, height: 30) == CGRect(x: 200, y: 0, width: 280, height: 30))
    #expect(layout.frame(at: 2, height: 30).minX == 480)
    #expect(layout.index(at: 199, count: 3) == 0)
    #expect(layout.index(at: 470, count: 3) == 1)
    #expect(layout.index(at: 481, count: 3) == 2)

    let tight = TabRowLayout(availableWidth: 420, tabCount: 2, minimumTabWidth: 190, overflowControlWidth: 28, centered: CenteredTabs(tabWidth: 200, selectedMinimumWidth: 280, crowdedSelectedWidth: 220, center: 210))
    #expect(tight.selectedWidth == 220)

    let lone = TabRowLayout(availableWidth: 1000, tabCount: 1, minimumTabWidth: 190, overflowControlWidth: 28, centered: CenteredTabs(tabWidth: 200, selectedMinimumWidth: 280, crowdedSelectedWidth: 128, center: 500))
    #expect(lone.hasLoneTab)
    #expect(lone.viewportWidth == 280)
    #expect(lone.viewportX == 360)
  }

  @Test func crowdedCenteredTabsShrinkAroundTheSelectedTabThenOverflow() {
    let crowded = TabRowLayout(availableWidth: 600, tabCount: 4, minimumTabWidth: 48, overflowControlWidth: 28, centered: CenteredTabs(tabWidth: 300, selectedMinimumWidth: 280, crowdedSelectedWidth: 180, center: 300))
    #expect(crowded.selectedWidth == 180)
    #expect(crowded.tabWidth == 140)
    #expect(crowded.overflowWidth == 0)

    let overflowing = TabRowLayout(availableWidth: 200, tabCount: 4, minimumTabWidth: 48, overflowControlWidth: 28, centered: CenteredTabs(tabWidth: 300, selectedMinimumWidth: 280, crowdedSelectedWidth: 128, center: 100))
    #expect(overflowing.overflowWidth == 28)
    #expect(overflowing.selectedWidth == 128)
    #expect(overflowing.tabWidth == 48)
    #expect(overflowing.viewportX == 0)
    #expect(overflowing.viewportWidth == 172)
    #expect(overflowing.documentWidth == 272)
  }

  @Test func aRowWithoutRoomStillFindsATab() {
    let centered = CenteredTabs(tabWidth: 300, selectedMinimumWidth: 280, crowdedSelectedWidth: 128, center: 0)
    let empty = TabRowLayout(availableWidth: 0, tabCount: 0, minimumTabWidth: 48, overflowControlWidth: 28, centered: centered)
    #expect(empty.index(at: 0, count: 0) == 0)

    let icons = TabRowLayout(availableWidth: 120, tabCount: 3, minimumTabWidth: 48, overflowControlWidth: 28, centered: centered, compactCount: 3, compactWidth: 40)
    #expect(icons.documentWidth == 120)
    #expect(icons.index(at: 50, count: 3) == 1)
    #expect(icons.index(at: 130, count: 3) == 2)
    #expect(icons.slot(forTabAt: 110, width: 40, count: 3) == 2)
  }

  @Test func anEmptyCenteredRowKeepsTheSelectedTabsRoom() {
    let empty = TabRowLayout(availableWidth: 1000, tabCount: 0, minimumTabWidth: 48, overflowControlWidth: 28, centered: CenteredTabs(tabWidth: 200, selectedMinimumWidth: 280, crowdedSelectedWidth: 128, center: 500))
    #expect(empty.viewportWidth == 280)
    #expect(empty.viewportX == 360)
  }

  @Test func aDraggedTabDropsIntoTheSlotNearestItsCenter() {
    let layout = TabRowLayout(availableWidth: 600, tabCount: 3, minimumTabWidth: 190, overflowControlWidth: 28)
    #expect(layout.slot(forTabAt: 0, width: 200, count: 3) == 0)
    #expect(layout.slot(forTabAt: 101, width: 200, count: 3) == 1)
    #expect(layout.slot(forTabAt: 380, width: 280, count: 3) == 2)
  }
}
