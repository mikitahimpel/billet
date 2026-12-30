import ProfileInterface
import XCTest

/// Taps on the tab bar, anywhere on it, must never fall through to the room underneath.
final class TabBarTouchTests: XCTestCase {
    @MainActor
    func testTapsOnTheBarNeverReachTheRoom() throws {
        let app = XCUIApplication()
        // Skips onboarding, and has the room report the taps it gets as its accessibility value.
        app.launchArguments += ["-onboardingDone", "YES", "-uitestRoomTaps", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES"]
        app.launch()

        let bar = app.otherElements["tabbar"]
        let room = app.otherElements["room"]
        let add = app.buttons["Add"]
        let world = app.buttons["World"]
        XCTAssertTrue(bar.waitForExistence(timeout: 60))
        XCTAssertTrue(room.waitForExistence(timeout: 60))
        // The launch splash covers the room until the app has loaded, which takes longer on a cold CI Simulator than
        // any fixed wait; the room can take a tap once it's gone.
        let uncovered = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: room)
        wait(for: [uncovered], timeout: 60)
        Thread.sleep(forTimeInterval: 1)

        // The counter works: a tap in the middle of the room reaches it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        XCTAssertEqual(room.value as? String, "1", "a tap on the room should reach it")

        let f = bar.frame
        let gapX = (f.maxX + add.frame.minX) / 2
        let points: [(String, CGPoint)] = [
            ("leading edge", CGPoint(x: f.minX + 3, y: f.midY)),
            ("trailing edge", CGPoint(x: f.maxX - 3, y: f.midY)),
            ("top edge", CGPoint(x: f.minX + f.width / 6, y: f.minY + 2)),
            ("bottom edge", CGPoint(x: f.minX + f.width / 6, y: f.maxY - 2)),
            ("between World and Moments", CGPoint(x: f.minX + f.width / 4, y: f.midY)),
            ("between Moments and Shop", CGPoint(x: f.minX + f.width / 2, y: f.midY)),
            ("between Shop and Us", CGPoint(x: f.minX + f.width * 3 / 4, y: f.midY)),
            ("gap before +", CGPoint(x: gapX, y: f.midY)),
        ]
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for (name, point) in points {
            origin.withOffset(CGVector(dx: point.x, dy: point.y)).tap()
            // Back to World, so the room is live under the bar for the next tap.
            world.tap()
            XCTAssertEqual(room.value as? String, "1", "the tap on the bar's \(name) reached the room")
        }
    }

    /// A slow drag across all four tabs lands on the tab under the finger, and the avatars in the header offer the
    /// couple's profile.
    @MainActor
    func testDragAcrossTheBarAndOpenTheProfile() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES"]
        app.launch()

        // The tabs inside the bar: the Moments tab's title is a "Moments" menu button too.
        let bar = app.otherElements["tabbar"]
        let world = bar.buttons["World"]
        let moments = bar.buttons["Moments"]
        let shop = bar.buttons["Shop"]
        let us = bar.buttons["Us"]
        XCTAssertTrue(world.waitForExistence(timeout: 60))
        waitForTheSplashToLift(in: app)
        snapshot("world")

        world.press(forDuration: 0.3, thenDragTo: us, withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertTrue(us.isSelected, "the drag across the bar should end on Us")
        snapshot("us")

        us.press(forDuration: 0.3, thenDragTo: shop, withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertTrue(shop.isSelected, "the drag back should end on Shop")
        snapshot("shop")

        moments.tap()
        XCTAssertTrue(moments.isSelected)
        Thread.sleep(forTimeInterval: 2)
        snapshot("moments")

        app.buttons["Couple"].tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 10), "a tap on the avatars should open the profile")
        XCTAssertTrue(app.buttons["Edit profile"].exists && app.buttons["Settings"].exists,
                      "the profile should lead to editing it and to the settings")
        snapshot("profile")
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "Settings should open from the profile")
    }

    /// A slide works from anywhere on the bar, not only from a tab: from the bar's leading rim, past its trailing end
    /// and up off it, the lens settles on the last tab; a slide back settles on the tab under the finger.
    @MainActor
    func testASlideFromTheRimPastTheEndSettlesOnTheNearestTab() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES"]
        app.launch()
        let bar = app.otherElements["tabbar"]
        XCTAssertTrue(bar.buttons["World"].waitForExistence(timeout: 60))
        waitForTheSplashToLift(in: app)

        let f = bar.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        // The capsule's leading end: its rounded corners are outside it.
        let rim = origin.withOffset(CGVector(dx: f.minX + 3, dy: f.midY))
        let pastTheEnd = origin.withOffset(CGVector(dx: f.maxX + 40, dy: f.minY - 30))
        rim.press(forDuration: 0.2, thenDragTo: pastTheEnd, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(bar.buttons["Us"].isSelected, "a slide past the end should settle on Us")

        let shop = bar.buttons["Shop"].frame
        let onShop = origin.withOffset(CGVector(dx: shop.midX, dy: shop.minY + 2))
        let fromUs = origin.withOffset(CGVector(dx: bar.buttons["Us"].frame.midX, dy: f.midY))
        fromUs.press(forDuration: 0.2, thenDragTo: onShop, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(bar.buttons["Shop"].isSelected, "the slide back should settle on Shop")
    }

    /// The tab's scroll view runs full-bleed under the header and the tab bar, which float over it, instead of
    /// stopping (and cutting its cards off) at the header's bottom edge.
    @MainActor
    func testScrollingRunsUnderTheHeaderAndTheTabBar() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestNoHints", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["World"].waitForExistence(timeout: 60))
        waitForTheSplashToLift(in: app)

        for tab in ["Shop", "Us"] {
            app.buttons[tab].tap()
            Thread.sleep(forTimeInterval: 1.5)
            let inbox = app.buttons["Inbox"].firstMatch
            let bar = app.otherElements["tabbar"].firstMatch
            XCTAssertTrue(inbox.waitForExistence(timeout: 10) && bar.exists, "the bars should show on \(tab)")
            // The tab's own scroll view is the tallest one; Shop also has a horizontal strip of chips.
            let scroll = app.scrollViews.allElementsBoundByIndex.max { $0.frame.height < $1.frame.height }
            let frame = try XCTUnwrap(scroll?.frame, "\(tab) should scroll")
            XCTAssertLessThan(frame.minY, inbox.frame.minY, "\(tab) should scroll under the header")
            XCTAssertGreaterThanOrEqual(frame.maxY, bar.frame.maxY - 1, "\(tab) should scroll under the tab bar")
        }
    }

    /// Scrolled to its end, a tab's last content stands clear of the tab bar; at rest the page runs under it.
    @MainActor
    func testTheLastContentClearsTheTabBar() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES"]
        app.launch()
        let bar = app.otherElements["tabbar"]
        XCTAssertTrue(bar.buttons["Us"].waitForExistence(timeout: 60))
        waitForTheSplashToLift(in: app)

        bar.buttons["Us"].tap()
        let last = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Places to go")).firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 10), "Us should end with its lists")
        let scroll = try XCTUnwrap(app.scrollViews.allElementsBoundByIndex.max { $0.frame.height < $1.frame.height })
        for _ in 0..<4 { scroll.swipeUp(velocity: .fast) }
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThanOrEqual(last.frame.maxY, bar.frame.minY, "the last list should end above the tab bar")
        XCTAssertTrue(last.isHittable, "the last list should take a tap")
    }

    /// The bar is one view under every tab: it keeps its place, and the page a tap lands on is selected at once.
    @MainActor
    func testTheBarKeepsItsPlaceOnEveryTab() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES"]
        app.launch()
        let bar = app.otherElements["tabbar"]
        XCTAssertTrue(bar.buttons["World"].waitForExistence(timeout: 60))
        waitForTheSplashToLift(in: app)

        let home = bar.frame
        let add = app.buttons["Add"].frame
        for tab in ["Moments", "Shop", "Us", "World", "Us", "Moments"] {
            bar.buttons[tab].tap()
            XCTAssertTrue(bar.buttons[tab].isSelected, "\(tab) should be selected by the tap")
            XCTAssertEqual(bar.frame, home, "the tab bar should not move on \(tab)")
            XCTAssertEqual(app.buttons["Add"].frame, add, "the + should not move on \(tab)")
        }
    }

    /// The header is the same on every tab: the Inbox top-left, the coins top-right with the couple's avatars in the
    /// corner to their right, each in the same place.
    @MainActor
    func testTheHeaderIsTheSameOnEveryTab() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-onboardingDone", "YES", "-uitestNoRoom", "YES", "-uitestStill", "YES", "-uitestNoHints", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["World"].waitForExistence(timeout: 60))
        waitForTheSplashToLift(in: app)

        var first: [CGRect]?
        for tab in ["World", "Moments", "Shop", "Us"] {
            app.buttons[tab].tap()
            Thread.sleep(forTimeInterval: 1.5)
            // By its identifier: on World a query by the label once matched the header's merged glass, from the Inbox
            // over the room switch.
            let inbox = app.buttons.matching(identifier: "inbox").firstMatch
            let coins = app.buttons["coins"].firstMatch
            let couple = app.buttons["Couple"].firstMatch
            XCTAssertTrue(inbox.waitForExistence(timeout: 10) && coins.exists && couple.exists, "the header should show on \(tab)")
            waitUntilRound(inbox, on: tab)
            let frames = [inbox.frame, coins.frame, couple.frame].map(\.integral)
            XCTAssertLessThan(inbox.frame.maxX, coins.frame.minX, "the Inbox should be left of the coins on \(tab)")
            XCTAssertLessThanOrEqual(coins.frame.maxX, couple.frame.minX + 1, "the avatars should be right of the coins on \(tab)")
            // The "+" keeps the right margin; some CI Simulators report `app.frame` wider than the app's content.
            XCTAssertEqual(couple.frame.maxX, app.buttons["Add"].frame.maxX, accuracy: 12,
                           "the avatars should sit in the top-right corner on \(tab)")
            if let first {
                XCTAssertEqual(frames, first, "the header should not move between tabs (\(tab))")
            } else {
                first = frames
            }
            snapshot("header-\(tab.lowercased())")
        }
    }

    /// Waits for a round glass control to stand alone. The header's glass shapes morph into one while they appear
    /// (`GlassMetrics.blend` < `gap`: merged in motion, apart at rest), and through the morph the first of them reports
    /// the whole merged shape as its frame: the Inbox read as (16, 66, 322, 100) on a runner where a 0.2 s fade took
    /// 5 s (run 47594667953). The assertions after this still check the settled frames.
    @MainActor
    private func waitUntilRound(_ control: XCUIElement, on tab: String) {
        let deadline = Date.now.addingTimeInterval(15)
        var frame = control.frame
        while frame.width > frame.height + 1, Date.now < deadline {
            Thread.sleep(forTimeInterval: 0.5)
            frame = control.frame
        }
        if frame.width > frame.height + 1 {
            print("The Inbox on \(tab) still reads \(frame) after 15 s")
        }
    }

    @MainActor
    private func snapshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
