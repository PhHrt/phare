import AppKit
import LighthouseCore
import PhareUI
import SwiftUI

/// Ouvre l'app Calendrier. Aucune adresse ne mène de façon fiable à un jour précis : on ouvre l'app, c'est tout.
enum CalendarOpener {
    @MainActor static func open() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

/// Ouvre ce que `LHItemOpening` a décidé : le mail dans Mail, le rappel dans Rappels (ou l'app Rappels si le
/// système ne sait pas ouvrir l'adresse du rappel). Un appel mince ; la décision est testée dans LighthouseCore.
enum TaskOpener {
    @MainActor static func open(_ plan: LHOpenPlan) {
        if NSWorkspace.shared.open(plan.url) { return }
        guard let id = plan.fallbackBundleID,
            let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }
}

/// La frise d'aujourd'hui : journées entières en bandeau, échelle des heures, blocs à leur durée, repères
/// d'échéance et ligne « maintenant ». Les positions et hauteurs viennent du plan (`LHTimeline`).
struct TimelineView: View {
    let timeline: LHTimeline
    @Environment(\.phareTheme) private var theme

    private static let gutter: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !timeline.banner.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(timeline.banner.enumerated()), id: \.offset) { _, text in
                        HStack(spacing: 6) {
                            Circle().fill(theme.accent.opacity(0.7)).frame(width: 5, height: 5)
                            Text(text).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                        }
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(height: LHSizing.bannerLine, alignment: .leading)
                    }
                }
                .padding(.bottom, timeline.bodyHeight > 0 ? LHSizing.bannerGap : 0)
            }
            if timeline.bodyHeight > 0 { frieze.padding(.top, LHSizing.friezeInset) }
        }
    }

    private var frieze: some View {
        GeometryReader { geo in
            let width = max(geo.size.width - Self.gutter, 40)
            ZStack(alignment: .topLeading) {
                ForEach(Array(timeline.ticks.enumerated()), id: \.offset) { _, tick in
                    Text(tick.text)
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.38))
                        .frame(width: Self.gutter - 6, height: 12, alignment: .leading)
                        .offset(y: tick.y - 6)
                    Rectangle().fill(.white.opacity(0.07)).frame(width: width, height: 1)
                        .offset(x: Self.gutter, y: tick.y)
                }
                ForEach(Array(timeline.gaps.enumerated()), id: \.offset) { _, gap in
                    gapView(gap, width: width)
                }
                ForEach(timeline.blocks) { block in
                    blockView(block, width: width)
                }
                ForEach(timeline.marks) { mark in
                    markView(mark)
                }
                if let nowY = timeline.nowY {
                    Circle().fill(theme.late).frame(width: 6, height: 6).offset(x: Self.gutter - 3, y: nowY - 3)
                    Rectangle().fill(theme.late.opacity(0.85)).frame(width: width, height: 1)
                        .offset(x: Self.gutter, y: nowY)
                }
            }
        }
        .frame(height: timeline.bodyHeight)
    }

    /// Plage d'heures vides resserrée : sa durée, puis un filet pointillé.
    private func gapView(_ gap: LHTimeGap, width: CGFloat) -> some View {
        HStack(spacing: 6) {
            Text(gap.text)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.4))
                .lineLimit(1)
                .fixedSize()
            Line()
                .stroke(.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                .frame(height: 1)
        }
        .frame(width: width, height: gap.height)
        .offset(x: Self.gutter, y: gap.y)
    }

    @ViewBuilder
    private func blockView(_ block: LHTimeBlock, width: CGFloat) -> some View {
        let column = width / CGFloat(max(block.columns, 1))
        let tint: Color = block.isPortalBlock ? .white : theme.accent
        Button {
            if block.opensCalendar { CalendarOpener.open() }
        } label: {
            HStack(spacing: 0) {
                Rectangle().fill(tint.opacity(block.isPortalBlock ? 0.25 : 0.9)).frame(width: 2)
                VStack(alignment: .leading, spacing: 1) {
                    Text(block.title)
                        .font(.system(size: 11.5, weight: block.isPortalBlock ? .regular : .semibold))
                        .foregroundStyle(.white.opacity(block.isPortalBlock ? 0.65 : 0.95))
                        .lineLimit(1)
                    if block.height >= 34 {
                        Text([block.timeText, block.place].compactMap { $0 }.joined(separator: " · "))
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 6)
                Spacer(minLength: 0)
            }
            .frame(width: column - 2, height: block.height, alignment: .topLeading)
            .background(tint.opacity(block.isPortalBlock ? 0.05 : 0.2), in: RoundedRectangle(cornerRadius: 4))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: Self.gutter + column * CGFloat(block.column), y: block.y)
    }

    @ViewBuilder
    private func markView(_ mark: LHTimeMark) -> some View {
        if let task = mark.task, let plan = LHItemOpening.plan(for: task) {
            Button {
                TaskOpener.open(plan)
            } label: {
                markLabel(mark).contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .offset(x: Self.gutter + 4, y: mark.y - 7)
        } else {
            markLabel(mark).offset(x: Self.gutter + 4, y: mark.y - 7)
        }
    }

    private func markLabel(_ mark: LHTimeMark) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "diamond.fill").font(.system(size: 6)).foregroundStyle(theme.accent)
            Text("\(mark.timeText) \(mark.title)")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
        }
        .padding(.horizontal, 5)
        .frame(height: 14)
        .background(.black.opacity(0.55), in: Capsule())
        .fixedSize()
    }
}

/// Un trait horizontal (pour le pointillé).
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}
