import AppKit

/// The keeper of the graveyard, walking along the front hill with a lantern while projects are being found.
/// Core Animation moves the layers, so the app itself draws nothing while it runs.
final class WalkView: NSView {
    private var keeper: CALayer?
    private static let tall: CGFloat = 84, speed: CGFloat = 105 // points, points a second
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    var isWalking: Bool { keeper != nil }

    func start(moving: Bool = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
        keeper?.removeFromSuperlayer()
        let keeper = Self.figure(moving: moving, scale: window?.backingScaleFactor ?? 2)
        self.keeper = keeper
        let begin = bounds.width * 0.2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        keeper.position = ground(at: begin)
        layer?.addSublayer(keeper)
        CATransaction.commit()
        guard moving else { return }
        let from: CGFloat = -80, to = bounds.width + 80, path = CGMutablePath()
        path.move(to: ground(at: from))
        for x in stride(from: from + 16, through: to, by: 16) { path.addLine(to: ground(at: x)) }
        let walk = CAKeyframeAnimation(keyPath: "position")
        walk.path = path
        walk.calculationMode = .paced
        walk.duration = (to - from) / Self.speed
        walk.timeOffset = (begin - from) / Self.speed
        walk.repeatCount = .infinity
        keeper.add(Self.calm(walk), forKey: "walk")
    }

    func stop() {
        guard let keeper else { return }
        self.keeper = nil
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.4)
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { keeper.removeFromSuperlayer() } }
        keeper.opacity = 0
        CATransaction.commit()
    }

    /// On the crest of the front hill, as GraveyardView draws it.
    private func ground(at x: CGFloat) -> CGPoint {
        CGPoint(x: x, y: bounds.height * (1 - GraveyardView.frontHill) - Landscape.sway(x, GraveyardView.frontPhase) * GraveyardView.frontWave - 3)
    }

    /// 30 frames a second are enough here and cost less.
    private static func calm<T: CAAnimation>(_ animation: T) -> T {
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        return animation
    }

    /// Stands on (0, 0) and faces right.
    private static func figure(moving: Bool, scale: CGFloat) -> CALayer {
        let dark = NSColor.hex(0x060912).cgColor, edge = NSColor.hex(0xFFCF6B, 0.55).cgColor, step = 0.42
        func swing(_ key: String, _ from: CGFloat, _ to: CGFloat, _ duration: Double, offset: Double = 0) -> CABasicAnimation {
            let animation = CABasicAnimation(keyPath: key)
            animation.fromValue = from
            animation.toValue = to
            animation.duration = duration
            animation.timeOffset = offset
            animation.autoreverses = true
            animation.repeatCount = .infinity
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            return calm(animation)
        }
        func shape(_ path: CGPath, fill: CGColor?, stroke: CGColor? = nil, width: CGFloat = 0) -> CAShapeLayer {
            let layer = CAShapeLayer()
            layer.path = path
            layer.fillColor = fill
            layer.strokeColor = stroke
            layer.lineWidth = width
            layer.lineCap = .round
            layer.lineJoin = .round
            layer.contentsScale = scale
            return layer
        }
        let root = CALayer(), body = CALayer()
        root.setAffineTransform(CGAffineTransform(scaleX: 1, y: -1)) // y points down in the figure, as in all other drawing

        let hand = CGPoint(x: 29, y: -49), glow = CAGradientLayer()
        glow.type = .radial
        glow.colors = [NSColor.hex(0xFFE3A0, 0.75).cgColor, NSColor.hex(0xFFB347, 0.24).cgColor, NSColor.hex(0xFFB347, 0).cgColor]
        glow.locations = [0, 0.35, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.frame = CGRect(x: hand.x - 105, y: hand.y + 16 - 105, width: 210, height: 210)
        root.addSublayer(glow)

        for (index, lean) in [0.36, -0.36].enumerated() {
            let path = CGMutablePath()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: 0, y: 22))
            path.addLine(to: CGPoint(x: 7, y: 23))
            let leg = shape(path, fill: nil, stroke: dark, width: 6)
            leg.position = CGPoint(x: 0, y: -25)
            leg.setAffineTransform(CGAffineTransform(rotationAngle: lean))
            if moving { leg.add(swing("transform.rotation.z", 0.42, -0.42, step, offset: index == 0 ? 0 : step), forKey: "step") }
            root.addSublayer(leg)
        }

        // Cloak and hood.
        let cloak = CGMutablePath()
        cloak.move(to: CGPoint(x: -19, y: -13))
        cloak.addCurve(to: CGPoint(x: -7, y: -62), control1: CGPoint(x: -16, y: -32), control2: CGPoint(x: -14, y: -52))
        cloak.addCurve(to: CGPoint(x: 1, y: -tall), control1: CGPoint(x: -13, y: -72), control2: CGPoint(x: -10, y: -82))
        cloak.addCurve(to: CGPoint(x: 13, y: -67), control1: CGPoint(x: 9, y: -84), control2: CGPoint(x: 14, y: -76))
        cloak.addCurve(to: CGPoint(x: 8, y: -58), control1: CGPoint(x: 13, y: -63), control2: CGPoint(x: 11, y: -60))
        cloak.addCurve(to: CGPoint(x: 14, y: -13), control1: CGPoint(x: 13, y: -44), control2: CGPoint(x: 13, y: -28))
        cloak.addQuadCurve(to: CGPoint(x: -19, y: -13), control: CGPoint(x: -3, y: -8))
        cloak.closeSubpath()
        body.addSublayer(shape(cloak, fill: dark))
        // The lantern lights the side it is on.
        let lit = CGMutablePath()
        lit.move(to: CGPoint(x: 11, y: -74))
        lit.addCurve(to: CGPoint(x: 8, y: -58), control1: CGPoint(x: 14, y: -67), control2: CGPoint(x: 12, y: -61))
        lit.addCurve(to: CGPoint(x: 14, y: -14), control1: CGPoint(x: 13, y: -44), control2: CGPoint(x: 13, y: -28))
        body.addSublayer(shape(lit, fill: nil, stroke: edge, width: 1.4))
        let arm = CGMutablePath()
        arm.move(to: CGPoint(x: 4, y: -53))
        arm.addQuadCurve(to: hand, control: CGPoint(x: 15, y: -44))
        body.addSublayer(shape(arm, fill: nil, stroke: dark, width: 6))

        // The lantern hangs from the hand.
        let lantern = CALayer(), ring = CGMutablePath(), glass = CGPath(roundedRect: CGRect(x: -6, y: 9, width: 12, height: 15), cornerWidth: 3, cornerHeight: 3, transform: nil)
        ring.move(to: .zero)
        ring.addLine(to: CGPoint(x: 0, y: 6))
        ring.addRect(CGRect(x: -5, y: 6, width: 10, height: 2))
        ring.addRect(CGRect(x: -6, y: 25, width: 12, height: 2))
        lantern.addSublayer(shape(glass, fill: NSColor.hex(0xFFE9B0).cgColor, stroke: dark, width: 1.6))
        lantern.addSublayer(shape(CGPath(ellipseIn: CGRect(x: -2.5, y: 13, width: 5, height: 8), transform: nil), fill: NSColor.hex(0xFF9A2E).cgColor))
        lantern.addSublayer(shape(ring, fill: dark, stroke: dark, width: 1.6))
        lantern.position = hand
        body.addSublayer(lantern)
        root.addSublayer(body)

        if moving {
            body.add(swing("transform.translation.y", 0, -2.4, step / 2), forKey: "bob")
            lantern.add(swing("transform.rotation.z", 0.17, -0.17, step * 2), forKey: "swing")
            glow.add(swing("opacity", 1, 0.8, 0.7), forKey: "flicker")
        }
        return root
    }
}
