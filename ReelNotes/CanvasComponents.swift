import SwiftUI
import UIKit

// MARK: - Dotted paper

/// The dotted moodboard background. Animatable so it stays in sync with the
/// content when the view springs back to center.
struct DotGridBackground: View, Animatable {
    var pan: CGSize
    var scale: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { AnimatablePair(AnimatablePair(pan.width, pan.height), scale) }
        set {
            pan = CGSize(width: newValue.first.first, height: newValue.first.second)
            scale = newValue.second
        }
    }

    var body: some View {
        Canvas { context, size in
            var spacing: CGFloat = 24 * scale
            while spacing < 14 { spacing *= 2 }
            let radius = max(0.8, min(1.6, 1.25 * scale))

            var startX = (size.width / 2 + pan.width).truncatingRemainder(dividingBy: spacing)
            if startX < 0 { startX += spacing }
            var startY = (size.height / 2 + pan.height).truncatingRemainder(dividingBy: spacing)
            if startY < 0 { startY += spacing }

            var dots = Path()
            var y = startY
            while y < size.height {
                var x = startX
                while x < size.width {
                    dots.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                    x += spacing
                }
                y += spacing
            }
            context.fill(dots, with: .color(Color(.systemGray3)))
        }
        .background(Color(.systemBackground))
    }
}

// MARK: - Pencil lines

/// A hand-drawn graphite line: a soft smudge, a main stroke and a grainy second pass.
struct PencilLine: View {
    let from: CGPoint
    let to: CGPoint
    let seed: UInt64

    var body: some View {
        ZStack {
            PencilStroke(from: from, to: to, seed: seed, wobble: 1)
                .stroke(Color.pencil.opacity(0.10), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
            PencilStroke(from: from, to: to, seed: seed, wobble: 1)
                .stroke(Color.pencil.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            PencilStroke(from: from, to: to, seed: seed &+ 0x51ED, wobble: 1.2)
                .stroke(Color.pencil.opacity(0.35), style: StrokeStyle(lineWidth: 0.8, lineCap: .round, dash: [9, 3, 2, 4]))
        }
    }
}

struct PencilStroke: Shape {
    var from: CGPoint
    var to: CGPoint
    var seed: UInt64
    var wobble: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let dx = to.x - from.x
        let dy = to.y - from.y
        let length = hypot(dx, dy)
        guard length > 1 else { return path }

        // Unit normal, used to bow the line slightly to one side.
        let nx = -dy / length
        let ny = dx / length
        var rng = SeededGenerator(seed: seed)
        let bend = max(-24, min(24, CGFloat.random(in: -0.07...0.07, using: &rng) * length * wobble))
        let secondBend = bend * CGFloat.random(in: 0.3...1.3, using: &rng)
        let jitter = CGFloat.random(in: -1.4...1.4, using: &rng) * wobble

        let c1 = CGPoint(x: from.x + dx * 0.33 + nx * bend, y: from.y + dy * 0.33 + ny * bend)
        let c2 = CGPoint(x: from.x + dx * 0.68 + nx * secondBend, y: from.y + dy * 0.68 + ny * secondBend)

        path.move(to: CGPoint(x: from.x + jitter, y: from.y - jitter))
        path.addCurve(to: CGPoint(x: to.x - jitter, y: to.y + jitter), control1: c1, control2: c2)
        return path
    }
}

// MARK: - Sticky note

struct StickyNoteView: View {
    let note: StickyNote
    var isLifted: Bool = false

    static let side: CGFloat = 150

    var body: some View {
        ZStack(alignment: .topLeading) {
            note.color.fill
            LinearGradient(colors: [.white.opacity(0.15), .black.opacity(0.05)], startPoint: .top, endPoint: .bottom)
            Text(note.text.isEmpty ? "Empty note" : note.text)
                .font(.system(size: 15))
                .foregroundStyle(Color.black.opacity(note.text.isEmpty ? 0.3 : 0.85))
                .lineLimit(9)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 12)
                .padding(.top, 16)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: Self.side, height: Self.side)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(alignment: .top) {
            // A strip of tape holding the note to the board.
            Rectangle()
                .fill(Color.white.opacity(0.55))
                .frame(width: 46, height: 14)
                .rotationEffect(.degrees(-note.tilt * 2))
                .offset(y: -6)
                .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
        }
        .shadow(color: .black.opacity(isLifted ? 0.28 : 0.15), radius: isLifted ? 14 : 3, x: 0, y: isLifted ? 10 : 2)
        .scaleEffect(isLifted ? 1.05 : 1)
        .rotationEffect(.degrees(note.tilt))
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: isLifted)
        .contentShape(Rectangle())
    }
}

// MARK: - The reel / post at the core

struct CoreCardView: View {
    let board: Board

    static func size(for board: Board) -> CGSize {
        guard let source = board.source else {
            return CGSize(width: 230, height: 150)
        }
        let width: CGFloat = 176
        let fallback = source.kind == .post ? 4.0 / 5.0 : 9.0 / 16.0
        let aspect = max(0.4, source.aspectRatio ?? fallback)
        let height = min(max(width / CGFloat(aspect), 150), 330)
        return CGSize(width: width, height: height)
    }

    var body: some View {
        let size = Self.size(for: board)
        if let source = board.source {
            reelCard(source, size: size)
        } else {
            ideaCard(size: size)
        }
    }

    private func reelCard(_ source: ReelSource, size: CGSize) -> some View {
        ZStack(alignment: .bottomLeading) {
            thumbnail(source)
            LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 3) {
                if let author = source.author {
                    Text(author)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                }
                if let caption = source.caption {
                    Text(caption)
                        .font(.caption2)
                        .lineLimit(2)
                        .opacity(0.9)
                }
            }
            .foregroundStyle(.white)
            .padding(10)
        }
        .frame(width: size.width - 12, height: size.height - 12)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .topTrailing) {
            Image(systemName: badgeSymbol(source.kind))
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(7)
                .background(.black.opacity(0.35), in: Circle())
                .padding(8)
        }
        .padding(6)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func thumbnail(_ source: ReelSource) -> some View {
        if let file = source.thumbnailFile, let image = ImageCache.shared.image(for: file) {
            Color.clear
                .overlay {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
        } else {
            LinearGradient(colors: [Color(.systemGray3), Color(.systemGray)], startPoint: .top, endPoint: .bottom)
                .overlay {
                    VStack(spacing: 8) {
                        Image(systemName: source.kind == .post ? "photo.on.rectangle" : "play.rectangle.fill")
                            .font(.system(size: 34))
                        Text(source.kind == .link ? (source.url.host ?? "Link") : "Instagram")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white.opacity(0.9))
                }
        }
    }

    private func badgeSymbol(_ kind: SourceKind) -> String {
        switch kind {
        case .reel: return "play.fill"
        case .post: return "square.on.square"
        case .link: return "link"
        }
    }

    private func ideaCard(size: CGSize) -> some View {
        Text(board.displayTitle)
            .font(.title3.weight(.bold))
            .multilineTextAlignment(.center)
            .foregroundStyle(.primary)
            .minimumScaleFactor(0.6)
            .padding(18)
            .frame(width: size.width, height: size.height)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.notesAccent, lineWidth: 2)
            )
            .shadow(color: .black.opacity(0.15), radius: 10, y: 5)
            .contentShape(Rectangle())
    }
}
