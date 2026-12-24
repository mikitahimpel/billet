import Wire

/// `WidgetAdded` and `WidgetRemoved` from the widget families on screen now against the ones seen
/// last time, and `WidgetKindAdded` and `WidgetKindRemoved` from the kinds. The first look, with
/// nothing seen before, counts everything there as added, so the widgets placed before this build
/// are counted once too.
public enum WidgetPresence {
  public static func events(seen: Set<String>?, now: Set<String>) -> [ClientEvent] {
    changes(seen: seen, now: now, added: .widgetAdded, removed: .widgetRemoved)
  }

  public static func kindEvents(seen: Set<WidgetKindDetail>?, now: Set<WidgetKindDetail>)
    -> [ClientEvent]
  {
    changes(
      seen: seen.map { Set($0.map(\.rawValue)) }, now: Set(now.map(\.rawValue)),
      added: .widgetKindAdded, removed: .widgetKindRemoved)
  }

  private static func changes(
    seen: Set<String>?, now: Set<String>, added: ClientEventName, removed: ClientEventName
  ) -> [ClientEvent] {
    let before = seen ?? []
    let appeared = now.subtracting(before).sorted().map { ClientEvent(added, detail: $0) }
    let went = before.subtracting(now).sorted().map { ClientEvent(removed, detail: $0) }
    return appeared + went
  }
}
