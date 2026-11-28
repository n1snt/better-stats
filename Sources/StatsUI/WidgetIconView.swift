import AppKit
import QuartzCore

@MainActor final class WidgetIconView: NSImageView {
    private var fanRunning = false

    func setFanRunning(_ running: Bool) {
        guard running != fanRunning else { return }
        fanRunning = running
        updateAnimation()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateAnimation()
    }

    private func updateAnimation() {
        let key = "fanRotation"
        guard fanRunning, window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            layer?.removeAnimation(forKey: key)
            return
        }
        wantsLayer = true
        guard let layer, layer.animation(forKey: key) == nil else { return }
        let x = layer.bounds.width * (0.5 - layer.anchorPoint.x)
        let y = layer.bounds.height * (0.5 - layer.anchorPoint.y)
        let rotation = CAKeyframeAnimation(keyPath: "transform")
        rotation.values = (0...36).map { step in
            var matrix = CATransform3DMakeTranslation(x, y, 0)
            matrix = CATransform3DRotate(matrix, CGFloat(step) * .pi / 18, 0, 0, 1)
            return NSValue(caTransform3D: CATransform3DTranslate(matrix, -x, -y, 0))
        }
        rotation.duration = 1.5
        rotation.repeatCount = .infinity
        layer.add(rotation, forKey: key)
    }
}
