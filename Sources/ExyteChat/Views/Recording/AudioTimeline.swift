//
//  AudioTimeline.swift
//
//  isaCloud: a line with a dot that moves along it while an audio message plays. It is used when the audio has no
//  waveform samples (the app does not have them), where the waveform would leave an empty space.
//

import SwiftUI

struct AudioTimeline: View {

    static let height: CGFloat = 20
    static let knobSize: CGFloat = 12
    static let lineHeight: CGFloat = 3
    static let maxWidth: CGFloat = 220
    /// seconds of audio between two updates of the progress (the periodic observer of RecordingPlayer)
    static let updateInterval: Double = 0.2

    var progress: CGFloat // 0...1
    var isPlaying: Bool
    /// the line only takes touches once the audio was started: before that a drag on it still scrolls or replies
    var isInteractive: Bool
    var speed: Double
    var color: Color
    var accessibilityText: String

    let onSeek: (CGFloat) async -> Void

    /// where the finger holds the dot; the progress of the player is ignored meanwhile
    @State private var heldProgress: CGFloat?

    /// the progress for a touch at `x`: the center of the dot goes from half a dot to the width minus half a dot
    static func progress(at x: CGFloat, width: CGFloat) -> CGFloat {
        let travel = width - knobSize
        guard travel > 0 else { return 0 }
        return min(max((x - knobSize / 2) / travel, 0), 1)
    }

    static func clamped(_ progress: CGFloat) -> CGFloat {
        progress.isFinite ? min(max(progress, 0), 1) : 0
    }

    private var shownProgress: CGFloat {
        Self.clamped(heldProgress ?? progress)
    }

    /// the updates come in steps: each step is animated for as long as the next one takes, so the dot moves without jumps.
    /// Going back to the start at the end (not playing anymore) is not animated
    private var stepAnimation: Animation? {
        guard isPlaying, heldProgress == nil else { return nil }
        return .linear(duration: Self.updateInterval / max(speed, 0.1))
    }

    var body: some View {
        GeometryReader { geometry in
            let position = max(geometry.size.width - Self.knobSize, 0) * shownProgress
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(color.opacity(0.3))
                    .frame(height: Self.lineHeight)
                Capsule()
                    .fill(color)
                    .frame(width: position + Self.knobSize / 2, height: Self.lineHeight)
                Circle()
                    .fill(color)
                    .frame(width: Self.knobSize, height: Self.knobSize)
                    .offset(x: position)
            }
            .frame(height: geometry.size.height)
            .animation(stepAnimation, value: shownProgress)
        }
        .frame(height: Self.height)
        .frame(maxWidth: Self.maxWidth)
        .overlay {
            if isInteractive {
                AudioTimelineTouchArea(
                    onMove: { heldProgress = $0 },
                    onRelease: { released in
                        heldProgress = released
                        Task { @MainActor in
                            await onSeek(released)
                            heldProgress = nil
                        }
                    },
                    onCancel: { heldProgress = nil }
                )
                // easier to hit than the line; not too far down, where the speed button is
                .padding(EdgeInsets(top: -10, leading: 0, bottom: -2, trailing: 0))
            }
        }
        // the audio ended (or another one started) under the finger: the touch area is gone and does not report it
        .onChange(of: isInteractive) { _, interactive in
            if !interactive { heldProgress = nil }
        }
        // the time of an audio goes from left to right in every language
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(Text(Double(shownProgress), format: .percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { direction in
            guard isInteractive else { return }
            let step: CGFloat = direction == .increment ? 0.1 : -0.1
            let target = Self.clamped(progress + step)
            Task { await onSeek(target) }
        }
    }
}

/// The view that takes the touches of the line. The pull to reply and the long press of the message menu ignore the touches
/// that start on it (see their delegates), otherwise holding the dot would open the menu and dragging it would reply.
final class AudioTimelineTouchView: UIView {}

private struct AudioTimelineTouchArea: UIViewRepresentable {
    let onMove: (CGFloat) -> Void
    let onRelease: (CGFloat) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> AudioTimelineTouchView {
        let view = AudioTimelineTouchView()
        view.backgroundColor = .clear
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:))))
        return view
    }

    func updateUIView(_ uiView: AudioTimelineTouchView, context: Context) {
        context.coordinator.area = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var area: AudioTimelineTouchArea

        init(_ area: AudioTimelineTouchArea) {
            self.area = area
        }

        private func progress(of recognizer: UIGestureRecognizer) -> CGFloat {
            guard let view = recognizer.view else { return 0 }
            return AudioTimeline.progress(at: recognizer.location(in: view).x, width: view.bounds.width)
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            area.onRelease(progress(of: recognizer))
        }

        @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
            switch recognizer.state {
            case .began, .changed:
                area.onMove(progress(of: recognizer))
            case .ended:
                area.onRelease(progress(of: recognizer))
            case .cancelled, .failed:
                area.onCancel()
            default:
                break
            }
        }

        // only a sideways drag moves the dot: up and down is the list scrolling
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: nil)
            return abs(velocity.x) > abs(velocity.y)
        }

        // the back swipe that works anywhere on the screen (iOS 26) waits for this drag to fail
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            guard #available(iOS 26.0, *) else { return false }
            var responder: UIResponder? = gestureRecognizer.view
            while let current = responder {
                if let navigation = current as? UINavigationController {
                    return navigation.interactiveContentPopGestureRecognizer === other
                }
                responder = current.next
            }
            return false
        }
    }
}
