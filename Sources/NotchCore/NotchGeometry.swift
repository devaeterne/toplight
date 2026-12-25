import CoreGraphics

public struct NotchGeometry: Equatable {
    public let screen: CGRect
    public let notch: CGSize
    public let hasNotch: Bool

    /// `left`/`right` are the menu bar areas beside the notch; nil on a screen without one.
    public init(screen: CGRect, safeTop: CGFloat, left: CGRect?, right: CGRect?) {
        self.screen = screen
        if safeTop > 0, let left, let right, right.minX > left.maxX {
            notch = CGSize(width: right.minX - left.maxX, height: safeTop)
            hasNotch = true
        } else {
            notch = CGSize(width: 120, height: 24)
            hasNotch = false
        }
    }

    public func frame(for size: CGSize) -> CGRect {
        CGRect(x: (screen.midX - size.width / 2).rounded(), y: screen.maxY - size.height, width: size.width, height: size.height)
    }
}
