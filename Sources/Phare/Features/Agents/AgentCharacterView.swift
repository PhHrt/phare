import PhareCore
import SwiftUI

/// Petit personnage dessiné en formes SwiftUI : il cligne des yeux et change d'expression
/// selon l'humeur (voir AgentMood). Dessin maison, sans illustration tierce.
struct AgentCharacterView: View {
    let mood: AgentMood

    var body: some View {
        // Deux images par clignement (yeux fermés, puis rouverts), rien entre les deux : l'ancien balancement à
        // 15 images par seconde coûtait ≈ 4 points de processeur tant qu'un agent travaillait.
        TimelineView(BlinkSchedule()) { context in
            let blinking = BlinkSchedule.isBlinking(at: context.date)

            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(tint(for: mood).gradient)
                    .frame(width: 22, height: 18)
                HStack(spacing: 5) {
                    Capsule().frame(width: 3.5, height: blinking ? 1 : 5)
                    Capsule().frame(width: 3.5, height: blinking ? 1 : 5)
                }
                .foregroundStyle(.black.opacity(0.85))
                .offset(y: -1.5)
                mouth
                    .offset(y: 4)
            }
            .animation(.spring(duration: 0.35), value: mood)
        }
        .frame(width: 24, height: 22)
    }

    @ViewBuilder
    private var mouth: some View {
        switch mood {
        case .happy:
            Smile(curvature: 3).stroke(.black.opacity(0.85), lineWidth: 1.3).frame(width: 9, height: 4)
        case .curious:
            Circle().stroke(.black.opacity(0.85), lineWidth: 1.2).frame(width: 4, height: 4)
        case .focused:
            Capsule().fill(.black.opacity(0.7)).frame(width: 6, height: 1.4)
        case .idle:
            Smile(curvature: 1.5).stroke(.black.opacity(0.6), lineWidth: 1.1).frame(width: 6, height: 2.5)
        }
    }

    private func tint(for mood: AgentMood) -> Color {
        switch mood {
        case .idle: .gray
        case .focused: .cyan
        case .curious: .orange
        case .happy: .green
        }
    }
}

private struct Smile: Shape {
    let curvature: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.maxY + curvature))
        return p
    }
}

/// Horloge du clignement : un battement toutes les 3,8 s, yeux fermés 0,14 s. Seules ces deux dates par cycle
/// réveillent la vue.
struct BlinkSchedule: TimelineSchedule {
    static let period: TimeInterval = 3.8
    static let closed: TimeInterval = 0.14

    static func isBlinking(at date: Date) -> Bool {
        date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) < closed
    }

    func entries(from startDate: Date, mode: Mode) -> AnyIterator<Date> {
        let t0 = startDate.timeIntervalSinceReferenceDate
        var cycle = (t0 / Self.period).rounded(.down)
        var pending: [Date] = [startDate]
        // Démarrage en plein clignement : les yeux se rouvrent à la fin de celui-ci, pas au cycle suivant.
        let inCycle = t0 - cycle * Self.period
        if inCycle < Self.closed {
            pending.append(Date(timeIntervalSinceReferenceDate: cycle * Self.period + Self.closed))
        }
        return AnyIterator {
            if pending.isEmpty {
                cycle += 1
                let start = cycle * Self.period
                pending = [
                    Date(timeIntervalSinceReferenceDate: start),
                    Date(timeIntervalSinceReferenceDate: start + Self.closed),
                ]
            }
            return pending.removeFirst()
        }
    }
}
