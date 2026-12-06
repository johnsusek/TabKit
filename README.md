# TabKit

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Assets/logo-dark.svg">
  <img src="Assets/logo.svg" alt="TabKit logo" width="160">
</picture>

TabKit is an AppKit tab strip for editors. Preview a file in a reusable tab or keep it open. Drag to reorder tabs, drag them between windows or out into a new one, and use the overflow menu when the window is narrow. A dot marks tabs with unsaved changes, and the host can add its own items to the tab menu. Clicking the selected tab can also turn it into a text field, like Safari's address field. The library's labels and menus are translated into 10 languages besides English.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Assets/screenshot-dark.png">
  <img src="Assets/screenshot.png" alt="The TabKit demo window with five tabs above the editor, the selected one marked edited with a dot">
</picture>

In a toolbar, set `titleFont` to the regular system size so the titles match Safari's. The demo does this when its tabs move there.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Assets/screenshot-toolbar-dark.png">
  <img src="Assets/screenshot-toolbar.png" alt="The TabKit demo window with its tabs in the toolbar and the selected tab showing its path in an address field">
</picture>

## Requirements

macOS 26 or later and Swift 6.2 or later.

## Install

Add this repository as a Swift package and link the `TabKit` product to your target.

## Demo

Run `swift run TabKitDemo`. Single-click a filename for a preview, or double-click to keep it open. With six tabs open, close a middle tab or drag one across the row. Drag a tab out of the window to open it in a new one, then drag it back. Choose View > Tabs in Toolbar to move the strip into the toolbar. Choose View > Safari-Style Tabs, then click the selected tab or press Command-L to edit its path.

## Tests

Run `swift test`.

## License

MIT
