import Wire

/// `WidgetAdded` and `WidgetRemoved` from the widget families on screen now against the ones seen
/// last time. The first look, with nothing seen before, counts every family there as added, so the
/// widgets placed before this build are counted once too.
public enum WidgetPresence {
  public static func events(seen: Set<String>?, now: Set<String>) -> [ClientEvent] {
    let before = seen ?? []
    let added = now.subtracting(before).sorted().map { ClientEvent(.widgetAdded, detail: $0) }
    let removed = before.subtracting(now).sorted().map { ClientEvent(.widgetRemoved, detail: $0) }
    return added + removed
  }
}
