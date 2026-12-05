import SwiftUI
import UIKit

/// High-precision multi-touch UIKit trackpad surface embedded in SwiftUI.
/// Directly tracks all active UITouch objects so 1-, 2-, and 3-finger gestures feel native
/// and never suffer from SwiftUI gesture recognizer disambiguation delays.
struct TrackpadSurfaceView: UIViewRepresentable {
    let configuration: TrackpadGestureConfiguration
    let isConnected: Bool
    let onCommands: ([TrackpadCommand]) -> Void

    func makeUIView(context: Context) -> MultiTouchTrackpadUIView {
        let view = MultiTouchTrackpadUIView(configuration: configuration)
        view.onCommands = onCommands
        view.isConnected = isConnected
        return view
    }

    func updateUIView(_ uiView: MultiTouchTrackpadUIView, context: Context) {
        uiView.updateConfiguration(configuration)
        uiView.onCommands = onCommands
        uiView.isConnected = isConnected
    }
}

final class MultiTouchTrackpadUIView: UIView {
    var onCommands: (([TrackpadCommand]) -> Void)?
    var isConnected: Bool = false

    private let engine: TrackpadGestureEngine
    private var activeTouches: [ObjectIdentifier: UITouch] = [:]
    private var touchIDMap: [ObjectIdentifier: Int] = [:]
    private var nextTouchID: Int = 1
    private var touchIndicatorLayers: [ObjectIdentifier: CAShapeLayer] = [:]

    init(configuration: TrackpadGestureConfiguration) {
        self.engine = TrackpadGestureEngine(configuration: configuration)
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        // Must remain false so users can hold Left/Right Click with one finger while dragging on the trackpad with another.
        isExclusiveTouch = false
        backgroundColor = .clear
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateConfiguration(_ configuration: TrackpadGestureConfiguration) {
        engine.configuration = configuration
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let key = ObjectIdentifier(touch)
            activeTouches[key] = touch
            if touchIDMap[key] == nil {
                touchIDMap[key] = nextTouchID
                nextTouchID += 1
            }
            addOrUpdateIndicator(for: touch, key: key)
        }
        emitFrame(timestamp: event?.timestamp ?? ProcessInfo.processInfo.systemUptime)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let key = ObjectIdentifier(touch)
            activeTouches[key] = touch
            addOrUpdateIndicator(for: touch, key: key)
        }
        emitFrame(timestamp: event?.timestamp ?? ProcessInfo.processInfo.systemUptime)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let key = ObjectIdentifier(touch)
            activeTouches.removeValue(forKey: key)
            touchIDMap.removeValue(forKey: key)
            removeIndicator(for: key)
        }
        emitFrame(timestamp: event?.timestamp ?? ProcessInfo.processInfo.systemUptime)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let key = ObjectIdentifier(touch)
            activeTouches.removeValue(forKey: key)
            touchIDMap.removeValue(forKey: key)
            removeIndicator(for: key)
        }
        let commands = engine.cancel()
        if !commands.isEmpty {
            onCommands?(commands)
        }
    }

    private func emitFrame(timestamp: TimeInterval) {
        let snapshots: [TouchPointSnapshot] = activeTouches.compactMap { key, touch in
            guard let id = touchIDMap[key] else { return nil }
            let loc = touch.location(in: self)
            return TouchPointSnapshot(id: id, x: Double(loc.x), y: Double(loc.y))
        }.sorted { $0.id < $1.id }

        let commands = engine.process(touches: snapshots, timestamp: timestamp)
        if !commands.isEmpty {
            onCommands?(commands)
        }
    }

    // MARK: - Subtle Touch Feedback Ripples

    private func addOrUpdateIndicator(for touch: UITouch, key: ObjectIdentifier) {
        let location = touch.location(in: self)
        let radius: CGFloat = 24

        let indicator: CAShapeLayer
        if let existing = touchIndicatorLayers[key] {
            indicator = existing
        } else {
            let shape = CAShapeLayer()
            shape.path = UIBezierPath(ovalIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)).cgPath
            shape.fillColor = (isConnected ? UIColor.systemBlue : UIColor.secondaryLabel).withAlphaComponent(0.16).cgColor
            shape.strokeColor = (isConnected ? UIColor.systemBlue : UIColor.secondaryLabel).withAlphaComponent(0.35).cgColor
            shape.lineWidth = 1.25
            layer.addSublayer(shape)
            touchIndicatorLayers[key] = shape
            indicator = shape
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        indicator.position = location
        CATransaction.commit()
    }

    private func removeIndicator(for key: ObjectIdentifier) {
        guard let shape = touchIndicatorLayers.removeValue(forKey: key) else { return }
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            shape.removeFromSuperlayer()
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1.0
        fade.toValue = 0.0
        fade.duration = 0.14
        shape.opacity = 0
        shape.add(fade, forKey: "fadeOut")
        CATransaction.commit()
    }
}
