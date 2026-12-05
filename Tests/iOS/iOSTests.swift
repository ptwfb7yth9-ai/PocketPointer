import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import PocketPointeriOS

@MainActor
final class SettingsAndCoalescerTests: XCTestCase {
    func testAppSettingsPersistToUserDefaults() {
        let suiteName = "com.pocketpointer.tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            return XCTFail("Unable to create test UserDefaults suite")
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings1 = AppSettings(defaults: defaults)
        settings1.trackingSensitivity = 2.25
        settings1.accelerationMode = .precision
        settings1.naturalScrolling = false
        settings1.tapToClick = false
        settings1.keyboardLayout = .qwertz
        settings1.threeFingerSwipeLeftAction = .spaceLeft
        settings1.appearanceMode = .light
        settings1.oneFingerScrollBarEnabled = true
        settings1.oneFingerScrollBarSide = .left
        settings1.oneFingerScrollSensitivity = 2.4

        let settings2 = AppSettings(defaults: defaults)
        XCTAssertEqual(settings2.trackingSensitivity, 2.25, accuracy: 0.001)
        XCTAssertEqual(settings2.accelerationMode, .precision)
        XCTAssertFalse(settings2.naturalScrolling)
        XCTAssertFalse(settings2.tapToClick)
        XCTAssertEqual(settings2.keyboardLayout, .qwertz)
        XCTAssertEqual(settings2.threeFingerSwipeLeftAction, .spaceLeft)
        XCTAssertEqual(settings2.appearanceMode, .light)
        XCTAssertTrue(settings2.oneFingerScrollBarEnabled)
        XCTAssertEqual(settings2.oneFingerScrollBarSide, .left)
        XCTAssertEqual(settings2.oneFingerScrollSensitivity, 2.4, accuracy: 0.001)

        settings2.resetTrackpadDefaults()
        XCTAssertFalse(settings2.oneFingerScrollBarEnabled)
        XCTAssertEqual(settings2.oneFingerScrollBarSide, .right)
        XCTAssertEqual(settings2.oneFingerScrollSensitivity, 1.2, accuracy: 0.001)
    }

    func testMouseDeltaCoalescerBatchesDeltasAndFlushesImmediately() {
        final class DeltaRecorder: @unchecked Sendable {
            private let lock = NSLock()
            private var _items: [(Double, Double)] = []
            var items: [(Double, Double)] { lock.withLock { _items } }
            func append(_ x: Double, _ y: Double) { lock.withLock { _items.append((x, y)) } }
        }

        let recorder = DeltaRecorder()
        let coalescer = MouseDeltaCoalescer(flushIntervalMs: 500) { dx, dy in
            recorder.append(dx, dy)
        }

        coalescer.enqueue(deltaX: 3.5, deltaY: -1.0)
        coalescer.enqueue(deltaX: 2.5, deltaY: 4.0)
        coalescer.enqueue(deltaX: 4.0, deltaY: -2.0)
        coalescer.flush()

        XCTAssertEqual(recorder.items.count, 1)
        XCTAssertEqual(recorder.items[0].0, 10.0, accuracy: 0.001)
        XCTAssertEqual(recorder.items[0].1, 1.0, accuracy: 0.001)
    }

    func testLandscapeKeyboardFitsWithinIPhoneSafeBoundsAndPreservesIPadLayout() throws {
        let suiteName = "com.pocketpointer.tests.layout.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            return XCTFail("Unable to create test UserDefaults suite")
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let viewModel = PocketPointerViewModel(settings: AppSettings(defaults: defaults))
        viewModel.isKeyboardVisible = true

        let configs: [(name: String, size: CGSize, hClass: UserInterfaceSizeClass, vClass: UserInterfaceSizeClass)] = [
            ("iphone-promax-landscape", CGSize(width: 832, height: 419), .regular, .compact),
            ("iphone-standard-landscape", CGSize(width: 734, height: 372), .compact, .compact),
            ("ipad-landscape", CGSize(width: 1366, height: 1004), .regular, .regular),
        ]

        for cfg in configs {
            let rootView = MainTrackpadView(viewModel: viewModel)
                .environment(\.horizontalSizeClass, cfg.hClass)
                .environment(\.verticalSizeClass, cfg.vClass)

            let host = UIHostingController(rootView: rootView)
            host.view.frame = CGRect(origin: .zero, size: cfg.size)
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()

            let fitting = host.sizeThatFits(in: cfg.size)
            XCTAssertLessThanOrEqual(
                fitting.height,
                cfg.size.height + 1.0,
                "\(cfg.name) overflowed vertically: fitting=\(fitting.height) > available=\(cfg.size.height)"
            )
        }
    }

    func testEdgeScrollEngineRespectsSensitivityDirectionAndLifecycle() {
        let engine = EdgeScrollEngine(sensitivity: 1.5, naturalScrolling: true)
        engine.begin(y: 100)

        // Tiny jitter under dead-zone emits nothing
        XCTAssertTrue(engine.move(y: 101).isEmpty)

        // Crossing activation threshold emits scrollStateChanged(true) + .began with zero deltaX
        let began = engine.move(y: 111)
        XCTAssertEqual(began.count, 2)
        XCTAssertEqual(began[0], .scrollStateChanged(isScrolling: true))
        guard case .scroll(let bx, let by, let bPhase) = began[1] else {
            return XCTFail("Expected .scroll(.began)")
        }
        XCTAssertEqual(bx, 0, accuracy: 0.0001)
        XCTAssertEqual(by, 10.0 * 1.5 * 2.2, accuracy: 0.001)
        XCTAssertEqual(bPhase, .began)

        // Subsequent drag emits .changed
        let changed = engine.move(y: 106)
        XCTAssertEqual(changed.count, 1)
        guard case .scroll(let cx, let cy, let cPhase) = changed[0] else {
            return XCTFail("Expected .scroll(.changed)")
        }
        XCTAssertEqual(cx, 0, accuracy: 0.0001)
        XCTAssertEqual(cy, -5.0 * 1.5 * 2.2, accuracy: 0.001)
        XCTAssertEqual(cPhase, .changed)

        // End emits .ended + scrollStateChanged(false)
        let ended = engine.end()
        XCTAssertEqual(ended, [
            .scroll(deltaX: 0, deltaY: 0, phase: .ended),
            .scrollStateChanged(isScrolling: false),
        ])

        // Classic scrolling flips sign and cancel emits .cancelled
        engine.naturalScrolling = false
        engine.sensitivity = 2.0
        engine.begin(y: 50)
        let classicBegan = engine.move(y: 60)
        guard case .scroll(_, let classicY, _) = classicBegan.last else {
            return XCTFail("Expected .scroll for classic direction")
        }
        XCTAssertEqual(classicY, -10.0 * 2.0 * 2.2, accuracy: 0.001)

        let cancelled = engine.cancel()
        XCTAssertEqual(cancelled, [
            .scroll(deltaX: 0, deltaY: 0, phase: .cancelled),
            .scrollStateChanged(isScrolling: false),
        ])
    }

    func testOneFingerScrollBarLayoutFitsAcrossOrientationsAndSides() {
        let suiteName = "com.pocketpointer.tests.scrollbar.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            return XCTFail("Unable to create test UserDefaults suite")
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        settings.oneFingerScrollBarEnabled = true
        let viewModel = PocketPointerViewModel(settings: settings)
        viewModel.isKeyboardVisible = false

        let configs: [(name: String, size: CGSize, hClass: UserInterfaceSizeClass, vClass: UserInterfaceSizeClass)] = [
            ("iphone-portrait", CGSize(width: 440, height: 850), .compact, .regular),
            ("iphone-landscape", CGSize(width: 832, height: 419), .regular, .compact),
            ("ipad-landscape", CGSize(width: 1366, height: 1004), .regular, .regular),
        ]

        for side in ScrollStripSide.allCases {
            settings.oneFingerScrollBarSide = side
            for cfg in configs {
                let rootView = MainTrackpadView(viewModel: viewModel)
                    .environment(\.horizontalSizeClass, cfg.hClass)
                    .environment(\.verticalSizeClass, cfg.vClass)

                let host = UIHostingController(rootView: rootView)
                host.view.frame = CGRect(origin: .zero, size: cfg.size)
                host.view.setNeedsLayout()
                host.view.layoutIfNeeded()

                let fitting = host.sizeThatFits(in: cfg.size)
                XCTAssertLessThanOrEqual(
                    fitting.height,
                    cfg.size.height + 1.0,
                    "\(cfg.name) (\(side.rawValue)) overflowed vertically"
                )
            }
        }
    }

    func testSimultaneousTouchViewsDoNotBlockEachOther() {
        let trackpad = MultiTouchTrackpadUIView(configuration: TrackpadGestureConfiguration())
        let button = HoldableButtonUIView(frame: .zero)
        let scrollStrip = EdgeScrollUIView(frame: .zero)

        XCTAssertTrue(trackpad.isMultipleTouchEnabled)
        XCTAssertFalse(trackpad.isExclusiveTouch, "Trackpad must allow simultaneous touches on mouse buttons")
        XCTAssertFalse(button.isExclusiveTouch, "Mouse buttons must allow simultaneous touches on trackpad")
        XCTAssertFalse(scrollStrip.isExclusiveTouch, "Scroll strip must not block sibling touch views")

        let suiteName = "com.pocketpointer.tests.drag.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            return XCTFail("Unable to create test UserDefaults suite")
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let viewModel = PocketPointerViewModel(settings: AppSettings(defaults: defaults))
        XCTAssertFalse(viewModel.isAnyMouseButtonHeld)
        viewModel.mouseButtonDown(.left)
        XCTAssertTrue(viewModel.isAnyMouseButtonHeld)
        viewModel.mouseButtonUp(.left)
        XCTAssertFalse(viewModel.isAnyMouseButtonHeld)
    }
}
