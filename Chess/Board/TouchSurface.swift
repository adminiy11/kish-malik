import SwiftUI

/// Follows a finger from the moment it touches. It claims the touch at once, so
/// that dragging a piece doesn't also scroll the page or swipe back.
struct TouchSurface: UIViewRepresentable {
  enum Phase { case began, moved, ended, cancelled }

  let isEnabled: Bool
  let onTouch: (Phase, CGPoint) -> Void

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    let recognizer = UILongPressGestureRecognizer(
      target: context.coordinator, action: #selector(Coordinator.touch))
    recognizer.minimumPressDuration = 0
    recognizer.allowableMovement = .greatestFiniteMagnitude
    view.addGestureRecognizer(recognizer)
    return view
  }

  func updateUIView(_ view: UIView, context: Context) {
    context.coordinator.onTouch = onTouch
    view.isUserInteractionEnabled = isEnabled
  }

  final class Coordinator: NSObject {
    var onTouch: ((Phase, CGPoint) -> Void)?

    @objc func touch(_ recognizer: UILongPressGestureRecognizer) {
      let point = recognizer.location(in: recognizer.view)
      switch recognizer.state {
      case .began: onTouch?(.began, point)
      case .changed: onTouch?(.moved, point)
      case .ended: onTouch?(.ended, point)
      case .cancelled, .failed: onTouch?(.cancelled, point)
      default: break
      }
    }
  }
}
