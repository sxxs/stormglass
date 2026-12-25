import SwiftUI
import StormglassModel

/// The glance panel. It draws its own glass, sizes itself and never changes size while values change;
/// only `expanded` and an app that stops responding change the height. The window around it is clear.
public struct PanelView: View {
    /// Clear space on every side of the glass, there for the shadow. The visible panel is inset by this much.
    /// The window needs no shadow of its own.
    public static let margin: CGFloat = 40

    let snapshot: Snapshot
    let expanded: Bool
    let stuck: [StuckApp]

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init(snapshot: Snapshot, expanded: Bool, stuck: [StuckApp] = []) {
        self.snapshot = snapshot; self.expanded = expanded; self.stuck = stuck
    }

    public var body: some View {
        let palette = Palette(dark: scheme == .dark, increasedContrast: contrast == .increased)
        let measured = snapshot.hasSettledRate
        VStack(alignment: .leading, spacing: Token.rowGap) {
            ForEach(Metric.allCases) { metric in
                Row(reading: snapshot[metric], othersMeasured: measured, expanded: expanded, palette: palette)
            }
            StuckRow(apps: stuck, palette: palette)
        }
        .padding(Token.padding)
        .overlay(alignment: .bottom) {
            ProgressLine(refinement: snapshot.refinement, palette: palette)
                .padding(.horizontal, Token.corner).padding(.bottom, 4)
        }
        .modifier(Surface(palette: palette, opaque: reduceTransparency))
        .padding(Self.margin)
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Stormglass")
    }
}

extension EnvironmentValues {
    /// Off for pictures rendered without a screen, where real glass stays empty. The renderer blurs the background itself.
    @Entry public var drawsGlass = true
}

/// The only layer of glass. Everything on it is a plain fill.
struct Surface: ViewModifier {
    let palette: Palette
    let opaque: Bool
    @Environment(\.drawsGlass) private var drawsGlass

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Token.corner, style: .continuous)
        ZStack {
            if opaque {
                content.background(palette.opaque, in: shape)
            } else if !drawsGlass {
                content.background(palette.veil, in: shape)
            } else {
                // The veil sits on untinted glass: tinting the glass itself turns it a dull grey over white.
                content.background(palette.veil, in: shape).glassEffect(.regular, in: shape)
            }
        }
        .overlay(shape.strokeBorder(palette.edge))
        .background { shadow(shape) }
    }

    /// Neither the glass nor the window server draws a visible shadow for a clear window. The panel's own area
    /// is cut out, as the shadow would darken the glass.
    private func shadow(_ shape: RoundedRectangle) -> some View {
        shape.fill(.black)
            .shadow(color: .black.opacity(palette.dark ? 0.42 : 0.26), radius: 15, y: 7)
            .mask {
                Rectangle().padding(-PanelView.margin)
                    .overlay(shape.blendMode(.destinationOut))
                    .compositingGroup()
            }
            .accessibilityHidden(true)
    }
}

private struct Row: View {
    let reading: Reading
    let othersMeasured: Bool
    let expanded: Bool
    let palette: Palette

    @State private var counter = SegmentCounter()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.drawsGlass) private var drawsGlass

    var body: some View {
        let text = RowText(reading, othersMeasured: othersMeasured)
        HStack(alignment: .top, spacing: 0) {
            badge.padding(.top, 2)
            instrument(text).padding(.leading, Token.badgeGap)
            who(text)
                .frame(width: Token.whoWidth, alignment: .leading)
                .padding(.leading, Token.columnGap)
        }
        .frame(height: expanded ? Token.rowHeightExpanded : Token.rowHeight, alignment: .top)
        .padding(Token.modulePadding)
        .background {
            let shape = RoundedRectangle(cornerRadius: Token.moduleCorner, style: .continuous)
            shape.fill(palette.module).overlay(shape.strokeBorder(palette.moduleEdge))
        }
        // A picture shows the first frame, in which the colours would still be on their way.
        .animation(reduceMotion || !drawsGlass ? nil : .easeOut(duration: 0.22), value: counter)
        .onChange(of: reading, initial: true) {
            counter.update(level: reading.level, confidence: reading.confidence)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.title)
        .accessibilityValue(text.spoken(expanded: expanded, hot: counter.isHot && reading.confidence == .settled))
    }

    private var provisional: Bool { reading.confidence == .provisional && !palette.increasedContrast }
    /// Provisional figures and names wear the quieter text colour, never less than that, so they stay readable.
    private var leading: Color { provisional ? palette.secondary : palette.text }

    private var badge: some View {
        // It lights up only once the figure has settled, so a first guess does not raise an alarm.
        let alight = counter.isHot && !provisional
        return Image(systemName: reading.metric.symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(alight ? palette.onHot : palette.text)
            .frame(width: Token.badge, height: Token.badge)
            .background(alight ? palette.hot : palette.badge, in: .circle)
    }

    private func instrument(_ text: RowText) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 0) {
                Text(text.title).font(Token.labelFont).foregroundStyle(palette.secondary)
                Spacer(minLength: 2)
                if let flow = text.flow {
                    direction(flow).foregroundStyle(palette.secondary).padding(.trailing, 4)
                }
                Text(text.value ?? "–").font(Token.valueFont)
                    .foregroundStyle(text.value == nil ? palette.secondary : leading)
            }
            .lineLimit(1)
            .frame(height: 16)
            LevelMeter(lit: counter.lit, hot: counter.isHot, palette: palette)
                .opacity(provisional ? 0.65 : 1)
            if expanded, let note = text.note {
                Text(note).font(Token.purposeFont).foregroundStyle(palette.secondary)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: LevelMeter.width, alignment: .leading)
    }

    /// Arrows are read at once for a network but are a riddle for a disk.
    @ViewBuilder private func direction(_ flow: Flow) -> some View {
        switch flow {
        case .down: Image(systemName: "arrow.down").font(.system(size: 9, weight: .bold))
        case .up: Image(systemName: "arrow.up").font(.system(size: 9, weight: .bold))
        case .read: Text("read").font(.system(size: 11, weight: .medium))
        case .write: Text("write").font(.system(size: 11, weight: .medium))
        }
    }

    @ViewBuilder private func who(_ text: RowText) -> some View {
        switch text.state {
        case .waiting: Color.clear
        case .unavailable: quiet("Not available")
        case .idle: quiet("Idle")
        case .unattributed: quiet("Unknown process")
        case .busy:
            VStack(alignment: .leading, spacing: 1) {
                name(text.top[0]).frame(height: 19)
                Text(text.detail(text.top[0]))
                    .font(Token.detailFont).foregroundStyle(palette.secondary)
                    .lineLimit(1).minimumScaleFactor(0.85).frame(height: 15)
                if expanded {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(text.top.dropFirst()) { use in runnerUp(use, text.metric) }
                    }
                    .padding(.top, 5)
                }
            }
        }
    }

    private func quiet(_ s: String) -> some View {
        Text(s).font(Token.nameFont.weight(.medium)).foregroundStyle(palette.secondary).frame(height: 19)
    }

    private func name(_ use: ProcessUse) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(use.name).font(Token.nameFont).foregroundStyle(leading)
                .lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.86)
            if use.count > 1 {
                Text("×\(use.count)").font(Token.detailFont).foregroundStyle(palette.secondary)
                    .fixedSize()
            }
        }
    }

    private func runnerUp(_ use: ProcessUse, _ metric: Metric) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(use.name).foregroundStyle(palette.text).lineLimit(1).truncationMode(.tail)
            Text(Format.share(use, of: metric)).foregroundStyle(palette.secondary).fixedSize()
        }
        .font(Token.detailFont)
        .frame(height: 15)
    }
}

