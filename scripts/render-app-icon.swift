import AppKit
import SwiftUI

struct Blade: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let shoulder = r.minY + r.height * 0.18
        p.move(to: CGPoint(x: r.minX + r.width * 0.08, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - r.width * 0.08, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: shoulder), control: CGPoint(x: r.maxX, y: r.minY))
        p.addCurve(
            to: CGPoint(x: r.midX, y: r.maxY),
            control1: CGPoint(x: r.maxX, y: r.minY + r.height * 0.62),
            control2: CGPoint(x: r.midX + r.width * 0.22, y: r.maxY - r.height * 0.06)
        )
        p.addCurve(
            to: CGPoint(x: r.minX, y: shoulder),
            control1: CGPoint(x: r.midX - r.width * 0.22, y: r.maxY - r.height * 0.06),
            control2: CGPoint(x: r.minX, y: r.minY + r.height * 0.62)
        )
        p.addQuadCurve(to: CGPoint(x: r.minX + r.width * 0.08, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct Glyph: View {
    private let window: CGFloat = 236
    private let bar: CGFloat = 30
    private let frame: CGFloat = 32

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .fill(.white.opacity(0.22))
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .strokeBorder(.white, lineWidth: frame)
                Rectangle().fill(.white).frame(width: bar)
                Rectangle().fill(.white).frame(height: bar)
            }
            .frame(width: window, height: window)
            Rectangle().fill(.white).frame(width: bar, height: 96)
            Blade().fill(.white).frame(width: 236, height: 262)
        }
    }
}

struct Icon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.36, green: 0.86, blue: 0.70), Color(red: 0.05, green: 0.47, blue: 0.47)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .fill(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center))
                )
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.35), radius: 20, y: 12)
            Glyph()
                .compositingGroup()
                .shadow(color: .black.opacity(0.18), radius: 10, y: 6)
                .rotationEffect(.degrees(-32))
                .offset(x: 10, y: 0)
        }
        .frame(width: 1024, height: 1024)
    }
}

@MainActor func render(to path: String) {
    let renderer = ImageRenderer(content: Icon())
    renderer.scale = 1
    guard let image = renderer.nsImage,
          let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:])
    else { fatalError("render failed") }
    try! png.write(to: URL(fileURLWithPath: path))
}

MainActor.assumeIsolated { render(to: CommandLine.arguments[1]) }
