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
        ZStack(alignment: .leading) {
            shape.fill(.black.opacity(0.55)).offset(x: 2, y: height * 0.05).blur(radius: 4)
            shape.fill(color)
            shape.stroke(Color.black.opacity(0.28), lineWidth: height * 0.08).clipShape(shape)
            shape.stroke(Palette.cream, style: StrokeStyle(lineWidth: height * 0.021, lineCap: .round, dash: [height * 0.066, height * 0.06]))
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(text)
    }
}

/// A woven cloth label. All panels of the interface use it.
struct Label: ViewModifier {
    @Environment(\.scale) private var k
    var tint: Color = Palette.ochre
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 7 * k)
                    .fill(Palette.ink.opacity(0.98))
                    .shadow(color: .black.opacity(0.5), radius: 18 * k, y: 8 * k)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 3 * k)
                    .strokeBorder(tint.opacity(0.75), style: StrokeStyle(lineWidth: 2 * k, lineCap: .round, dash: [8 * k, 7 * k]))
                    .padding(8 * k)
                    .allowsHitTesting(false)
            )
    }
}

struct RootView: View {
    @ObservedObject var session: Session

    var body: some View {
        GeometryReader { space in
            ZStack {
                if session.phase == .menu {
                    Palette.ink.opacity(0.66).onTapGesture { session.finishNaming() }
                    MenuView(session: session)
                    if session.showsGuide { GuideView(session: session) }
                    if session.showsMusic { MusicView(session: session) }
                } else {
                    VStack(spacing: 0) {
                        ScoreStrip(session: session).frame(height: Layout.strip(space.size))
                        Spacer(minLength: 0)
                    }
                    MessageView(session: session)
                }
            }
            .frame(width: space.size.width, height: space.size.height)
            .environment(\.scale, Layout.scale(space.size))
        }
        .foregroundStyle(Palette.cream)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: Menu

struct MenuView: View {
    @ObservedObject var session: Session
    @Environment(\.scale) private var k

    var body: some View {
        VStack(spacing: 44 * k) {
            HStack(alignment: .center, spacing: 72 * k) {
                VStack(alignment: .leading, spacing: 0) {
                    Applique(text: "Loose", color: Dye.all[0].color, height: 96 * k)
                    Applique(text: "Threads", color: Dye.all[1].color, height: 96 * k).padding(.top, 20 * k)
                    VStack(alignment: .leading, spacing: 14 * k) {
                        Choice(title: "Mode", options: [("Plain", false), ("Fancy", true)], value: $session.fancy)
                        Choice(title: "Match", options: MatchLength.allCases.map { ($0.title, $0) }, value: $session.length)
                        Choice(title: "Bots", options: Bot.Level.allCases.map { ($0.title, $0) }, value: $session.botLevel)
                    }
                    .padding(.top, 40 * k)
                    Text(session.notice ?? prompt)
                        .font(Type.body(18 * k))
                        .lineSpacing(5 * k)
                        .foregroundStyle(session.notice == nil ? Palette.soft : Palette.ochre)
                        .frame(height: 84 * k, alignment: .topLeading)
                        .padding(.top, 26 * k)
                    startButton.padding(.top, 14 * k)
                }
                .frame(width: 420 * k, alignment: .leading)
                // A soft shade keeps the text clear when threads pass behind it.
                .background(Palette.ink.opacity(0.85).padding(-26 * k).blur(radius: 26 * k))

                VStack(spacing: 0) {
                    ForEach(session.seats.indices, id: \.self) { i in
                        SeatRow(session: session, seat: i)
                        if i < 5 {
                            Rectangle().fill(Palette.cream.opacity(0.09)).frame(height: 1).padding(.horizontal, 36 * k)
                        }
                    }
                }
                .padding(.vertical, 20 * k)
                .frame(width: 680 * k)
                .modifier(Label())
            }
            HStack(spacing: 16 * k) {
                Button("Button guide") { session.finishNaming(); session.showsGuide = true }
                Button(session.musicOn ? "Music: \(session.track.title)" : "Music: Off") { session.finishNaming(); session.showsMusic = true }
                Button(session.soundOn ? "Sound on" : "Sound off") { session.soundOn.toggle() }
                Button("Full screen") { NSApp.keyWindow?.toggleFullScreen(nil) }
            }
            .buttonStyle(Quiet())
        }
        .padding(.top, 16 * k)
    }

    private var startButton: some View {
        Button { session.startMatch() } label: {
            HStack(spacing: 18 * k) {
                Text("Start to sew").font(Type.slab(30 * k))
                Text("Space").font(Type.body(17 * k, heavy: true)).opacity(0.65)
            }
            .frame(width: 420 * k, height: 78 * k)
            .foregroundStyle(Palette.ink)
            .background(RoundedRectangle(cornerRadius: 7 * k).fill(Palette.ochre))
        }
        .buttonStyle(.plain)
    }

    private var prompt: String {
        if let c = session.capture { return "Press the \(c.left ? "left" : "right") key for \(session.name(ofSeat: c.seat)). Escape cancels." }
        if session.naming != nil { return "Type a name of up to \(Seat.nameLimit) characters. Press Return to save it." }
        let mode = session.fancy ? "Collect buttons for special effects." : "This mode has no buttons."
        return "\(mode) The first player with \(session.plannedTarget) points and a lead of 2 wins."
    }
}

struct SeatRow: View {
    @ObservedObject var session: Session
    @Environment(\.scale) private var k
    var seat: Int

    var body: some View {
        let dye = Dye.all[seat]
        let role = session.seats[seat].role
        HStack(spacing: 0) {
            Spool(color: dye.color, size: 44 * k).opacity(role == .off ? 0.4 : 1).frame(width: 66 * k, alignment: .leading)
            NameTag(session: session, seat: seat, dim: role == .off)
                .frame(width: 142 * k, alignment: .leading)
                .padding(.trailing, 10 * k)
            HStack(spacing: 2 * k) {
                ForEach(Seat.Role.allCases, id: \.self) { r in
                    Button { session.setRole(r, seat: seat) } label: {
                        Text(r.rawValue)
                            .font(Type.body(18 * k, heavy: r == role))
                            .fixedSize()
                            .frame(width: 76 * k, height: 42 * k)
                            .foregroundStyle(r == role ? Palette.cream : Palette.soft.opacity(0.85))
                            .background(RoundedRectangle(cornerRadius: 6 * k).fill(Palette.cream.opacity(r == role ? 0.17 : 0)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
            if role == .person {
                HStack(spacing: 10 * k) { keyCap(left: true); keyCap(left: false) }
            }
        }
        .padding(.horizontal, 36 * k)
        .frame(height: 88 * k)
    }

    private func keyCap(left: Bool) -> some View {
        let waits = session.capture == Capture(seat: seat, left: left)
        let key = left ? session.seats[seat].left : session.seats[seat].right
        return Button { session.beginCapture(seat: seat, left: left) } label: {
            Text(waits ? "Press" : key.label)
                .font(Type.body((waits || key.label.count > 2 ? 16 : 22) * k, heavy: true))
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 5 * k)
                .frame(width: 66 * k, height: 50 * k)
                .foregroundStyle(waits ? Palette.ink : Palette.cream)
                .background(RoundedRectangle(cornerRadius: 7 * k).fill(waits ? Palette.ochre : Palette.cream.opacity(0.13)))
                .overlay(alignment: .bottom) { Rectangle().fill(.black.opacity(0.3)).frame(height: 3 * k).padding(.horizontal, 4 * k) }
        }
        .buttonStyle(.plain)
        .help(left ? "Change the left key" : "Change the right key")
        .accessibilityLabel("\(left ? "Left" : "Right") key: \(key.label)")
    }
}

/// The name of a player. A click changes it into a text field.
struct NameTag: View {
    @ObservedObject var session: Session
    @Environment(\.scale) private var k
    @FocusState private var focused: Bool
    var seat: Int
    var dim: Bool

    var body: some View {
        let edits = session.naming == seat
        let color = Dye.all[seat].color.opacity(dim && !edits ? 0.55 : 1)
        Group {
            if edits {
                TextField("", text: $session.draft, prompt: Text(Dye.all[seat].name))
                    .textFieldStyle(.plain)
                    .font(Type.slab(size(of: session.draft)))
                    .focused($focused)
                    .onAppear { focused = true }
                    .onChange(of: focused) { _, now in if !now && session.naming == seat { session.finishNaming() } }
                    .onChange(of: session.draft) { _, text in
                        if text.count > Seat.nameLimit { session.draft = String(text.prefix(Seat.nameLimit)) }
                    }
                    .accessibilityLabel("Name of player \(seat + 1)")
            } else {
                Button { session.beginNaming(seat: seat) } label: {
                    Text(session.name(ofSeat: seat))
                        .font(Type.slab(size(of: session.name(ofSeat: seat))))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 46 * k)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Change the name")
                .accessibilityLabel("Name: \(session.name(ofSeat: seat))")
            }
        }
        .foregroundStyle(color)
        .frame(height: 46 * k)
        .overlay(alignment: .bottom) {
            // The stitched line shows that the name can change.
            Seam().stroke(edits ? Palette.ochre : Palette.cream.opacity(0.28),
                          style: StrokeStyle(lineWidth: (edits ? 2.4 : 1.6) * k, lineCap: .round, dash: [5 * k, 5 * k]))
                .frame(height: 2 * k)
        }
    }

    /// Long names get a smaller font, so that the full name stays visible.
    private func size(of text: String) -> CGFloat {
        let font = NSFont(name: "Rockwell-Bold", size: 29) ?? .boldSystemFont(ofSize: 29)
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        return 29 * k * min(1, 134 / max(width, 1))
    }
}

struct Seam: Shape {
    func path(in rect: CGRect) -> Path {
        Path { $0.move(to: CGPoint(x: rect.minX, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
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
    @Environment(\.scale) private var k

    var body: some View {
        HStack(spacing: 0) {
            Text(title).font(Type.body(19 * k)).foregroundStyle(Palette.soft).frame(width: 84 * k, alignment: .leading)
            HStack(spacing: 2 * k) {
                ForEach(options, id: \.0) { name, option in
                    Button { value = option } label: {
                        Text(name)
                            .font(Type.body(19 * k, heavy: option == value))
                            .fixedSize()
                            .padding(.horizontal, 18 * k).frame(height: 44 * k)
                            .foregroundStyle(option == value ? Palette.ink : Palette.cream.opacity(0.85))
                            .background(RoundedRectangle(cornerRadius: 6 * k).fill(option == value ? Palette.cream : .clear))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4 * k)
            .background(RoundedRectangle(cornerRadius: 9 * k).fill(Palette.ink.opacity(0.9)))
        }
    }
}

struct Quiet: ButtonStyle {
    @Environment(\.scale) private var k
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Type.body(18 * k))
            .fixedSize()
            .padding(.horizontal, 24 * k).frame(height: 50 * k)
            .background(RoundedRectangle(cornerRadius: 7 * k).fill(Palette.ink.opacity(configuration.isPressed ? 1 : 0.85)))
            .contentShape(Rectangle())
    }
}

/// The list of songs. A click plays the song immediately, so the player can compare them.
struct MusicView: View {
    @ObservedObject var session: Session
    @Environment(\.scale) private var k

    var body: some View {
        ZStack {
            Color.black.opacity(0.62).onTapGesture { session.showsMusic = false }
            VStack(alignment: .leading, spacing: 12 * k) {
                HStack {
                    Text("Music").font(Type.slab(38 * k))
                    Spacer()
                    Button("Close") { session.showsMusic = false }.buttonStyle(Quiet())
                }
                .padding(.bottom, 14 * k)
                ForEach(Array(Track.allCases.enumerated()), id: \.element) { i, track in
                    row(track.title, track.mood, Dye.all[i].color, selected: session.musicOn && session.track == track) {
                        session.track = track
                        session.musicOn = true
                    }
                }
                row("Off", "The game plays without music.", Dye.all[5].color, selected: !session.musicOn) { session.musicOn = false }
            }
            .padding(48 * k)
            .frame(width: 720 * k)
            .modifier(Label())
        }
    }

    private func row(_ title: String, _ detail: String, _ color: Color, selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 20 * k) {
                Spool(color: color, size: 44 * k)
                VStack(alignment: .leading, spacing: 3 * k) {
                    Text(title).font(Type.slab(25 * k)).foregroundStyle(selected ? Palette.ink : color)
                    Text(detail).font(Type.body(17 * k)).foregroundStyle(selected ? Palette.ink.opacity(0.8) : Palette.soft)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20 * k)
            .frame(height: 82 * k)
            .background(RoundedRectangle(cornerRadius: 7 * k).fill(selected ? Palette.cream : Palette.cream.opacity(0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Explains each button. The outline of a button tells who feels the effect.
struct GuideView: View {
    @ObservedObject var session: Session
    @Environment(\.scale) private var k

    var body: some View {
        ZStack {
            Color.black.opacity(0.62).onTapGesture { session.showsGuide = false }
            VStack(alignment: .leading, spacing: 32 * k) {
                HStack {
                    Text("Button guide").font(Type.slab(38 * k))
                    Spacer()
                    Button("Close") { session.showsGuide = false }.buttonStyle(Quiet())
                }
                HStack(alignment: .top, spacing: 36 * k) {
                    column("Round: for you", .me)
                    column("Scalloped: for rivals", .rivals)
                    column("Square: for everyone", .everyone)
                }
            }
            .padding(48 * k)
            .frame(width: 1190 * k)
            .modifier(Label())
        }
    }

    private func column(_ title: String, _ audience: Audience) -> some View {
        VStack(alignment: .leading, spacing: 24 * k) {
            Text(title).font(Type.body(21 * k, heavy: true)).foregroundStyle(audience.color)
            ForEach(Notion.allCases.filter { $0.audience == audience }, id: \.self) { n in
                HStack(spacing: 18 * k) {
                    NotionBadge(notion: n, size: 54 * k)
                    VStack(alignment: .leading, spacing: 3 * k) {
                        Text(n.title).font(Type.body(20 * k, heavy: true))
                        Text(n.summary).font(Type.body(16.5 * k)).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(minHeight: 60 * k)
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
    @Environment(\.scale) private var k

    var body: some View {
        HStack(spacing: 0) {
            ForEach(session.standings) { s in
                let dye = Dye.all[s.dye]
                HStack(spacing: 12 * k) {
                    Spool(color: dye.color, size: 48 * k)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 6 * k) {
                            Text(s.name).font(Type.body(18 * k, heavy: true)).foregroundStyle(dye.color)
                                .lineLimit(1).minimumScaleFactor(0.6)
                            if s.bot { Text("bot").font(Type.body(15 * k)).foregroundStyle(Palette.soft).fixedSize() }
                        }
                        HStack(spacing: 10 * k) {
                            Text("\(s.score)").font(Type.slab(38 * k)).monospacedDigit()
                                .contentTransition(.numericText(value: Double(s.score)))
                            HStack(spacing: 3 * k) {
                                ForEach(Array(s.timers.enumerated()), id: \.offset) { _, t in
                                    NotionBadge(notion: t.notion, size: 23 * k, fraction: t.fraction)
                                }
                            }
                        }
                        .fixedSize()
                        .frame(height: 44 * k)
                    }
                }
                .padding(.trailing, 14 * k)
                .frame(maxWidth: 210 * k, alignment: .leading)
                .opacity(s.alive ? 1 : 0.38)
                .animation(.spring(duration: 0.3), value: s.score)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3 * k) {
                Text("First to \(session.target)").font(Type.slab(26 * k))
                Text("with a lead of 2").font(Type.body(16 * k)).foregroundStyle(Palette.soft)
            }
            .fixedSize()
        }
        .padding(.horizontal, 40 * k)
        .padding(.top, 22 * k)
    }
}

struct MessageView: View {
    @ObservedObject var session: Session
    @Environment(\.scale) private var k

    var body: some View {
        switch session.phase {
        case .ready: bar("Threads ready", [("Space", "start"), ("Esc", "menu")])
        case .paused: card("Paused", "The needles wait for you.", [("Space", "continue"), ("Esc", "menu")])
        case .roundOver:
            bar(session.survivor.map { "\(name($0)) wins the round" } ?? "Nobody survived",
                [("Space", "next round"), ("Esc", "menu")], tint: session.survivor.map(color))
        case .matchOver:
            let winner = session.match.winner ?? 0
            card("\(name(winner)) wins the match", "Final score: \(session.match.scores[winner]) points", [("Space", "menu")], tint: color(winner))
        case .menu, .playing: EmptyView()
        }
    }

    private func name(_ player: Int) -> String { session.name(of: player) }
    private func color(_ player: Int) -> Color { Dye.all[session.dye(of: player)].color }

    /// A low bar at the lower edge. It stays below the area where the needles start, so it covers no needle.
    private func bar(_ title: String, _ keys: [(String, String)], tint: Color? = nil) -> some View {
        VStack {
            Spacer()
            HStack(spacing: 44 * k) {
                Text(title).font(Type.slab(32 * k)).foregroundStyle(tint ?? Palette.cream)
                hints(keys)
            }
            .fixedSize()
            .padding(.horizontal, 44 * k)
            .frame(height: 88 * k)
            .modifier(Label(tint: tint ?? Palette.ochre))
            .padding(.bottom, 26 * k)
        }
    }

    private func card(_ title: String, _ detail: String, _ keys: [(String, String)], tint: Color? = nil) -> some View {
        VStack(spacing: 16 * k) {
            Text(title).font(Type.slab(46 * k)).foregroundStyle(tint ?? Palette.cream)
            Text(detail).font(Type.body(21 * k)).foregroundStyle(Palette.soft)
            hints(keys).padding(.top, 10 * k)
        }
        .padding(.horizontal, 72 * k).padding(.vertical, 48 * k)
        .modifier(Label(tint: tint ?? Palette.ochre))
    }

    private func hints(_ keys: [(String, String)]) -> some View {
        HStack(spacing: 30 * k) {
            ForEach(keys, id: \.0) { key, action in
                HStack(spacing: 11 * k) {
                    Text(key).font(Type.body(18 * k, heavy: true)).padding(.horizontal, 15 * k).frame(height: 38 * k)
                        .background(RoundedRectangle(cornerRadius: 6 * k).fill(Palette.cream.opacity(0.15)))
                    Text(action).font(Type.body(20 * k))
                }
            }
        }
    }
}
