public struct TabItem: Equatable, Sendable, Identifiable {
  public enum Kind: Equatable, Sendable {
    case preview
    case regular
    case pinned
  }

  public let id: String
  public var title: String
  public var symbol: String?
  public fileprivate(set) var kind: Kind

  public init(id: String, title: String, symbol: String? = nil, kind: Kind = .regular) {
    self.id = id
    self.title = title
    self.symbol = symbol
    self.kind = kind
  }
}

public struct TabGroup: Equatable, Sendable {
  public private(set) var items: [TabItem] = []
  public private(set) var selection: String?

  public init() {}

  public var selected: TabItem? { items.first { $0.id == selection } }
  public var preview: TabItem? { items.first { $0.kind == .preview } }

  public mutating func open(_ item: TabItem, selecting: Bool = true) {
    if let index = items.firstIndex(where: { $0.id == item.id }) {
      items[index].title = item.title
      items[index].symbol = item.symbol

      if item.kind != .preview, items[index].kind == .preview { items[index].kind = item.kind }
    } else if item.kind == .preview, let index = items.firstIndex(where: { $0.kind == .preview }) {
      if selection == items[index].id { selection = item.id }

      items[index] = item
    } else {
      items.append(item)
    }

    if selecting || selection == nil { selection = item.id }
  }

  public mutating func select(_ id: String) {
    if items.contains(where: { $0.id == id }) { selection = id }
  }

  public mutating func deselect() { selection = nil }

  public mutating func cycle(_ offset: Int) {
    guard let index = items.firstIndex(where: { $0.id == selection }) else { return }

    let step = offset % items.count
    selection = items[(index + step + items.count) % items.count].id
  }

  @discardableResult
  public mutating func close(_ id: String) -> TabItem? {
    guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }

    let removed = items.remove(at: index)

    if selection == id { selection = items.isEmpty ? nil : items[min(index, items.count - 1)].id }

    return removed
  }

  public mutating func closeOthers(keeping id: String) {
    guard items.contains(where: { $0.id == id }) else { return }

    for item in items where item.id != id && item.kind != .pinned { close(item.id) }
  }

  public mutating func promote(_ id: String) {
    if let index = items.firstIndex(where: { $0.id == id && $0.kind == .preview }) { items[index].kind = .regular }
  }

  public mutating func setPinned(_ isPinned: Bool, for id: String) {
    guard let index = items.firstIndex(where: { $0.id == id }) else { return }

    if isPinned {
      items[index].kind = .pinned
    } else if items[index].kind == .pinned {
      items[index].kind = .regular
    }
  }

  public mutating func move(_ id: String, before destination: String?) {
    guard destination != id, let index = items.firstIndex(where: { $0.id == id }) else { return }
    guard destination == nil || items.contains(where: { $0.id == destination }) else { return }

    let item = items.remove(at: index)
    items.insert(item, at: items.firstIndex(where: { $0.id == destination }) ?? items.endIndex)
  }
}

public enum TabAction: Equatable, Sendable {
  case newTab
  case select(String)
  case close(String)
  case closeOthers(String)
  case togglePin(String)
  case promote(String)
  case move(String, before: String?)
}
