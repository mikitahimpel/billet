import SwiftUI
import UIKit
import Darwin

/// A view laid out in a window of a given phone's size, and the accessibility elements it draws, with their frames in
/// the window's points: the same frames a UI test reads, without launching the app.
@MainActor
final class HostedLayout {
    struct Phone {
        var size: CGSize
        var safeArea: UIEdgeInsets
        var dynamicType: DynamicTypeSize = .large

        static let iPhone = Phone(size: CGSize(width: 402, height: 874), safeArea: UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0))
        static let se = Phone(size: CGSize(width: 375, height: 667), safeArea: UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0))

        func largestText() -> Phone {
            var copy = self
            copy.dynamicType = .accessibility5
            return copy
        }
    }

    struct Element {
        let identifier: String
        let label: String
        let frame: CGRect
        /// SwiftUI's own element, not a UIKit view's: there only once SwiftUI has built its accessibility.
        var fromSwiftUI = false
    }

    /// SwiftUI builds its accessibility elements only once something asks for them, as VoiceOver or XCUITest do; this
    /// asks the way XCUITest does.
    private static let accessibilityOn: Void = {
        _ = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW)
        typealias Setter = @convention(c) (Bool) -> Void
        for name in ["_AXSSetAutomationEnabled", "_AXSApplicationAccessibilitySetEnabled"] {
            if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) {
                unsafeBitCast(symbol, to: Setter.self)(true)
            }
        }
        RunLoop.main.run(until: .now + 0.3)
    }()

    let window: UIWindow
    let phone: Phone

    init(_ view: some View, phone: Phone) {
        self.phone = phone
        Self.accessibilityOn
        let controller = UIHostingController(rootView: view.environment(\.dynamicTypeSize, phone.dynamicType))
        controller.overrideUserInterfaceStyle = .light
        // UIKit views inside (Apple's sign-in button, a menu picker) read the trait, not SwiftUI's environment.
        controller.traitOverrides.preferredContentSizeCategory = Self.category(phone.dynamicType)
        controller.additionalSafeAreaInsets = phone.safeArea
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        window.frame = CGRect(origin: .zero, size: phone.size)
        window.rootViewController = controller
        window.isHidden = false
        RunLoop.main.run(until: .now + 0.2)
        settle()
        // The first drawing after the accessibility switch comes on can take a moment to get its elements, and a UIKit
        // view inside (Apple's sign-in button) has its own label before then, without SwiftUI's identifier.
        for _ in 0..<20 where !elements().contains(where: \.fromSwiftUI) { settle(0.25) }
    }

    private static func category(_ size: DynamicTypeSize) -> UIContentSizeCategory {
        switch size {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        @unknown default: .large
        }
    }

    deinit {
        MainActor.assumeIsolated { window.isHidden = true }
    }

    /// Shrinks the window's room from below as the keyboard does, by a keyboard's `height` over the phone's own bottom.
    func raiseKeyboard(_ height: CGFloat) {
        var insets = phone.safeArea
        insets.bottom = max(insets.bottom, height)
        window.rootViewController?.additionalSafeAreaInsets = insets
        settle(0.6)
    }

    /// The bottom safe area the window really has: the simulator's own plus the phone's.
    var safeBottom: CGFloat { window.rootViewController?.view.safeAreaInsets.bottom ?? 0 }

    var bounds: CGRect { CGRect(origin: .zero, size: phone.size) }

    func settle(_ seconds: TimeInterval = 0.3) {
        UIView.performWithoutAnimation {
            window.rootViewController?.view.frame = window.bounds
            window.layoutIfNeeded()
        }
        let deadline = Date.now + seconds
        repeat {
            RunLoop.main.run(until: .now + 0.05)
            window.layoutIfNeeded()
        } while Date.now < deadline
    }

    func elements() -> [Element] {
        guard let root = window.rootViewController?.view else { return [] }
        var found: [Element] = []
        Self.collect(root, into: &found)
        return found
    }

    var scrollViews: [UIScrollView] {
        guard let root = window.rootViewController?.view else { return [] }
        var found: [UIScrollView] = []
        func walk(_ view: UIView) {
            if let scroll = view as? UIScrollView { found.append(scroll) }
            view.subviews.forEach(walk)
        }
        walk(root)
        return found
    }

    /// Every scroll view that has more to show below, moved to its end.
    func scrollToEnd() {
        for scroll in scrollViews where scroll.contentSize.height > scroll.bounds.height + 1 {
            scroll.setContentOffset(
                CGPoint(x: scroll.contentOffset.x, y: scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom),
                animated: false)
        }
        settle()
    }

    func element(id: String) -> Element? { elements().first { $0.identifier == id } }

    /// A UIKit view inside a tall page (Apple's sign-in button in Settings) can get its SwiftUI identifier a moment
    /// after the page's own elements, later still on a busy CI runner.
    static let identifierWait: TimeInterval = 5

    /// The element once it has its identifier, or nil when it still has none after ``identifierWait``.
    func waitForElement(id: String) -> Element? {
        let deadline = Date.now + Self.identifierWait
        var found = element(id: id)
        while found == nil && Date.now < deadline {
            settle(0.25)
            found = element(id: id)
        }
        return found
    }
    func element(label: String) -> Element? { elements().first { $0.label == label } }

    /// The first UIKit view of `type` in the window, waiting up to ``identifierWait`` for it. For Apple's sign-in
    /// button: the view is in place before its SwiftUI identifier, which a loaded Mac or runner can hold back for
    /// longer than that wait.
    func waitForView<V: UIView>(_ type: V.Type) -> V? {
        let deadline = Date.now + Self.identifierWait
        var found = view(type)
        while found == nil && Date.now < deadline {
            settle(0.25)
            found = view(type)
        }
        return found
    }

    private func view<V: UIView>(_ type: V.Type) -> V? {
        func first(in view: UIView) -> V? {
            if let match = view as? V { return match }
            return view.subviews.lazy.compactMap(first(in:)).first
        }
        return first(in: window)
    }

    private static func string(_ object: NSObject, _ key: String) -> String {
        guard object.responds(to: Selector(key)) else { return "" }
        return object.value(forKey: key) as? String ?? ""
    }

    /// A view's through its typed property: key-value coding returns an empty identifier for Apple's sign-in button
    /// even when it has one. SwiftUI's own elements answer only to key-value coding.
    private static func identifier(_ object: NSObject) -> String {
        guard let view = object as? UIView else { return string(object, "accessibilityIdentifier") }
        return view.accessibilityIdentifier ?? ""
    }

    private static func collect(_ object: NSObject, into found: inout [Element], depth: Int = 0) {
        var seen = Set<ObjectIdentifier>()
        visit(object, into: &found, seen: &seen, depth: depth)
    }

    private static func children(_ object: NSObject) -> [NSObject] {
        var result: [NSObject] = []
        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<count { if let child = object.accessibilityElement(at: index) as? NSObject { result.append(child) } }
        }
        if let elements = object.accessibilityElements { result += elements.compactMap { $0 as? NSObject } }
        if let view = object as? UIView { result += view.subviews }
        return result
    }

    private static func visit(_ object: NSObject, into found: inout [Element], seen: inout Set<ObjectIdentifier>, depth: Int) {
        guard depth < 40, seen.insert(ObjectIdentifier(object)).inserted else { return }
        let identifier = identifier(object)
        let label = string(object, "accessibilityLabel")
        if !(identifier.isEmpty && label.isEmpty) && !(object is UIWindow) {
            let view = object as? UIView
            let frame = view.map { $0.convert($0.bounds, to: nil) } ?? object.accessibilityFrame
            found.append(Element(identifier: identifier, label: label, frame: frame, fromSwiftUI: view == nil))
        }
        for child in children(object) { visit(child, into: &found, seen: &seen, depth: depth + 1) }
    }
}
