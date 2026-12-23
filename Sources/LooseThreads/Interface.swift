import AppKit
import CoreText
import LooseThreadsCore
import SwiftUI

/// Text outlines as a shape, so that the title can have real stitches along its edge.
struct Lettering: Shape {
    var text: String
    var font = "Rockwell-Bold"

    func path(in rect: CGRect) -> Path {
        let ctFont = CTFontCreateWithName(font as CFString, 200, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: ctFont, .kern: 7]))
        let outline = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var points = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &points)
            for (g, p) in zip(glyphs, points) {
                if let glyph = CTFontCreatePathForGlyph(ctFont, g, nil) {
                    outline.addPath(glyph, transform: CGAffineTransform(translationX: p.x, y: p.y))
                }
            }
        }
        let box = outline.boundingBoxOfPath
        let scale = min(rect.width / box.width, rect.height / box.height)
        let fit = CGAffineTransform(translationX: rect.minX, y: rect.minY + box.height * scale)
            .scaledBy(x: scale, y: -scale)
            .translatedBy(x: -box.minX, y: -box.minY)
        return Path(outline).applying(fit)
    }
}

/// A felt patch letter with a stitched edge.
struct Applique: View {
    var text: String
    var color: Color
    var height: CGFloat

    var body: some View {
        let shape = Lettering(text: text)
        ZStack {
            shape.fill(.black.opacity(0.55)).offset(x: 2, y: 4).blur(radius: 3)
            shape.fill(color)
            shape.stroke(Color.black.opacity(0.28), lineWidth: 6).clipShape(shape)
            shape.stroke(Palette.cream, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [5, 4.5]))
                .padding(0)
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(text)
    }
}

/// A woven cloth label. All panels of the interface use it.
struct Label: ViewModifier {
    var tint: Color = Palette.ochre
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(Palette.ink.opacity(0.93))
                    .shadow(color: .black.opacity(0.5), radius: 14, y: 6)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 2.5)
                    .strokeBorder(tint.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [6, 5]))
                    .padding(5)
            )
    }
}

struct RootView: View {
    @ObservedObject var session: Session

    var body: some View {
        ZStack {
            if session.phase == .menu {
                Palette.ink.opacity(0.45).ignoresSafeArea()
                MenuView(session: session)
                if session.showsGuide { GuideView(session: session) }
            } else {
                VStack(spacing: 0) {
                    ScoreStrip(session: session).frame(height: Renderer.topInset)
                    Spacer()
                }
                MessageView(session: session)
            }
        }
        .foregroundStyle(Palette.cream)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: Menu

struct MenuView: View {
    @ObservedObject var session: Session

    var body: some View {
        VStack(spacing: 26) {
            HStack(spacing: 22) {
                Applique(text: "Loose", color: Dye.all[0].color, height: 74).frame(width: 236)
                Applique(text: "Threads", color: Dye.all[1].color, height: 74).frame(width: 318)
            }
            VStack(spacing: 0) {
                ForEach(session.seats.indices, id: \.self) { i in
                    SeatRow(session: session, seat: i)
                    if i < 5 { Rectangle().fill(Palette.cream.opacity(0.09)).frame(height: 1).padding(.horizontal, 22) }
                }
            }
            .padding(.vertical, 12)
            .frame(width: 640)
            .modifier(Label())

            Text(session.notice ?? prompt)
                .font(Type.body(14))
                .foregroundStyle(session.notice == nil ? Palette.soft : Palette.ochre)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 5).fill(Palette.ink.opacity(0.85)))

            HStack(spacing: 26) {
                Choice(title: "Mode", options: [("Plain", false), ("Fancy", true)], value: $session.fancy)
                Choice(title: "Match", options: MatchLength.allCases.map { ($0.title, $0) }, value: $session.length)
            }

            HStack(spacing: 14) {
                Button("Button guide") { session.showsGuide = true }.buttonStyle(Quiet())
                Button { session.startMatch() } label: {
                    HStack(spacing: 12) {
                        Text("Start to sew").font(Type.slab(20))
                        Text("Space").font(Type.body(12, heavy: true)).opacity(0.65)
                    }
                    .padding(.horizontal, 28).padding(.vertical, 13)
                    .foregroundStyle(Palette.ink)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Palette.ochre))
                }
                .buttonStyle(.plain)
                Button(session.musicOn ? "Music on" : "Music off") { session.musicOn.toggle() }.buttonStyle(Quiet())
                Button(session.soundOn ? "Sound on" : "Sound off") { session.soundOn.toggle() }.buttonStyle(Quiet())
            }
        }
        .padding(30)
    }

    private var prompt: String {
        if let c = session.capture { return "Press the \(c.left ? "left" : "right") key for \(Dye.all[c.seat].name). Escape cancels." }
        let mode = session.fancy ? "Collect buttons for special effects." : "This mode has no buttons."
        return "\(mode) The first player with \(session.plannedTarget) points and a lead of 2 wins."
    }
}

struct SeatRow: View {
    @ObservedObject var session: Session
    var seat: Int

    var body: some View {
        let dye = Dye.all[seat]
        let role = session.seats[seat].role
        HStack(spacing: 0) {
            Spool(color: dye.color, size: 30).opacity(role == .off ? 0.4 : 1).frame(width: 46, alignment: .leading)
            Text(dye.name)
                .font(Type.slab(21))
                .foregroundStyle(dye.color.opacity(role == .off ? 0.5 : 1))
                .frame(width: 128, alignment: .leading)
            HStack(spacing: 2) {
                ForEach(Seat.Role.allCases, id: \.self) { r in
                    Button { session.setRole(r, seat: seat) } label: {
                        Text(r.rawValue)
                            .font(Type.body(13, heavy: r == role))
                            .frame(width: 58, height: 26)
                            .foregroundStyle(r == role ? Palette.cream : Palette.soft.opacity(0.75))
                            .background(RoundedRectangle(cornerRadius: 4).fill(Palette.cream.opacity(r == role ? 0.16 : 0)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
            if role == .person {
                HStack(spacing: 8) { keyCap(left: true); keyCap(left: false) }
            } else if role == .bot {
                Text("The computer steers").font(Type.body(13)).foregroundStyle(Palette.soft.opacity(0.8))
            }
        }
        .padding(.horizontal, 26)
        .frame(height: 50)
    }

    private func keyCap(left: Bool) -> some View {
        let waits = session.capture == Capture(seat: seat, left: left)
        let key = left ? session.seats[seat].left : session.seats[seat].right
        return Button { session.beginCapture(seat: seat, left: left) } label: {
            Text(waits ? "Press" : key.label)
                .font(Type.body(15, heavy: true))
                .frame(minWidth: 40).padding(.horizontal, 8).frame(height: 32)
                .foregroundStyle(waits ? Palette.ink : Palette.cream)
                .background(RoundedRectangle(cornerRadius: 5).fill(waits ? Palette.ochre : Palette.cream.opacity(0.12)))
                .overlay(alignment: .bottom) { Rectangle().fill(.black.opacity(0.3)).frame(height: 2).padding(.horizontal, 3) }
        }
        .buttonStyle(.plain)
        .help(left ? "Change the left key" : "Change the right key")
        .accessibilityLabel("\(left ? "Left" : "Right") key: \(key.label)")
    }
}

/// A spool of thread, seen from the side.
struct Spool: View {
    var color: Color
    var size: CGFloat
    var body: some View {
        Canvas { g, s in
            let w = s.width, h = s.height
            let wood = GraphicsContext.Shading.color(Color(red: 0.80, green: 0.62, blue: 0.42))
            g.fill(Path(roundedRect: CGRect(x: w * 0.08, y: 0, width: w * 0.84, height: h * 0.17), cornerRadius: 2), with: wood)
            g.fill(Path(roundedRect: CGRect(x: w * 0.08, y: h * 0.83, width: w * 0.84, height: h * 0.17), cornerRadius: 2), with: wood)
            let body = CGRect(x: w * 0.18, y: h * 0.17, width: w * 0.64, height: h * 0.66)
            g.fill(Path(body), with: .color(color))
            g.clip(to: Path(body))
            for i in 0 ..< 7 {
                var p = Path()
                let y = body.minY + body.height * (CGFloat(i) + 0.2) / 6
                p.move(to: CGPoint(x: body.minX, y: y + 2))
                p.addLine(to: CGPoint(x: body.maxX, y: y - 2))
                g.stroke(p, with: .color(.black.opacity(0.28)), lineWidth: 1)
            }
        }
        .frame(width: size, height: size)
    }
}

struct Choice<Value: Equatable>: View {
    var title: String
    var options: [(String, Value)]
    @Binding var value: Value

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(Type.body(14)).foregroundStyle(Palette.soft)
            HStack(spacing: 2) {
                ForEach(options, id: \.0) { name, option in
                    Button { value = option } label: {
                        Text(name)
                            .font(Type.body(14, heavy: option == value))
                            .padding(.horizontal, 14).frame(height: 30)
                            .foregroundStyle(option == value ? Palette.ink : Palette.cream.opacity(0.8))
                            .background(RoundedRectangle(cornerRadius: 4).fill(option == value ? Palette.cream : .clear))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 6).fill(Palette.ink.opacity(0.9)))
        }
    }
}

struct Quiet: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Type.body(14))
            .padding(.horizontal, 15).frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 5).fill(Palette.ink.opacity(configuration.isPressed ? 1 : 0.85)))
    }
}

/// Explains each button. The outline of a button tells who feels the effect.
struct GuideView: View {
    @ObservedObject var session: Session

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture { session.showsGuide = false }
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Button guide").font(Type.slab(26))
                    Spacer()
                    Button("Close") { session.showsGuide = false }.buttonStyle(Quiet())
                }
                HStack(alignment: .top, spacing: 28) {
                    column("Round: for you", .me)
                    column("Scalloped: for rivals", .rivals)
                    column("Square: for everyone", .everyone)
                }
            }
            .padding(30)
            .frame(width: 860)
            .modifier(Label())
        }
    }

    private func column(_ title: String, _ audience: Audience) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(Type.body(15, heavy: true)).foregroundStyle(audience.color)
            ForEach(Notion.allCases.filter { $0.audience == audience }, id: \.self) { n in
                HStack(spacing: 12) {
                    NotionBadge(notion: n, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(n.title).font(Type.body(14, heavy: true))
                        Text(n.summary).font(Type.body(12.5)).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct NotionBadge: View {
    var notion: Notion
    var size: CGFloat
    var fraction: Double = 1

    var body: some View {
        ZStack {
            outline.fill(notion.audience.color)
            Image(systemName: notion.symbol).font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(Palette.ink)
            if fraction < 1 {
                Circle().trim(from: 0, to: fraction).stroke(Palette.cream, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(-3)
            }
        }
        .frame(width: size, height: size)
    }

    private var outline: AnyShape {
        switch notion.audience {
        case .me: return AnyShape(Circle())
        case .rivals: return AnyShape(Scallop())
        case .everyone: return AnyShape(RoundedRectangle(cornerRadius: size * 0.24))
        }
    }
}

struct Scallop: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        for i in 0 ... 90 {
            let t = CGFloat(i) / 90 * 2 * .pi
            let r = rect.width / 2 * (0.94 + 0.07 * cos(t * 10))
            let point = CGPoint(x: rect.midX + cos(t) * r, y: rect.midY + sin(t) * r)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }
}

// MARK: Match

struct ScoreStrip: View {
    @ObservedObject var session: Session

    var body: some View {
        HStack(spacing: 22) {
            ForEach(session.standings) { s in
                let dye = Dye.all[s.dye]
                HStack(spacing: 9) {
                    Spool(color: dye.color, size: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(s.bot ? "\(dye.name) (bot)" : dye.name).font(Type.body(12, heavy: true)).foregroundStyle(dye.color)
                        HStack(spacing: 9) {
                            Text("\(s.score)").font(Type.slab(25)).monospacedDigit().contentTransition(.numericText(value: Double(s.score)))
                            ForEach(Array(s.timers.enumerated()), id: \.offset) { _, t in
                                NotionBadge(notion: t.notion, size: 18, fraction: t.fraction)
                            }
                        }
                        .frame(height: 30)
                    }
                }
                .fixedSize()
                .opacity(s.alive ? 1 : 0.38)
                .animation(.spring(duration: 0.3), value: s.score)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text("First to \(session.target)").font(Type.slab(18))
                Text("with a lead of 2").font(Type.body(12)).foregroundStyle(Palette.soft)
            }
            .fixedSize()
        }
        .padding(.horizontal, 34)
        .padding(.top, 14)
    }
}

struct MessageView: View {
    @ObservedObject var session: Session

    var body: some View {
        switch session.phase {
        case .ready: card("Threads ready", "The dashes show the direction of each needle.", [("Space", "start"), ("Esc", "menu")], low: true)
        case .paused: card("Paused", "The needles wait for you.", [("Space", "continue"), ("Esc", "menu")])
        case .roundOver:
            card(session.survivor.map { "\(name($0)) wins the round" } ?? "Nobody survived", nil,
                 [("Space", "next round"), ("Esc", "menu")], tint: session.survivor.map(color), low: true)
        case .matchOver:
            let winner = session.match.winner ?? 0
            card("\(name(winner)) wins the match", "Final score: \(session.match.scores[winner]) points", [("Space", "menu")], tint: color(winner))
        case .menu, .playing: EmptyView()
        }
    }

    private func name(_ player: Int) -> String { Dye.all[session.dye(of: player)].name }
    private func color(_ player: Int) -> Color { Dye.all[session.dye(of: player)].color }

    private func card(_ title: String, _ detail: String?, _ keys: [(String, String)], tint: Color? = nil, low: Bool = false) -> some View {
        VStack {
            Spacer()
            VStack(spacing: 10) {
                Text(title).font(Type.slab(28)).foregroundStyle(tint ?? Palette.cream)
                if let detail { Text(detail).font(Type.body(14)).foregroundStyle(Palette.soft) }
                HStack(spacing: 18) {
                    ForEach(keys, id: \.0) { key, action in
                        HStack(spacing: 7) {
                            Text(key).font(Type.body(12, heavy: true)).padding(.horizontal, 9).frame(height: 24)
                                .background(RoundedRectangle(cornerRadius: 4).fill(Palette.cream.opacity(0.15)))
                            Text(action).font(Type.body(14))
                        }
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 38).padding(.vertical, 24)
            .modifier(Label(tint: tint ?? Palette.ochre))
            if low { Color.clear.frame(height: 58) } else { Spacer() }
        }
    }
}
