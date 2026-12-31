import SwiftUI
import Combine
import AlarmKit

enum ClockMode: String, CaseIterable {
    case local = "Local"
    case world = "World"
}

enum ClockStageMode: String, Identifiable {
    case face, bedside
    var id: String { rawValue }
}

struct CalicoData: Codable {
    var alarms: [Wake]?
    var sleepPlan: SleepPlan?
    var confirmOff: Bool?
    var accentName: String?
    var sweep: Bool?
    var clockStyle: String?
    var faceCalendar: [String: Set<String>]?
}

enum AlarmActivity: String {
    case scheduled = "Scheduled"
    case ringing = "Ringing"
    case snoozed = "Snoozed"
    case paused = "Paused"
}

struct RingConfirmation: Identifiable {
    let id = UUID()
    let source: UUID
    let date: Date
    let title: String
}

@MainActor final class CalicoStore: ObservableObject {
    @Published var data = CalicoData()
    @Published var stage: ClockStageMode?
    @Published var alarmBusy = false
    @Published private(set) var activities: [UUID: AlarmActivity] = [:]
    var pendingAlarmSync = false
    @Published var alarmMessage: String?
    @Published var confirmation: RingConfirmation?
    @Published var removed: (wake: Wake, index: Int, ring: Date?)?
    @Published private(set) var storageError = false
    private let file: URL
    private var readFailed = false

    init(file: URL = URL.applicationSupportDirectory.appendingPathComponent("timi-clock-settings.json")) {
        self.file = file
        loadSettings()
    }

    private func loadSettings() {
        do {
            data = try JSONDecoder().decode(CalicoData.self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // First launch.
        } catch {
            readFailed = true
            storageError = true
            return
        }
        readFailed = false
        storageError = false
    }

    // Retry a protected-file read after unlock. Never write default values over unreadable data.
    func retryStorage() {
        guard storageError else { return }
        if readFailed { loadSettings() }
        else { persist() }
    }

    func persist() {
        guard !readFailed else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(data).write(to: file, options: [.atomic, .completeFileProtection])
            storageError = false
        } catch {
            storageError = true
        }
    }

    func reconcileAlarms(_ current: [UUID: AlarmActivity]) {
        if activities != current { activities = current }
        if let notice = confirmation, current[notice.source] != .scheduled {
            confirmation = nil
        }
        var changed = false
        var updated = data
        if var rows = updated.alarms {
            for index in rows.indices {
                let enabled = current[rows[index].id] != nil
                if rows[index].enabled != enabled {
                    rows[index].enabled = enabled
                    changed = true
                }
            }
            updated.alarms = rows
        }
        if var plan = updated.sleepPlan {
            let enabled = current[plan.wake.id] != nil
            if plan.wake.enabled != enabled {
                plan.wake.enabled = enabled
                updated.sleepPlan = plan
                changed = true
            }
        }
        if changed {
            data = updated
            persist()
        }
    }

    func activityLabel(for alarm: Wake) -> String? {
        guard alarm.enabled, let activity = activities[alarm.id], activity != .scheduled else { return nil }
        return activity.rawValue
    }

    func confirmTime(_ notice: RingConfirmation) {
        confirmation = notice
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if self?.confirmation?.id == notice.id { self?.confirmation = nil }
        }
    }

    func moveAlarm(_ source: UUID, to target: UUID) -> Bool {
        guard !alarmBusy, var rows = data.alarms, source != target,
              let from = rows.firstIndex(where: { $0.id == source }),
              let to = rows.firstIndex(where: { $0.id == target }) else { return false }
        let item = rows.remove(at: from)
        rows.insert(item, at: to)
        data.alarms = rows
        persist()
        return true
    }

    @available(iOS 26.0, *)
    func undoRemoval() async {
        guard let removed, !alarmBusy else { return }
        var alarm = removed.wake
        if alarm.weekdays.isEmpty, let ring = removed.ring, ring <= Date() { alarm.enabled = false }
        guard await applyAlarm(alarm) else { return }
        if var rows = data.alarms, let current = rows.firstIndex(where: { $0.id == alarm.id }) {
            rows.remove(at: current)
            rows.insert(alarm, at: min(removed.index, rows.count))
            data.alarms = rows
            persist()
        }
        self.removed = nil
    }
}

extension UsefulTravelClockStore {
    // Full saved order, including the two cities normally shown above the list.
    func moveLocalCity(_ source: String, to target: String) -> Bool {
        var order = cityIDs
        guard let from = order.firstIndex(of: source), let to = order.firstIndex(of: target),
              from != to else { return false }
        order.remove(at: from)
        order.insert(source, at: to)
        edit { cityIDs = order; sortOrder = .custom }
        return true
    }

    func addLocalCity(_ city: City) -> String? {
        guard !cityIDs.contains(city.id) else { return "This city is already shown." }
        guard cityIDs.count < Self.maxCities else { return "Remove a city before adding another." }
        toggleCity(city.id)
        return nil
    }
}

struct LocalClockDashboard: View {
    @EnvironmentObject private var store: CalicoStore
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Environment(\.timeZone) private var zone
    @Environment(\.dynamicTypeSize) private var typeSize
    let active: Bool

    var body: some View {
        GeometryReader { geometry in
            let analog = store.data.currentFace.analog
            let height = min(analog ? 326 : 180, max(160, geometry.size.height - (analog ? 244 : 186)))
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 12) {
                        Label(zone.localizedName(for: .generic, locale: .current) ?? zone.identifier,
                              systemImage: "location.fill")
                            .font(.headline).foregroundStyle(Color.curranDetail)
                        // Both the analog hand and the digital tick strip show seconds.
                        if active {
                            TimelineView(.periodic(from: .now, by: 1)) { tick in
                                face(at: tick.date, height: height)
                            }
                        } else {
                            face(at: Date(), height: height)
                        }
                        Button { store.stepFace() } label: {
                            Label(analog ? "Show digital" : "Show analog", systemImage: analog ? "number" : "clock")
                                .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(16).frame(maxWidth: .infinity)
                    .background(TripCardBackground(accent: .curranAccent, surface: Color.curranSurface))
                    (typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))) {
                        Button { store.stage = .bedside } label: {
                            Label("Bedside", systemImage: "moon").frame(maxWidth: .infinity, minHeight: 32)
                        }
                        Button { store.stage = .face } label: {
                            Label("Full screen", systemImage: "arrow.up.left.and.arrow.down.right")
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }
                    }.tripButtonStyle()
                }
                .frame(maxWidth: 540, minHeight: max(0, geometry.size.height - 24))
                .padding(12).frame(maxWidth: .infinity)
            }.scrollBounceBehavior(.basedOnSize)
        }
    }

    @ViewBuilder private func face(at date: Date, height: CGFloat) -> some View {
        ClockFaceView(date: date, thumbnail: !active)
            .frame(height: height)
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { gesture in
                let delta = gesture.translation
                if abs(delta.width) > max(36, abs(delta.height) * 1.35) { store.stepFace() }
            })
            .contextMenu {
                Button("Full screen") { store.stage = .face }
                Button("Bedside mode") { store.stage = .bedside }
            }
        if store.data.currentFace.analog {
            Text(clockText(date, zone, clock.use24))
                .font(.largeTitle.weight(.semibold)).monospacedDigit().accessibilityHidden(true)
        }
    }
}
