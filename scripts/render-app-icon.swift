import SwiftUI
import AppKit

struct Arch: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let radius = r.width / 2
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
        p.addArc(center: CGPoint(x: r.midX, y: r.minY + radius), radius: radius, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

struct Pane: View {
    let colors: [Color]
    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center)
        }
    }
}

struct Icon: View {
    var body: some View {
        let mint: [Color] = [Color(red: 0.62, green: 0.96, blue: 0.82), Color(red: 0.20, green: 0.72, blue: 0.58)]
        let teal: [Color] = [Color(red: 0.45, green: 0.80, blue: 0.95), Color(red: 0.16, green: 0.45, blue: 0.75)]
        let gold: [Color] = [Color(red: 1.0, green: 0.86, blue: 0.48), Color(red: 0.90, green: 0.58, blue: 0.16)]
        let night: [Color] = [Color(red: 0.32, green: 0.36, blue: 0.62), Color(red: 0.18, green: 0.20, blue: 0.42)]
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.12, green: 0.16, blue: 0.36), Color(red: 0.03, green: 0.05, blue: 0.14)], startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .fill(RadialGradient(colors: [Color(red: 0.30, green: 0.75, blue: 0.65).opacity(0.45), .clear], center: .init(x: 0.5, y: 0.95), startRadius: 0, endRadius: 520))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 4)
                )
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.45), radius: 24, y: 14)

            let w: CGFloat = 430, h: CGFloat = 560, gap: CGFloat = 16
            ZStack {
                Arch().fill(Color.white.opacity(0.92))
                    .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
                VStack(spacing: gap) {
                    HStack(spacing: gap) {
                        Pane(colors: mint)
                        Pane(colors: teal)
                    }
                    .frame(height: 250)
                    HStack(spacing: gap) {
                        Pane(colors: gold)
                        Pane(colors: mint)
                    }
                    .frame(height: 120)
                    HStack(spacing: gap) {
                        Pane(colors: night)
                        Pane(colors: teal)
                    }
                    .frame(height: 100)
                }
                .padding(.horizontal, 26)
                .padding(.top, 26)
                .padding(.bottom, 26)
                .frame(width: w, height: h)
                .mask(Arch().inset(by: 0).padding(26))
            }
            .frame(width: w, height: h)
            .offset(y: 30)
        }
        .frame(width: 1024, height: 1024)
    }
}

extension Arch: InsettableShape {
    func inset(by amount: CGFloat) -> some InsettableShape { self }
}

@MainActor func render() {
    let renderer = ImageRenderer(content: Icon())
    renderer.scale = 1
    guard let image = renderer.nsImage, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { fatalError("render failed") }
    try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
MainActor.assumeIsolated { render() }
