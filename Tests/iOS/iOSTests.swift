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

        let settings2 = AppSettings(defaults: defaults)
        XCTAssertEqual(settings2.trackingSensitivity, 2.25, accuracy: 0.001)
        XCTAssertEqual(settings2.accelerationMode, .precision)
        XCTAssertFalse(settings2.naturalScrolling)
        XCTAssertFalse(settings2.tapToClick)
        XCTAssertEqual(settings2.keyboardLayout, .qwertz)
        XCTAssertEqual(settings2.threeFingerSwipeLeftAction, .spaceLeft)
        XCTAssertEqual(settings2.appearanceMode, .light)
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
}
