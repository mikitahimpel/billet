/// What to tell the server of the Drawing widget's push token, given whether a Drawing widget is on
/// screen, the token the extension last handed over and the one the server has.
public enum WidgetTokenStep: Equatable, Sendable {
  case register(String)
  case forget
  case nothing

  public static func next(placed: Bool, token: String?, registered: String?) -> WidgetTokenStep {
    if placed {
      guard let token, token != registered else { return .nothing }
      return .register(token)
    }
    return registered == nil ? .nothing : .forget
  }
}
