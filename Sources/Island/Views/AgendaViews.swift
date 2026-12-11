import AppKit
import IslandCore
import SwiftUI

/// Un rappel du jour : un clic sur le rond le coche dans l'app Rappels.
struct AgendaTaskRow: View {
    @Environment(IslandModel.self) private var model
    let task: AgendaTask
    @State private var checked = false

    var body: some View {
        let overdue = Agenda.isOverdue(task, now: Date())
        HStack(spacing: 8) {
            Button {
                checked = true
                // Laisse voir la coche avant que la ligne disparaisse.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.completeTask(task) }
            } label: {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
                    .foregroundStyle(checked ? .green : .secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .frame(width: 18)
            .help("Marquer comme fait dans Rappels")
            Text(task.title)
                .font(.system(size: 12))
                .strikethrough(checked)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 6)
            Text(dueLabel(overdue: overdue))
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(overdue ? .orange : .secondary)
                .lineLimit(1)
        }
        .help(task.list.isEmpty ? task.title : "\(task.title) · \(task.list)")
    }

    private func dueLabel(overdue: Bool) -> String {
        guard let due = task.due else { return "" }
        if task.hasTime && !Calendar.current.isDateInToday(due) || (!task.hasTime && overdue) {
            return overdue ? String(localized: "en retard") : ""
        }
        return task.hasTime ? due.formatted(date: .omitted, time: .shortened) : String(localized: "aujourd'hui")
    }
}
