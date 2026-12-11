import PhareCore
import SwiftUI

/// Réunion en cours ou suivante, et prochain vol.
struct TodayColumn: View {
    @Environment(IslandModel.self) private var model
    let column: GeneralLayout.Column

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            VStack(alignment: .leading, spacing: 8) {
                if column.shows(.meeting), let event = model.agendaEvent {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                        HStack(spacing: 6) {
                            Text(Agenda.countdown(to: event, now: ctx.date))
                                .font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                            if let url = event.meetingURL {
                                Button("Rejoindre") { NSWorkspace.shared.open(url) }
                                    .buttonStyle(.bordered).controlSize(.mini)
                            }
                        }
                    }
                    .help(event.calendar.isEmpty ? event.title : "\(event.title) · \(event.calendar)")
                }
                if column.shows(.flight), Prefs.flightWeather, let flight = model.flight {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Image(systemName: "airplane").font(.system(size: 11, weight: .semibold)).foregroundStyle(
                                .secondary)
                            Text(
                                String(
                                    localized:
                                        "Vol \(FlightWeather.whenLabel(start: flight.start, end: flight.end, now: ctx.date))"
                                )
                            )
                            .font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Circle().fill(FlightWeatherRow.tint(flight.briefing?.verdict)).frame(width: 6, height: 6)
                            Text(FlightWeatherRow.verdictLabel(flight) + " · " + FlightWeatherRow.detail(flight))
                                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                    .help(FlightWeatherRow.tooltip(flight))
                }
            }
        }
    }
}
