import AlarmKit
import AVFoundation
import SwiftUI
import UIKit

struct Wake: Identifiable, Codable {
    var id = UUID()
    var name = "Alarm"
    var hour = 7
    var minute = 0
    var weekdays: Set<Int> = []
    var enabled = true
    var snooze:Int?
    var sleepMinutes:Int?
    var sound:WakeSound?
    // Fixed city alarms store the exact instant accepted by AlarmKit. They must
    // never be recalculated from a new device zone when traveling.
    var zoneID: String?
    var zoneName: String?
    var fixedDate: Date?
    var zone: TimeZone? { zoneID.flatMap(TimeZone.init(identifier:)) }

    static func comparisonDraft(for city: City, at instant: Date) -> Wake? {
        guard let zone = TimeZone(identifier: city.timeZoneID) else { return nil }
        let calendar = Self.calendar(in: zone)
        // Preserve the occurrence of a repeated hour instead of rebuilding it from wall time.
        guard let minute = calendar.dateInterval(of: .minute, for: instant)?.start else { return nil }
        var draft = Wake(hour: calendar.component(.hour, from: minute),
                         minute: calendar.component(.minute, from: minute))
        draft.zoneID = city.timeZoneID
        draft.zoneName = city.name
        draft.fixedDate = minute
        return draft
    }

    static func calendar(in zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    // Pick a calendar day before resolving the wall time. A strict search alone
    // would jump straight over a spring-forward gap and ring a day too late.
    func suggestedCityDay(after now: Date) -> Date? {
        guard let zone, weekdays.isEmpty, (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        let calendar = Self.calendar(in: zone)
        let today = calendar.startOfDay(for: now)
        if let occurrence = resolveWallTime(on: today, calendar: calendar, now: now) {
            if occurrence > now { return today }
        } else if hour * 60 + minute > calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now) {
            return today
        }
        return calendar.date(byAdding: .day, value: 1, to: today)
    }

    func cityOccurrence(after now: Date, on day: Date? = nil) -> Date? {
        guard let zone, weekdays.isEmpty, (0...23).contains(hour), (0...59).contains(minute),
              let target = day ?? suggestedCityDay(after: now) else { return nil }
        return resolveWallTime(on: target, calendar: Self.calendar(in: zone), now: now)
    }

    private func resolveWallTime(on target: Date, calendar: Calendar, now: Date) -> Date? {
        // Keep the same occurrence when editing minutes inside a repeated hour.
        // Rebuilding 1:35 from scratch could move a 1:30 alarm an hour earlier.
        if let fixedDate, calendar.isDate(fixedDate, inSameDayAs: target),
           calendar.component(.hour, from: fixedDate) == hour {
            let delta = minute - calendar.component(.minute, from: fixedDate)
            let candidate = fixedDate.addingTimeInterval(TimeInterval(delta * 60))
            if calendar.component(.hour, from: candidate) == hour,
               calendar.component(.minute, from: candidate) == minute,
               calendar.component(.second, from: candidate) == 0,
               calendar.isDate(candidate, inSameDayAs: target) {
                return candidate
            }
        }
        let start = calendar.startOfDay(for: target).addingTimeInterval(-1)
        let components = DateComponents(hour: hour, minute: minute, second: 0)
        guard let first = calendar.nextDate(after: start, matching: components,
            matchingPolicy: .strict, repeatedTimePolicy: .first),
            calendar.isDate(first, inSameDayAs: target) else { return nil }
        if first <= now, let last = calendar.nextDate(after: start, matching: components,
            matchingPolicy: .strict, repeatedTimePolicy: .last),
           last > now, calendar.isDate(last, inSameDayAs: target) {
            return last
        }
        return first
    }

    // Keep weekly repeats in the editor only while previewing another city.
    mutating func selectZone(_ id: String?, name: String?, localDays: inout Set<Int>) {
        if zoneID != id { fixedDate = nil }
        if zoneID == nil && id != nil { localDays = weekdays }
        if id != nil { weekdays = [] }
        else if zoneID != nil { weekdays = localDays }
        zoneID = id
        zoneName = id == nil ? nil : name
    }

    var alarmSound:WakeSound { sound ?? .system }
    func next(_ now:Date, calendar:Calendar = .current) -> Date? {
        guard enabled else { return nil }
        if zoneID != nil {
            guard zone != nil, weekdays.isEmpty, let fixedDate, fixedDate > now else { return nil }
            return fixedDate
        }
        var date = now
        for _ in 0..<8 {
            guard let t = calendar.nextDate(after:date,matching:DateComponents(hour:hour,minute:minute,second:0),matchingPolicy:.nextTime) else { return nil }
            if weekdays.isEmpty || weekdays.contains((calendar.component(.weekday,from:t)+5)%7) { return t }
            date = t
        }
        return nil
    }

    static let days: [Locale.Weekday] = [.monday,.tuesday,.wednesday,.thursday,.friday,.saturday,.sunday]
    static let labels = ["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]
    @available(iOS 26.0, *)
    var localSchedule: Alarm.Schedule {
        let time = Alarm.Schedule.Relative.Time(hour:hour,minute:minute)
        let days = Self.days.indices.filter { weekdays.contains($0) }.map { Self.days[$0] }
        return .relative(.init(time:time,repeats:days.isEmpty ? .never:.weekly(days)))
    }
    static func countdown(to date:Date, from now:Date) -> String {
        let minutes = max(1,Int(ceil(date.timeIntervalSince(now)/60)))
        let hours = minutes/60
        if hours == 0 { return "\(minutes)m" }
        if minutes%60 == 0 { return "\(hours)h" }
        return "\(hours)h \(minutes%60)m"
    }
    var summary: String {
        if weekdays == [5,6] { return "Weekends" }
        if weekdays.isEmpty { return "Once" }
        if weekdays.count == 7 { return "Every day" }
        if weekdays == Set(0...4) { return "Weekdays" }
        return Self.labels.indices.filter { weekdays.contains($0) }.map { Self.labels[$0] }.joined(separator:", ")
    }
    // A neutral date keeps the wheel independent of daylight-saving gaps on this phone.
    static let wheelZone = TimeZone(secondsFromGMT: 0) ?? .current
    var date: Date {
        Self.calendar(in: Self.wheelZone).date(from:DateComponents(year:2001,month:1,day:15,hour:hour,minute:minute)) ?? Date()
    }
}

enum WakeSound:String,Codable,CaseIterable {
    case system = "System", classic = "Classic", chime = "Chime"
    case pulse = "Pulse", bell = "Bell", sunrise = "Sunrise"
    var filename:String? { self == .system ? nil:"Alarm" + rawValue + ".wav" }

    init(from decoder:Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = WakeSound(rawValue:value) ?? .system
    }
}

private struct WakePlayer:View {
    @Environment(\.calicoColors) private var colors
    let file:String
    @State private var player:AVAudioPlayer?
    @State private var failed = false
    @Environment(\.scenePhase) private var phase

    private func stop() {
        player?.stop()
        player = nil
    }
    var body:some View {
        Button {
            if player != nil { stop(); return }
            do {
                guard let url = Bundle.main.url(forResource:file,withExtension:nil) else { throw CocoaError(.fileNoSuchFile) }
                let audio = try AVAudioPlayer(contentsOf:url)
                guard audio.play() else { throw CocoaError(.fileReadUnknown) }
                player = audio
            } catch { failed = true }
        } label: {
            Image(systemName:player == nil ? "play.fill":"stop.fill")
                .frame(width:44,height:44).foregroundStyle(colors.text)
                .background(colors.accent.opacity(0.14),in:Circle())
        }.accessibilityLabel(player == nil ? "Preview alarm sound":"Stop preview")
            .task(id:player != nil) {
                guard let audio = player else { return }
                while !Task.isCancelled && audio.isPlaying {
                    do { try await Task.sleep(for:.milliseconds(200)) } catch { return }
                }
                if audio === player { stop() }
            }
            .onChange(of:phase) { _,value in if value != .active { stop() } }
            .onDisappear { stop() }
            .alert("Unable to preview this sound",isPresented:$failed) { Button("OK") {} }
    }
}


private struct AlarmSounds:View {
    let title:String
    @Binding var sound:WakeSound
    var body:some View {
        VStack(spacing:6) {
            HStack(spacing:8) {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer(minLength:0)
                if let file = sound.filename { WakePlayer(file:file).id(file) }
            }.frame(minHeight:44)
            ToneChoices(selection:Binding(get:{ sound.rawValue },set:{ name in
                if let choice = WakeSound(rawValue:name), choice != sound { sound = choice }
            }),choices:WakeSound.allCases.map(\.rawValue),columns:3)
        }.buttonStyle(.plain)
    }
}

struct SleepPlan:Codable {
    var sound:WakeSound = .system
    var filename:String? { sound.filename }
    var wake = Wake(name:"Wake up",enabled:false)
    var needsSoundUpdate:Bool?

    init() {}

    private enum CodingKeys:String,CodingKey { case sound, wake, needsSoundUpdate }
    init(from decoder:Decoder) throws {
        let values = try decoder.container(keyedBy:CodingKeys.self)
        wake = try values.decode(Wake.self,forKey:.wake)
        let raw = try values.decodeIfPresent(String.self,forKey:.sound)
        let selected = raw.flatMap { WakeSound(rawValue:$0) }
        sound = selected ?? .system
        let pending = try values.decodeIfPresent(Bool.self,forKey:.needsSoundUpdate)
        needsSoundUpdate = wake.enabled && (selected == nil || pending == true) ? true:nil
    }
}

extension CalicoData {
    var allAlarms:[Wake] { (alarms ?? []) + (sleepPlan.map { [$0.wake] } ?? []) }

    func nextScheduledID(at date: Date, activities: [UUID: AlarmActivity], calendar: Calendar = .current) -> UUID? {
        allAlarms.compactMap { alarm -> (id: UUID, ring: Date)? in
            guard activities[alarm.id] == .scheduled, let ring = alarm.next(date, calendar: calendar) else { return nil }
            return (alarm.id, ring)
        }.min { $0.ring < $1.ring }?.id
    }
}

private struct NextAlarmBadge: View {
    var body: some View {
        Label("Next alarm", systemImage: "alarm.fill")
            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.curranCoral)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.curranCoral.opacity(0.10), in: Capsule())
    }
}

@available(iOS 26.0, *)
private struct SleepCard:View {
    let now: Date
    let isNext: Bool
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:CalicoStore
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @State private var initial = SleepPlan()
    private var plan:SleepPlan { store.data.sleepPlan ?? initial }

    private func save(_ change:(inout SleepPlan)->Void) {
        guard !store.alarmBusy else { return }
        var updated = plan
        change(&updated)
        let old = plan.wake
        if old.enabled != updated.wake.enabled ||
            (old.enabled && (plan.filename != updated.filename || old.hour != updated.wake.hour || old.minute != updated.wake.minute)) {
            Task { _ = await store.applyAlarm(updated.wake,sleep:updated) }
        } else {
            store.data.sleepPlan = updated
            store.persist()
        }
    }

    @State private var choosingSound = false
    @State private var editing = false
    @State private var selectedTime = Date()

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:8) {
                Button {
                    selectedTime = plan.wake.date
                    editing = true
                } label: {
                    VStack(alignment:.leading,spacing:4) {
                        if isNext { NextAlarmBadge() }
                        Label("Sleep",systemImage:"moon.fill").font(.headline).foregroundStyle(colors.text)
                        Text(clockText(plan.wake.date,Wake.wheelZone,clock.use24)).digits(37)
                        if plan.wake.enabled && AlarmManager.shared.authorizationState == .authorized {
                            Group {
                                if let status = store.activityLabel(for: plan.wake) {
                                    Text(status)
                                } else if let date = plan.wake.next(now) {
                                    Text("Rings in "+Wake.countdown(to:date,from:now))
                                }
                            }.font(.caption).foregroundStyle(dim)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }.accessibilityHint("Change wake-up time")
                Button { choosingSound.toggle() } label: {
                    Image(systemName:"slider.horizontal.3").font(.title3.weight(.medium))
                        .foregroundStyle(choosingSound ? colors.text:ink)
                        .frame(width:44,height:44).contentShape(Rectangle())
                        .background(colors.accent.opacity(choosingSound ? 0.14:0),in:Circle())
                }.buttonStyle(.plain).accessibilityLabel("Wake-up sound settings")
                    .accessibilityValue(plan.sound.rawValue + (choosingSound ? ", expanded":", collapsed"))
                Toggle("Sleep alarm",isOn:Binding(get:{plan.wake.enabled},set:{on in
                    save { $0.wake.enabled = on }
                })).labelsHidden().toggleStyle(.switch).tint(colors.switchTint)
                    .accessibilityHint("Rings once, then turns off")
            }
            if choosingSound {
                Divider()
                AlarmSounds(title:"Wake-up sound",sound:Binding(get:{ plan.sound },set:{ choice in
                    save { $0.sound = choice }
                }))
            }
        }.panel(vertical:12).disabled(store.alarmBusy)
            .onDisappear { choosingSound = false }
            .sheet(isPresented:$editing) {
                NavigationStack {
                    DatePicker("Wake-up time",selection:$selectedTime,displayedComponents:.hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden().environment(\.timeZone, Wake.wheelZone)
                        .navigationTitle("Wake-up time").navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement:.cancellationAction) {
                                Button("Cancel") { editing = false }
                            }
                            ToolbarItem(placement:.confirmationAction) {
                                Button("Done") {
                                    let time = Wake.calendar(in: Wake.wheelZone).dateComponents([.hour,.minute],from:selectedTime)
                                    save {
                                        $0.wake.hour = time.hour ?? 7
                                        $0.wake.minute = time.minute ?? 0
                                    }
                                    editing = false
                                }
                            }
                        }
                }.presentationDetents([.height(320)])
            }
    }
}


@available(iOS 26.0, *)
private struct WakeMetadata: AlarmMetadata { }

@available(iOS 26.0, *)
extension CalicoStore {
    private var permissionWarning:String? {
        let enabled = data.sleepPlan?.wake.enabled == true || data.alarms?.contains(where:{ $0.enabled }) == true
        guard enabled && AlarmManager.shared.authorizationState != .authorized else { return nil }
        return "Alarms are blocked. Allow alarms for Curran in iOS Settings."
    }
    func synchronizeAlarms(preserveError: Bool = false) {
        // Changes can arrive during an authorization prompt or a schedule request.
        // Read a fresh snapshot after the save instead of replaying an older event.
        guard !alarmBusy else { pendingAlarmSync = true; return }
        pendingAlarmSync = false
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else {
            if !preserveError { alarmMessage = permissionWarning }
            return
        }
        do {
            var current: [UUID: AlarmActivity] = [:]
            let alarms = try manager.alarms
            for alarm in alarms {
                switch alarm.state {
                case .scheduled: current[alarm.id] = .scheduled
                case .alerting: current[alarm.id] = .ringing
                case .countdown: current[alarm.id] = .snoozed
                case .paused: current[alarm.id] = .paused
                @unknown default: current[alarm.id] = .scheduled
                }
            }
            reconcileAlarms(current)
            if !preserveError { alarmMessage = nil }
        } catch {
            if !preserveError { alarmMessage = "Unable to check alarm status. Try again." }
        }
    }

    // Only replace an existing pending wake-up. Never re-arm a dismissed alarm.
    func updateLegacyWakeSound() async {
        guard !alarmBusy, let plan = data.sleepPlan, plan.needsSoundUpdate == true,
              plan.wake.enabled, AlarmManager.shared.authorizationState == .authorized,
              let pending = try? AlarmManager.shared.alarms,
              pending.contains(where:{ $0.id == plan.wake.id && $0.state == .scheduled }) else { return }
        _ = await applyAlarm(plan.wake,sleep:plan,updatingSound:true)
    }

    func applyAlarm(_ item:Wake, delete:Bool = false, sleep:SleepPlan? = nil, updatingSound:Bool = false) async -> Bool {
        guard !alarmBusy else { return false }
        if storageError { persist() }
        guard !storageError else { alarmMessage = "Cannot save alarms while device storage is unavailable."; return false }
        alarmBusy = true
        defer {
            alarmBusy = false
            if pendingAlarmSync { synchronizeAlarms(preserveError: alarmMessage != nil) }
        }
        let manager = AlarmManager.shared
        let previous = sleep == nil ? data.alarms?.first(where:{ $0.id == item.id }):data.sleepPlan?.wake
        var nextRing:Date?
        do {
            if !delete && item.enabled {
                if !updatingSound { _ = try await manager.requestAuthorization() }
                guard manager.authorizationState == .authorized else {
                    alarmMessage = "Allow alarms for Curran in iOS Settings to turn this alarm on."
                    return false
                }
                let title: LocalizedStringResource = "\(item.name)"
                let delay = item.snooze ?? 0
                let snooze = AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz")
                let alert: AlarmPresentation.Alert
                if #available(iOS 26.1, *) {
                    alert = delay == 0 ? AlarmPresentation.Alert(title: title) :
                        AlarmPresentation.Alert(title: title, secondaryButton: snooze, secondaryButtonBehavior: .countdown)
                } else {
                    let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill")
                    alert = delay == 0 ? AlarmPresentation.Alert(title: title, stopButton: stop) :
                        AlarmPresentation.Alert(title: title, stopButton: stop, secondaryButton: snooze, secondaryButtonBehavior: .countdown)
                }
                let attributes = AlarmAttributes(presentation:AlarmPresentation(alert:alert),
                                                 metadata:WakeMetadata(),tintColor:CalicoColors.named(data.accentName).accent)
                let filename = (sleep?.sound ?? item.alarmSound).filename
                if let filename, Bundle.main.url(forResource:filename,withExtension:nil) == nil {
                    alarmMessage = "This alarm sound is missing. Choose System or another sound."
                    return false
                }
                let schedule: Alarm.Schedule
                let now = Date()
                guard let next = item.next(now) else {
                    alarmMessage = "Choose a future time in the selected city."
                    return false
                }
                if item.zoneID != nil { schedule = .fixed(next) }
                else { schedule = item.localSchedule }
                let config = AlarmManager.AlarmConfiguration<WakeMetadata>(
                    countdownDuration:delay > 0 ? .init(preAlert:nil,postAlert:Double(delay*60)):nil,
                    schedule:schedule,attributes:attributes,
                    sound:filename.map { .named($0) } ?? .default)
                nextRing = next
                _ = try await manager.schedule(id:item.id,configuration:config)
            } else if manager.authorizationState == .authorized {
                if try manager.alarms.contains(where:{$0.id == item.id}) {
                    try manager.cancel(id:item.id)
                }
            }
            if var sleep {
                sleep.needsSoundUpdate = nil
                data.sleepPlan = sleep
            } else {
                var rows = data.alarms ?? []
                if let i = rows.firstIndex(where:{ $0.id == item.id }) {
                    if delete {
                        let removed = rows.remove(at:i)
                        self.removed = (removed, i, removed.next(Date()))
                    } else { rows[i] = item }
                } else if !delete {
                    rows.append(item)
                }
                data.alarms = rows
            }
            persist()
            if storageError {
                alarmMessage = "The iPhone alarm changed, but its details couldn’t be saved. Retry saving before closing the app."
                return false
            }
            alarmMessage = permissionWarning
            if delete || !item.enabled {
                if confirmation?.source == item.id { confirmation = nil }
            } else if !updatingSound, let nextRing,
                      previous?.enabled != true || previous?.hour != item.hour ||
                      previous?.minute != item.minute || previous?.weekdays != item.weekdays || previous?.fixedDate != item.fixedDate {
                confirmTime(RingConfirmation(source:item.id,date:nextRing,
                    title:sleep == nil ? "Alarm rings":"Wake-up alarm rings"))
            }
            if !updatingSound { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            return true
        } catch {
            alarmMessage = "The alarm change could not be confirmed. Check permissions and try again."
            return false
        }
    }
}

@available(iOS 26.0, *)
struct Alarms: View {
    @Environment(\.timeZone) private var deviceZone
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:CalicoStore
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Binding var editing: Wake?
    @State private var pending:Wake?
    var body:some View {
        TimelineView(.everyMinute) { tick in
            alarmList(at: tick.date)
        }
    }

    private func alarmList(at now: Date) -> some View {
        let nextID = AlarmManager.shared.authorizationState == .authorized
            ? store.data.nextScheduledID(at: now, activities: store.activities) : nil
        return VStack(alignment:.leading,spacing:12) {
            SleepCard(now: now, isNext: nextID != nil && nextID == store.data.sleepPlan?.wake.id)
            if let error = store.alarmMessage {
                Text(error).font(.subheadline)
                if AlarmManager.shared.authorizationState == .denied {
                    Button("Open iOS Settings") {
                        if let url = URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }.foregroundStyle(colors.text)
                }
            }
            if store.data.alarms?.isEmpty == false {
                Text("My alarms").font(.subheadline.weight(.semibold)).foregroundStyle(dim)
                    .padding(.top,4).accessibilityAddTraits(.isHeader)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Label("My alarms", systemImage: "alarm").font(.headline).foregroundStyle(Color.curranDetail)
                    Text("Set a local alarm or choose a city to see when it will ring here.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button { editing = Wake() } label: {
                        Label("Add alarm", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 32)
                    }.tripButtonStyle(primary: true).disabled(store.alarmBusy || store.storageError)
                }.padding(16)
                    .background(TripCardBackground(accent: .curranAccent, surface: Color.curranSurface))
            }
            ForEach(store.data.alarms ?? []) { alarm in
                HStack {
                    Button { editing = alarm } label: {
                        VStack(alignment:.leading,spacing:4) {
                            if alarm.id == nextID { NextAlarmBadge() }
                            Text(alarm.name).font(.headline).lineLimit(2)
                            if let fixed = alarm.fixedDate, let zone = alarm.zone {
                                Text("\(alarm.zoneName ?? zone.identifier) · \(AlarmTimeLabels.day(fixed, in: zone))")
                                    .font(.subheadline).foregroundStyle(colors.text)
                            } else if let zoneName = alarm.zoneName {
                                Text(zoneName).font(.subheadline).foregroundStyle(colors.text)
                            }
                            Text(clockText(alarm.date,Wake.wheelZone,clock.use24)).digits(37)
                                .foregroundStyle(alarm.enabled ? ink:dim)
                            if let fixed = alarm.fixedDate, alarm.zone != nil {
                                Text(AlarmTimeLabels.local(fixed, use24: clock.use24, in: deviceZone))
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.curranDetail)
                            }
                            Group {
                                if AlarmManager.shared.authorizationState != .authorized && alarm.enabled {
                                    Text("Permission required")
                                } else if let status = store.activityLabel(for: alarm) {
                                    Text(status)
                                } else if let next = alarm.next(now) {
                                    Text(alarm.summary+" · In "+Wake.countdown(to:next,from:now))
                                } else { Text(alarm.summary) }
                            }.font(.caption).foregroundStyle(dim)
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }
                    Toggle(alarm.name,isOn:Binding(get:{alarm.enabled},set:{ new in
                        var copy = alarm
                        copy.enabled = new
                        if !new && !alarm.weekdays.isEmpty && store.data.confirmOff == true { pending = copy }
                        else if new && copy.zoneID != nil && copy.next(Date()) == nil {
                            copy.fixedDate = nil
                            editing = copy
                        } else { Task { _ = await store.applyAlarm(copy) } }
                    })).labelsHidden().toggleStyle(.switch).tint(colors.switchTint)
                }.panel(vertical:10).disabled(store.alarmBusy)
                    .draggable(alarm.id.uuidString)
                    .dropDestination(for: String.self) { items, _ in
                        guard items.count == 1, let value = items.first, let source = UUID(uuidString: value) else { return false }
                        return store.moveAlarm(source, to: alarm.id)
                    }
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
            .confirmationDialog("Turn off repeating alarm?",isPresented:Binding(get:{pending != nil},set:{if !$0 { pending = nil }}),presenting:pending) { item in
                Button("Turn off "+item.name,role:.destructive) { Task { _ = await store.applyAlarm(item) } }
            }
    }
}

@available(iOS 26.0, *)
struct AlarmEditor:View {
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:CalicoStore
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @State var draft:Wake
    @State private var localDays: Set<Int> = []
    @State private var choosingZone = false

    init(draft: Wake) {
        _draft = State(initialValue: draft)
    }

    @State private var chosenDay: Date?
    @State private var reference = Date()
    private var zoneDay: Date? { chosenDay ?? draft.fixedDate ?? draft.suggestedCityDay(after: reference) }
    private var planned: Date? { draft.cityOccurrence(after: reference, on: zoneDay) }
    private var canSchedule: Bool {
        guard draft.zoneID != nil else { return true }
        guard let planned else { return false }
        return !draft.enabled || planned > Date()
    }
    @State private var confirm = false
    @State private var disable = false
    var time: Binding<Date> {
        Binding(get:{ draft.date },set:{ value in
            draft.hour = Wake.calendar(in: Wake.wheelZone).component(.hour,from:value)
            draft.minute = Wake.calendar(in: Wake.wheelZone).component(.minute,from:value)
        })
    }
    private func weekdayButton(_ i:Int) -> some View {
        let selected = draft.weekdays.contains(i)
        let foreground:Color = selected ? colors.label:ink
        let background:Color = selected ? colors.button:milk
        return Button {
            if selected { draft.weekdays.remove(i) } else { draft.weekdays.insert(i) }
        } label: {
            Text(Wake.labels[i]).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.68)
                .foregroundStyle(foreground)
                .frame(maxWidth:.infinity,minHeight:44)
                .background(background,in:RoundedRectangle(cornerRadius:10))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
    }
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    Button { choosingZone = true } label: {
                        LabeledContent("Time zone") {
                            HStack {
                                Text(draft.zoneName ?? "This iPhone")
                                Image(systemName: "chevron.right").font(.caption)
                            }.foregroundStyle(colors.text)
                        }
                    }
                    DatePicker("Time",selection:time,displayedComponents:.hourAndMinute).datePickerStyle(.wheel).labelsHidden().environment(\.timeZone, Wake.wheelZone)
                    if let zone = draft.zone {
                        DatePicker("Date in \(draft.zoneName ?? zone.identifier)", selection: Binding(
                            get: { zoneDay ?? reference }, set: { chosenDay = $0; reference = Date() }
                        ), displayedComponents: .date)
                            .environment(\.timeZone, zone)
                        if let instant = planned {
                            AlarmPreview(instant: instant, city: draft.zoneName ?? zone.identifier, zone: zone)
                            if instant <= Date() && draft.enabled {
                                Text("This time has passed. Choose a later date or time.").foregroundStyle(.red)
                            }
                        } else {
                            Text("This time doesn’t exist on that date. Choose another time.").foregroundStyle(.red)
                        }
                    } else if draft.zoneID != nil {
                        Text("Time zone unavailable. Choose another city.").foregroundStyle(.red)
                    }
                    TextField("Alarm label",text:$draft.name)
                    if store.data.alarms?.contains(where:{$0.id == draft.id}) == true { Toggle("Enabled",isOn:$draft.enabled).tint(colors.switchTint) }
                }
                if draft.zoneID == nil {
                    Section {
                        VStack(alignment:.leading,spacing:6) {
                            HStack {
                                Text("Repeat").font(.subheadline.bold())
                                Spacer()
                                Text(draft.summary).font(.caption).foregroundStyle(dim)
                            }
                            HStack(spacing:3) {
                                ForEach(Wake.labels.indices,id:\.self) { i in weekdayButton(i) }
                            }
                            HStack {
                                Button("Once") { draft.weekdays = [] }
                                Spacer()
                                Button("Weekdays") { draft.weekdays = Set(0...4) }
                                Spacer()
                                Button("Daily") { draft.weekdays = Set(0...6) }
                            }.buttonStyle(.borderless).font(.subheadline.weight(.medium)).frame(minHeight:36)
                        }
                    }
                } else {
                    Section {
                        Text("City alarms ring once at the selected city’s time, even if your iPhone changes time zones. Select This iPhone for repeating alarms.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section {
                    AlarmSounds(title:"Sound",sound:Binding(get:{ draft.alarmSound },
                        set:{ draft.sound = $0 == .system ? nil:$0 }))
                    Stepper((draft.snooze ?? 0) == 0 ? "Snooze off":"Snooze · \(draft.snooze ?? 0) min",
                            value:Binding(get:{draft.snooze ?? 0},set:{draft.snooze = $0}),in:0...30)
                }
                if store.data.alarms?.contains(where:{$0.id == draft.id}) == true {
                    Button("Delete alarm",role:.destructive) { confirm = true }
                }
                if let error = store.alarmMessage { Text(error).foregroundStyle(.red) }
            }
            .onChange(of: draft.hour) { _, _ in reference = Date() }
            .onChange(of: draft.minute) { _, _ in reference = Date() }
            .sheet(isPresented: $choosingZone) {
                AlarmZonePicker { id, name in
                    reference = Date()
                    if draft.zoneID != id { chosenDay = nil }
                    var updated = draft
                    var days = localDays
                    updated.selectZone(id, name: name, localDays: &days)
                    localDays = days
                    draft = updated
                    choosingZone = false
                }
            }
            .onChange(of:store.data.alarms?.first(where:{ $0.id == draft.id })?.enabled) { old, current in
                // A one-shot alarm can be dismissed on the Lock Screen while its editor is open.
                if old == true && current == false && draft.weekdays.isEmpty { draft.enabled = false }
            }
            .disabled(store.alarmBusy)
            .interactiveDismissDisabled(store.alarmBusy)
            .navigationTitle(store.data.alarms?.contains(where:{$0.id == draft.id}) == true ? "Edit alarm":"New alarm").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() }.disabled(store.alarmBusy) }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Save") {
                        if store.data.confirmOff == true && (!draft.enabled || draft.weekdays.isEmpty) &&
                            store.data.alarms?.contains(where:{ $0.id == draft.id && $0.enabled && !$0.weekdays.isEmpty }) == true {
                            disable = true
                        } else { submit(false) }
                    }.disabled(store.alarmBusy || !canSchedule || draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("Stop repeating this alarm?",isPresented:$disable) {
                Button("Stop repeating",role:.destructive) { submit(false) }
            }
            .confirmationDialog("Delete this alarm?",isPresented:$confirm) {
                Button("Delete alarm",role:.destructive) { submit(true) }
            }
        }
    }
    func submit(_ delete:Bool) {
        var alarm = draft
        if !delete {
            alarm.fixedDate = alarm.zoneID == nil ? nil : planned
        }
        alarm.name = alarm.name.trimmingCharacters(in:.whitespacesAndNewlines)
        Task { if await store.applyAlarm(alarm,delete:delete) { dismiss() } }
    }
}
