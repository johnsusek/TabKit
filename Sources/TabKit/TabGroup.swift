import AppKit

/// A symbol button the host adds to a tab, shown on hover at the tab's trailing end. Pressing it reports `.button`.
public struct TabButton: Equatable, Identifiable {
  public let id: String
  public var symbol: String
  public var label: String
  /// Shown on hover in place of the label, such as one with the host's shortcut.
  public var toolTip: String?

  public init(id: String, symbol: String, label: String, toolTip: String? = nil) {
    self.id = id
    self.symbol = symbol
    self.label = label
    self.toolTip = toolTip
  }
}

public struct TabItem: Equatable, Identifiable {
  public enum Icon: Equatable {
    case symbol(String)
    case image(NSImage)
  }

  public let id: String
  public var title: String
  public var icon: Icon?
  /// Shown on hover in place of the title, such as a file's path to tell apart two tabs with the same name.
  public var toolTip: String?
  /// Unsaved changes, shown as a dot where the close button appears on hover.
  public var isEdited: Bool
  /// The text a strip with `editsSelectedTab` shows in its field, such as the address of a web page. A tab without one has no field.
  public var fieldText: String?
  /// Buttons shown on hover, right to left from the tab's trailing end.
  public var buttons: [TabButton]
  /// A temporary tab the next preview replaces, like Xcode's and VS Code's, shown with an italic title.
  public var isPreview: Bool
  /// Activity the user hasn't seen, such as a change made while the tab was in the background or its window was not key. Selecting the tab clears it.
  public fileprivate(set) var hasActivity = false
  public fileprivate(set) var isPinned = false

  public init(id: String, title: String, icon: Icon? = nil, toolTip: String? = nil, isEdited: Bool = false, fieldText: String? = nil, buttons: [TabButton] = [], isPreview: Bool = false, isPinned: Bool = false) {
    self.id = id
    self.isPreview = isPreview
    self.title = title
    self.icon = icon
    self.toolTip = toolTip
    self.isEdited = isEdited
    self.fieldText = fieldText
    self.buttons = buttons
    self.isPinned = isPinned
  }
}

public struct TabGroup: Equatable {
  public private(set) var items: [TabItem] = []
  public private(set) var selection: String? {
    didSet {
      if let index = index(of: selection) { items[index].hasActivity = false }
    }
  }

  /// Keeps pinned tabs ahead of the others, in the order they were in.
  package var pinnedTabsLead = false { didSet { arrange() } }

  public init() {}

  public var selected: TabItem? { items.first { $0.id == selection } }

  public mutating func open(_ item: TabItem, selecting: Bool = true) {
    if index(of: item.id) == nil { items.append(item) }

    arrange()

    if selecting || selection == nil { selection = item.id }
  }

  public mutating func select(_ id: String) {
    if index(of: id) != nil { selection = id }
  }

  public mutating func deselect() { selection = nil }

  public mutating func cycle(_ offset: Int) {
    guard let index = index(of: selection) else { return }

    let step = offset % items.count
    selection = items[(index + step + items.count) % items.count].id
  }

  @discardableResult
  public mutating func close(_ id: String) -> TabItem? {
    guard let index = index(of: id) else { return nil }

    let removed = items.remove(at: index)

    if selection == id { selection = items.isEmpty ? nil : items[max(0, index - 1)].id }

    return removed
  }

  /// Closes the selected tab unless it is pinned, which is what a Close Tab menu command should do.
  @discardableResult
  public mutating func closeSelected() -> TabItem? {
    guard let selected, !selected.isPinned else { return nil }

    return close(selected.id)
  }

  public mutating func closeOthers(keeping id: String) { closeUnpinned(around: id) { _, _ in true } }

  public mutating func closeRight(of id: String) { closeUnpinned(around: id) { $0 > $1 } }

  public mutating func closeLeft(of id: String) { closeUnpinned(around: id) { $0 < $1 } }

  public mutating func setPinned(_ isPinned: Bool, for id: String) {
    guard let index = index(of: id) else { return }

    items[index].isPinned = isPinned
    arrange()
  }

  public mutating func setTitle(_ title: String, for id: String) {
    if let index = index(of: id) { items[index].title = title }
  }

  public mutating func setToolTip(_ toolTip: String?, for id: String) {
    if let index = index(of: id) { items[index].toolTip = toolTip }
  }

  public mutating func setIcon(_ icon: TabItem.Icon?, for id: String) {
    if let index = index(of: id) { items[index].icon = icon }
  }

  public mutating func setEdited(_ isEdited: Bool, for id: String) {
    if let index = index(of: id) { items[index].isEdited = isEdited }
  }

  public mutating func setFieldText(_ fieldText: String?, for id: String) {
    if let index = index(of: id) { items[index].fieldText = fieldText }
  }

  public mutating func setButtons(_ buttons: [TabButton], for id: String) {
    if let index = index(of: id) { items[index].buttons = buttons }
  }

  /// Marks activity the user hasn't seen. Mark the selected tab only while its window is not key; the strip reselects it when the window becomes key, which clears the mark.
  public mutating func setActivity(_ hasActivity: Bool, for id: String) {
    if let index = index(of: id) { items[index].hasActivity = hasActivity }
  }

  /// Puts a tab from another group at a position as the selected tab, replacing a tab with the same id.
  public mutating func insert(_ item: TabItem, at destination: Int) {
    items.removeAll { $0.id == item.id }
    items.insert(item, at: min(max(0, destination), items.count))
    arrange()
    selection = item.id
  }

  public mutating func move(_ id: String, to destination: Int) {
    guard let index = index(of: id) else { return }

    let item = items.remove(at: index)
    items.insert(item, at: min(max(0, destination), items.count))
    arrange()
  }

  private mutating func arrange() {
    if pinnedTabsLead { items = items.filter(\.isPinned) + items.filter { !$0.isPinned } }
  }

  public mutating func apply(_ action: TabAction) {
    switch action {
    case .select(let id): select(id)
    case .close(let id): close(id)
    case .closeOthers(let id): closeOthers(keeping: id)
    case .closeRight(let id): closeRight(of: id)
    case .closeLeft(let id): closeLeft(of: id)
    case .move(let id, let destination): move(id, to: destination)
    case .adopt(let item, let destination): insert(item, at: destination)
    case .release(let id): close(id)
    case .detach, .submit, .button: break
    case .togglePin(let id):
      if let index = index(of: id) { setPinned(!items[index].isPinned, for: id) }
    }
  }

  private mutating func closeUnpinned(around id: String, where closes: (_ index: Int, _ kept: Int) -> Bool) {
    guard let kept = index(of: id) else { return }

    let closing = Set(items.indices.filter { $0 != kept && !items[$0].isPinned && closes($0, kept) }.map { items[$0].id })
    items.removeAll { closing.contains($0.id) }

    if selection != nil, index(of: selection) == nil { selection = id }
  }

  private func index(of id: String?) -> Int? { items.firstIndex { $0.id == id } }
}

public enum TabAction: Equatable {
  case select(String)
  case close(String)
  case closeOthers(String)
  case closeRight(String)
  case closeLeft(String)
  case togglePin(String)
  case move(String, to: Int)
  /// A tab dragged in from another strip was dropped at a position.
  case adopt(TabItem, at: Int)
  /// Another strip adopted this tab, so it should leave this one.
  case release(String)
  /// The tab was dropped outside the app's windows. The host can open it in a new window and close it here; otherwise it stays.
  case detach(String, at: NSPoint)
  /// The user pressed Return in the field of a strip with `editsSelectedTab`.
  case submit(String, text: String)
  /// The user pressed one of the tab's `buttons`.
  case button(String, id: String)
}
