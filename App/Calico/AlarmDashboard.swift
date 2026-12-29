import SwiftUI

enum AlarmTimeLabels {
    static func day(_ instant: Date, in zone: TimeZone) -> String {
        instant.formatted(Date.FormatStyle(timeZone: zone).weekday(.abbreviated).month(.abbreviated).day())
    }

    static func local(_ instant: Date, use24: Bool, in zone: TimeZone = .autoupdatingCurrent) -> String {
        "Your time · \(day(instant, in: zone)) · \(clockText(instant, zone, use24))"
    }
}

struct AlarmPreview: View {
    @Environment(\.timeZone) private var deviceZone
    @EnvironmentObject private var clock: UsefulTravelClockStore
    let instant: Date
    let city: String
    let zone: TimeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(city) · \(AlarmTimeLabels.day(instant, in: zone)) · \(clockText(instant, zone, clock.use24))")
                .font(.subheadline)
            Text(AlarmTimeLabels.local(instant, use24: clock.use24, in: deviceZone))
                .font(.headline).foregroundStyle(Color.sapphire)
        }
        .monospacedDigit().accessibilityElement(children: .combine)
    }
}

struct AlarmZonePicker: View {
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    let select: (String?, String?) -> Void

    var body: some View {
        NavigationStack {
            List {
                Button { select(nil, nil) } label: {
                    Label("This iPhone", systemImage: "iphone")
                }
                if query.isEmpty && !clock.selectedCities.isEmpty {
                    Section("My cities") { rows(clock.selectedCities) }
                }
                let results = CitySearch.search(query, in: clock.allCities)
                Section(query.isEmpty ? "Popular cities" : "Cities") {
                    rows(results)
                }
                if !query.isEmpty && results.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, prompt: "City, country or time zone")
            .navigationTitle("Time zone").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private func rows(_ cities: [City]) -> some View {
        ForEach(cities) { city in
            Button { select(city.timeZoneID, city.name) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(city.label).foregroundStyle(.primary)
                    Text(city.timeZoneID.replacingOccurrences(of: "_", with: " "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

@available(iOS 26.0, *)
struct AlarmDashboard: View {
    @Environment(\.timeZone) private var deviceZone
    @EnvironmentObject private var store: CalicoStore
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @State private var editing: Wake?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if store.storageError {
                    Text("Alarm storage is unavailable. Unlock your iPhone and check available storage.").foregroundStyle(.red)
                    Button("Retry alarm storage") {
                        store.retryStorage()
                        if !store.storageError { store.synchronizeAlarms() }
                    }.foregroundStyle(Color.sapphire).disabled(store.alarmBusy)
                }
                Alarms(editing: $editing)
            }.padding(14).frame(maxWidth: 610)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .buttonStyle(.plain)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { editing = Wake() } label: { Label("Add", systemImage: "plus") }
                    .accessibilityLabel("Add alarm").disabled(store.alarmBusy)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let removal = store.removed {
                HStack {
                    Text("Deleted \(removal.wake.name)").lineLimit(1)
                    Spacer()
                    Button("Undo") { Task { await store.undoRemoval() } }
                    Button { store.removed = nil } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.accessibilityLabel("Dismiss undo")
                }.disabled(store.alarmBusy).padding(.horizontal).background(.regularMaterial)
            } else if let notice = store.confirmation {
                Text("\(notice.title) · \(AlarmTimeLabels.local(notice.date, use24: clock.use24, in: deviceZone))")
                    .font(.subheadline.weight(.semibold)).padding().frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            }
        }
        .sheet(item: $editing) { alarm in
            AlarmEditor(draft: alarm).buttonStyle(.automatic)
        }
    }
}
