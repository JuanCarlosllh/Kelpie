import KelpieCore
import SwiftUI

/// PRMaster's status glyphs, drawn on one 16-point grid so they share a line weight, in the foreground style.
struct StatusGlyphView: View {
    let glyph: StatusGlyph

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 16
            context.scaleBy(x: scale, y: scale)
            Pen(context: context).draw(glyph)
        }
    }
}

private struct Pen {
    let context: GraphicsContext

    func draw(_ glyph: StatusGlyph) {
        switch glyph {
        case .ready:
            ring()
            line(p(4.9, 8.3), p(7.1, 10.5), p(11.2, 5.8))
        case .behind:
            ring()
            line(p(8, 4.7), p(8, 11.1))
            line(p(5.4, 8.6), p(8, 11.2), p(10.6, 8.6))
        case .waiting:
            eye()
        case .pending:
            ring()
            line(p(8, 4.6), p(8, 8), p(10.7, 9.7))
        case .failing:
            ring()
            cross(at: p(8, 8), size: 4.6)
        case .conflicted:
            stroke(Path { $0.addLines([p(8, 1.9), p(14.5, 13.7), p(1.5, 13.7)]); $0.closeSubpath() })
            bang(top: 6.3, bottom: 9.4, dotAt: 11.7)
        case .draft:
            pencil()
        case .bot:
            robot()
        case .comments:
            bubble()
            dot(5.1, 6.7)
            dot(8, 6.7)
            dot(10.9, 6.7)
        case .merged, .closed:
            branches(isMerged: glyph == .merged)
        }
    }

    /// Merged joins the branch into its base. Closed leaves it beside the base, crossed out.
    private func branches(isMerged: Bool) {
        line(p(4.6, 5.1), p(4.6, 10.9))
        if isMerged {
            circles(p(4.6, 3.4), p(4.6, 12.6), p(11.6, 9.0))
            stroke(Path { $0.move(to: p(4.6, 5.1)); $0.addQuadCurve(to: p(9.9, 9.0), control: p(4.6, 9.0)) })
        } else {
            circles(p(4.6, 3.4), p(4.6, 12.6), p(11.6, 12.6))
            line(p(11.6, 7.6), p(11.6, 10.9))
            cross(at: p(11.6, 3.7), size: 3.4)
        }
    }

    private func p(_ across: CGFloat, _ down: CGFloat) -> CGPoint {
        CGPoint(x: across, y: down)
    }

    private func stroke(_ path: Path, width: CGFloat = 1.4) {
        context.stroke(path, with: .foreground, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private func fill(_ path: Path) {
        context.fill(path, with: .foreground)
    }

    private func dot(_ across: CGFloat, _ down: CGFloat, _ radius: CGFloat = 0.95) {
        fill(Path(ellipseIn: CGRect(x: across - radius, y: down - radius, width: radius * 2, height: radius * 2)))
    }

    private func line(_ points: CGPoint...) {
        stroke(Path { $0.addLines(points) })
    }

    private func ring() {
        stroke(Path(ellipseIn: CGRect(x: 1.7, y: 1.7, width: 12.6, height: 12.6)))
    }

    private func circles(_ centres: CGPoint...) {
        for centre in centres {
            stroke(Path(ellipseIn: CGRect(x: centre.x - 1.7, y: centre.y - 1.7, width: 3.4, height: 3.4)))
        }
    }

    private func cross(at centre: CGPoint, size: CGFloat) {
        let half = size / 2
        line(p(centre.x - half, centre.y - half), p(centre.x + half, centre.y + half))
        line(p(centre.x + half, centre.y - half), p(centre.x - half, centre.y + half))
    }

    private func bang(top: CGFloat, bottom: CGFloat, dotAt: CGFloat) {
        line(p(8, top), p(8, bottom))
        dot(8, dotAt, 0.9)
    }

    private func eye() {
        stroke(Path { eye in
            eye.move(to: p(1.2, 8))
            eye.addQuadCurve(to: p(14.8, 8), control: p(8, 1.4))
            eye.addQuadCurve(to: p(1.2, 8), control: p(8, 14.6))
            eye.closeSubpath()
        })
        dot(8, 8, 2.2)
    }

    private func pencil() {
        stroke(Path {
            $0.addLines([p(10.8, 2.4), p(13.6, 5.2), p(5.8, 13.0), p(2.4, 13.6), p(3.0, 10.2)])
            $0.closeSubpath()
        })
        line(p(9.3, 3.9), p(12.1, 6.7))
    }

    private func robot() {
        dot(8, 1.8, 1.3)
        line(p(8, 3), p(8, 5))
        stroke(Path(roundedRect: CGRect(x: 2.7, y: 5, width: 10.6, height: 9.3), cornerRadius: 2.6))
        fill(Path(roundedRect: CGRect(x: 0.6, y: 8, width: 1.6, height: 3.4), cornerRadius: 0.6))
        fill(Path(roundedRect: CGRect(x: 13.8, y: 8, width: 1.6, height: 3.4), cornerRadius: 0.6))
        dot(6, 9.1, 1.1)
        dot(10, 9.1, 1.1)
        stroke(Path { $0.addLines([p(6.4, 11.9), p(9.6, 11.9)]) }, width: 1.2)
    }

    /// A speech bubble with its tail at the lower left.
    private func bubble() {
        stroke(Path { bubble in
            bubble.move(to: p(4.7, 2.3))
            bubble.addLine(to: p(11.3, 2.3))
            bubble.addQuadCurve(to: p(14.3, 5.3), control: p(14.3, 2.3))
            bubble.addLine(to: p(14.3, 8.1))
            bubble.addQuadCurve(to: p(11.3, 11.1), control: p(14.3, 11.1))
            bubble.addLine(to: p(7.6, 11.1))
            bubble.addLine(to: p(4.2, 14.0))
            bubble.addLine(to: p(4.6, 11.1))
            bubble.addQuadCurve(to: p(1.7, 8.1), control: p(1.7, 11.1))
            bubble.addLine(to: p(1.7, 5.3))
            bubble.addQuadCurve(to: p(4.7, 2.3), control: p(1.7, 2.3))
            bubble.closeSubpath()
        })
    }
}
