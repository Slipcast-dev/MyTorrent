import SwiftUI

/// Vector rendering of the approved Logo #2 (Magnetic Vortex) for the in-app header.
struct BrandLogoView: View {
    var size: CGFloat = 30

    var body: some View {
        Canvas { ctx, canvasSize in
            let scale = min(canvasSize.width, canvasSize.height) / 1024.0
            ctx.scaleBy(x: scale, y: scale)

            // Background radial gradient
            let bgRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
            let bgGrad = Gradient(colors: [
                Color(red: 0.122, green: 0.098, blue: 0.149),
                Color(red: 0.051, green: 0.043, blue: 0.071)
            ])
            ctx.fill(
                Path(bgRect),
                with: .radialGradient(bgGrad, center: CGPoint(x: 512, y: 512), startRadius: 0, endRadius: 700)
            )

            // Arc 1 (Solar-Magenta)
            var arc1 = Path()
            arc1.move(to: CGPoint(x: 240, y: 460))
            arc1.addCurve(to: CGPoint(x: 640, y: 255), control1: CGPoint(x: 240, y: 260), control2: CGPoint(x: 460, y: 180))
            arc1.addCurve(to: CGPoint(x: 770, y: 565), control1: CGPoint(x: 765, y: 308), control2: CGPoint(x: 815, y: 445))
            arc1.addCurve(to: CGPoint(x: 512, y: 690), control1: CGPoint(x: 730, y: 670), control2: CGPoint(x: 615, y: 725))

            ctx.stroke(
                arc1,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.992, green: 0.878, blue: 0.278),
                        Color(red: 0.984, green: 0.443, blue: 0.522),
                        Color(red: 0.753, green: 0.149, blue: 0.827)
                    ]),
                    startPoint: CGPoint(x: 220, y: 200),
                    endPoint: CGPoint(x: 800, y: 720)
                ),
                style: StrokeStyle(lineWidth: 86, lineCap: .round)
            )

            // Arc 2 (Cyan-Indigo)
            var arc2 = Path()
            arc2.move(to: CGPoint(x: 784, y: 564))
            arc2.addCurve(to: CGPoint(x: 384, y: 769), control1: CGPoint(x: 784, y: 764), control2: CGPoint(x: 564, y: 844))
            arc2.addCurve(to: CGPoint(x: 254, y: 459), control1: CGPoint(x: 259, y: 716), control2: CGPoint(x: 209, y: 579))
            arc2.addCurve(to: CGPoint(x: 512, y: 334), control1: CGPoint(x: 294, y: 354), control2: CGPoint(x: 409, y: 299))

            ctx.stroke(
                arc2,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.220, green: 0.741, blue: 0.973),
                        Color(red: 0.506, green: 0.549, blue: 0.973)
                    ]),
                    startPoint: CGPoint(x: 800, y: 800),
                    endPoint: CGPoint(x: 220, y: 300)
                ),
                style: StrokeStyle(lineWidth: 86, lineCap: .round)
            )

            // Luminous Core
            ctx.fill(Path(ellipseIn: CGRect(x: 512 - 78, y: 512 - 78, width: 156, height: 156)), with: .color(.white))
            ctx.fill(Path(ellipseIn: CGRect(x: 512 - 44, y: 512 - 44, width: 88, height: 88)), with: .color(Color(red: 0.051, green: 0.043, blue: 0.071)))
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
    }
}
