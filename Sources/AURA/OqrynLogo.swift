import CoreGraphics

/// Shared orbital monogram for the application icon and interface.
enum OqrynLogo {
    static let strokeWidth: CGFloat = 0.106

    static func path(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()

        // The broken ring and diagonal terminal form an abstract Q.
        path.move(to:CGPoint(x:0.743,y:0.753))
        path.addArc(center:CGPoint(x:0.48,y:0.48),radius:0.34,
                    startAngle:.pi/3.9,endAngle:2*CGFloat.pi+CGFloat.pi/5.4,
                    clockwise:false)
        path.move(to:CGPoint(x:0.57,y:0.59))
        path.addQuadCurve(to:CGPoint(x:0.87,y:0.88),control:CGPoint(x:0.73,y:0.76))

        let side = min(rect.width,rect.height)
        var transform = CGAffineTransform(a:side,b:0,c:0,d:side,
                                          tx:rect.midX-side/2,ty:rect.midY-side/2)
        return path.copy(using:&transform)!
    }
}
