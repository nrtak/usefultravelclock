import SwiftUI
import UIKit

func clockText(_ date:Date, _ zone:TimeZone, _ use24:Bool, seconds:Bool = false) -> String {
    var cal = Calendar(identifier:.gregorian)
    cal.timeZone = zone
    let h = cal.component(.hour,from:date)
    let m = cal.component(.minute,from:date)
    let s = cal.component(.second,from:date)
    return String(format:use24 ? "%02d:%02d":"%d:%02d",use24 ? h:(h+11)%12+1,m)
        + (seconds ? String(format:":%02d",s):"") + (use24 ? "":h >= 12 ? " PM":" AM")
}

enum ClockLayout: String, CaseIterable {

    case numbered = "Numbered dial", minimal = "Minimal digital"
    var title:String { self == .numbered ? "Face":"Digital" }
    var analog:Bool { self == .numbered }
}
enum ClockDate:CaseIterable,Hashable {
    case hidden, date, weekday
    var fields:Set<String> {
        switch self {
        case .hidden: return []
        case .date: return ["Month","Date"]
        case .weekday: return ["Day","Month","Date"]
        }
    }
    func text(_ date:Date) -> String {
        switch self {
        case .hidden: return ""
        case .date: return date.formatted(.dateTime.month(.abbreviated).day())
        case .weekday: return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
    }
}
extension CalicoData {
    var currentFace: ClockLayout { clockStyle.flatMap(ClockLayout.init(rawValue:)) ?? .numbered }
    var clockDate: ClockDate {
        guard let fields = faceCalendar?["Shared"] else { return .weekday }
        return fields.isEmpty ? .hidden : (fields.contains("Day") ? .weekday : .date)
    }
}
extension CalicoStore {
    func chooseFace(_ face:ClockLayout) {
        let fields = data.clockDate.fields
        var saved = data.faceCalendar ?? [:]
        saved["Shared"] = fields
        data.faceCalendar = saved
        data.clockStyle = face.rawValue
        persist()
    }
    func stepFace() { chooseFace(data.currentFace == .numbered ? .minimal:.numbered) }
}

struct ClockFaceView: View {
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @EnvironmentObject var store: CalicoStore
    let date: Date
    var compact = false
    var previewLayout: ClockLayout? = nil
    var thumbnail = false
    var expanded = false
    init(date:Date,compact:Bool = false,previewLayout:ClockLayout? = nil,thumbnail:Bool = false,expanded:Bool = false) {
        self.date = date
        self.compact = compact
        self.previewLayout = previewLayout
        self.thumbnail = thumbnail
        self.expanded = expanded
    }
    private var layout:ClockLayout { previewLayout ?? store.data.currentFace }
    private var calendarText:String { store.data.clockDate.text(date) }
    private func content(at instant:Date) -> some View {
        DesignerFace(layout:layout,date:instant,use24:clock.use24,
                     calendarText:calendarText,smooth:smooth)
            .frame(maxWidth:expanded ? .infinity:(compact ? 197:326))
    }
    private var smooth:Bool {
        layout.analog && !thumbnail && !reducedMotion && store.data.sweep == true
    }
    var body: some View {
        painted
            .padding(expanded ? 14 : 0)
            .background(expanded ? Color(uiColor: .systemBackground) : Color.clear, in: RoundedRectangle(cornerRadius: 32))
            .frame(maxWidth:.infinity).accessibilityElement(children:.ignore)
            .accessibilityLabel("Time").accessibilityValue(clockText(date,.current,clock.use24,seconds:layout.analog)+" "+calendarText)
    }
    @ViewBuilder private var painted:some View {
        if smooth {
            let offset = (date.timeIntervalSinceNow/1800).rounded()*1800
            TimelineView(.animation(minimumInterval:1.0/30)) { tick in
                content(at:tick.date.addingTimeInterval(offset))
            }
        } else { content(at:date) }
    }
}

// A shared 300-point drawing space keeps thumbnails and live faces in sync.
private struct DesignerFace: View {
    @Environment(\.calicoColors) private var colors
    let layout:ClockLayout
    let date:Date
    let use24:Bool
    @Environment(\.colorScheme) private var scheme
    let calendarText:String
    let smooth:Bool

    private var drawingHeight:CGFloat {
        layout.analog ? 300 : (calendarText.isEmpty ? 130:164)
    }
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width/300,size.height/drawingHeight)
            context.translateBy(x:(size.width-300*scale)/2,y:(size.height-drawingHeight*scale)/2)
            context.scaleBy(x:scale,y:scale)
            paint(context)
        }.aspectRatio(300/drawingHeight,contentMode:.fit).accessibilityHidden(true)
    }

    private var night:Bool { scheme == .dark }
    private var ink:Color { Look.rgb(night ? 0xF6F6F1 : 0x202423) }
    private var accent:Color { colors.accent }
    private var detail:Color { colors.text }
    private func gradient(_ values:[Int], _ x:CGFloat, _ y:CGFloat, _ endX:CGFloat, _ endY:CGFloat) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors:values.map { Look.rgb($0) }),
                        startPoint:CGPoint(x:x,y:y),endPoint:CGPoint(x:endX,y:endY))
    }
    private var rim:GraphicsContext.Shading {
        gradient(night ? [0x65717B,0x343D46,0x535E68] : [0xC3CED7,0xE4EAF0,0xB9C5CF],40,32,256,265)
    }
    private var surface:GraphicsContext.Shading {
        gradient(night ? [0x242C33,0x13181D] : [0xFFFFFF,0xF6F9FC],95,10,190,284)
    }
    private func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat) -> Path {
        Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r)
    }
    private func disk(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat) -> Path {
        Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
    }
    private func caption(_ ctx:GraphicsContext,_ str:String,_ x:CGFloat,_ y:CGFloat,
                         _ size:CGFloat,_ color:Color,_ width:CGFloat,_ weight:Font.Weight = .bold) {
        let text = ctx.resolve(Text(str).font(.system(size:size,weight:weight)).foregroundColor(color))
        let measured = text.measure(in:CGSize(width:900,height:100))
        var c = ctx
        c.translateBy(x:x,y:y)
        let fit = min(1,width/max(1,measured.width))
        c.scaleBy(x:fit,y:fit)
        c.draw(text,at:.zero,anchor:.center)
    }
    private func paint(_ ctx:GraphicsContext) {
        let d = Calendar.current.dateComponents([.hour,.minute,.second],from:date)
        let h = d.hour ?? 0, m = d.minute ?? 0, s = d.second ?? 0
        if layout == .minimal {
            drawDigital(ctx,h:h,m:m,s:s)
        } else {
            let scale:CGFloat = calendarText.isEmpty ? 1 : 0.874
            var dial = ctx
            dial.translateBy(x:150,y:150*scale)
            dial.scaleBy(x:scale,y:scale)
            let hour = CGFloat(h%12)*5 + CGFloat(m)/12 + CGFloat(s)/720
            let minute = CGFloat(m) + CGFloat(s)/60
            let fraction = smooth ? date.timeIntervalSince1970.truncatingRemainder(dividingBy:1) : 0
            drawDial(dial,hour:hour,minute:minute,seconds:CGFloat(s)+CGFloat(fraction))
        }
        if !calendarText.isEmpty {
            caption(ctx,calendarText,150,layout == .minimal ? 146:283,18,detail,244,.semibold)
        }
    }

    private func drawDial(_ ctx:GraphicsContext,hour:CGFloat,minute:CGFloat,seconds:CGFloat) {
        var base = ctx
        base.translateBy(x:-150,y:-150)
        base.fill(disk(150,150,149),with:rim)
        base.fill(disk(150,150,147),with:surface)
        let minor = Look.rgb(night ? 0xAAB6C0:0x87939E)
        for i in 0..<60 {
            let angle = Double(i) * .pi / 30
            var tick = ctx
            tick.rotate(by:.radians(angle))
            if i == 0 {
                for x:CGFloat in [-3.6,3.6] {
                    tick.fill(box(x-2,-138,4,12,2),with:.color(accent))
                }
            } else if i%5 == 0 {
                let w:CGFloat = i%15 == 0 ? 4.5:3.5
                tick.fill(box(-w/2,-138,w,i%15 == 0 ? 12:10,w/2),with:.color(ink))
            } else {
                tick.fill(box(-0.82,-138,1.64,5.4,0.82),with:.color(minor))
            }
            if i%5 == 0 {
                let x = CGFloat(sin(angle)*105), y = CGFloat(-cos(angle)*105)
                caption(ctx,String(i == 0 ? 12:i/5),x,y,i%15 == 0 ? 25:23,ink,40,.semibold)
            }
        }
        drawHand(ctx,hour,66,10.5)
        drawHand(ctx,minute,87,6.5)
        ctx.fill(disk(0,0,8),with:.color(ink))
        var needle = ctx
        needle.rotate(by:.degrees(Double(seconds)*6))
        needle.fill(box(-1,-132,2,159,1),with:.color(accent))
        needle.fill(disk(0,27,3.5),with:.color(accent))
        needle.fill(disk(0,0,5),with:.color(accent))
        needle.fill(disk(0,0,2.3),with:.color(ink))
    }
    private func drawHand(_ ctx:GraphicsContext,_ t:CGFloat,_ length:CGFloat,_ w:CGFloat) {
        var hand = ctx
        hand.rotate(by:.degrees(Double(t)*6))
        hand.fill(box(-w/2,-length,w,length+w/2,w/2),with:.color(ink))
    }

    private func drawDigital(_ ctx:GraphicsContext,h:Int,m:Int,s:Int) {
        let hour = use24 ? h : (h+11)%12+1
        let y:CGFloat = 47
        var time = ctx
        time.translateBy(x:use24 ? 150:129,y:y)
        if use24 { time.scaleBy(x:1.16,y:1.16) }
        let positions:[CGFloat] = [-103,-53,11,61]
        let stroke = StrokeStyle(lineWidth:10,lineCap:.butt,lineJoin:.round)
        for (i,n) in [hour/10,hour%10,m/10,m%10].enumerated() {
            var digit = time
            digit.translateBy(x:positions[i],y:-32)
            digit.stroke(Self.numerals[n],with:.color(ink),style:stroke)
        }
        time.fill(disk(0,-13,5.5),with:.color(accent))
        time.fill(disk(0,13,5.5),with:.color(accent))
        if !use24 { caption(ctx,h<12 ? "AM":"PM",258,y+22,22,detail,36) }
        let base:CGFloat = 111
        let empty = Look.rgb(night ? 0x606B6A:0xBAC2BF)
        for i in 0..<60 {
            let length:CGFloat = i == s ? 16 : (i%5 == 0 ? 11:6)
            let width:CGFloat = i == s ? 3 : (i%5 == 0 ? 2:1.55)
            let x = 27 + 246 * CGFloat(i) / 59
            let mark = box(x-width/2,base-length/2,width,length,width/2)
            ctx.fill(mark,with:.color(i == s ? detail:(i<s ? accent:empty)))
        }
    }

    // Fixed-width outlines keep the time steady as the digits change.
    private static let numerals:[Path] = [
        Path { p in // 0
            p.move(to:CGPoint(x:5,y:23))
            p.addCurve(to:CGPoint(x:21,y:5),control1:CGPoint(x:5,y:11),control2:CGPoint(x:11,y:5))
            p.addCurve(to:CGPoint(x:37,y:23),control1:CGPoint(x:31,y:5),control2:CGPoint(x:37,y:11))
            p.addLine(to:CGPoint(x:37,y:41))
            p.addCurve(to:CGPoint(x:21,y:59),control1:CGPoint(x:37,y:53),control2:CGPoint(x:31,y:59))
            p.addCurve(to:CGPoint(x:5,y:41),control1:CGPoint(x:11,y:59),control2:CGPoint(x:5,y:53))
            p.closeSubpath()
        },
        Path { p in // 1
            p.move(to:CGPoint(x:8,y:15))
            p.addLine(to:CGPoint(x:23,y:5))
            p.addLine(to:CGPoint(x:25,y:5))
            p.addLine(to:CGPoint(x:25,y:64))
        },
        Path { p in // 2
            p.move(to:CGPoint(x:5,y:21))
            p.addCurve(to:CGPoint(x:21,y:5),control1:CGPoint(x:5,y:11),control2:CGPoint(x:11,y:5))
            p.addCurve(to:CGPoint(x:37,y:19),control1:CGPoint(x:31,y:5),control2:CGPoint(x:37,y:10))
            p.addCurve(to:CGPoint(x:25,y:36),control1:CGPoint(x:37,y:26),control2:CGPoint(x:33,y:30))
            p.addLine(to:CGPoint(x:11,y:47))
            p.addCurve(to:CGPoint(x:5,y:59),control1:CGPoint(x:7,y:50),control2:CGPoint(x:5,y:54))
            p.addLine(to:CGPoint(x:41,y:59))
        },
        Path { p in // 3
            p.move(to:CGPoint(x:6,y:18))
            p.addCurve(to:CGPoint(x:22,y:5),control1:CGPoint(x:7,y:9),control2:CGPoint(x:13,y:5))
            p.addCurve(to:CGPoint(x:36,y:18),control1:CGPoint(x:31,y:5),control2:CGPoint(x:36,y:10))
            p.addCurve(to:CGPoint(x:21,y:31),control1:CGPoint(x:36,y:26),control2:CGPoint(x:30,y:31))
            p.addLine(to:CGPoint(x:16,y:31))
            p.move(to:CGPoint(x:21,y:31))
            p.addCurve(to:CGPoint(x:37,y:45),control1:CGPoint(x:32,y:31),control2:CGPoint(x:37,y:36))
            p.addCurve(to:CGPoint(x:21,y:59),control1:CGPoint(x:37,y:54),control2:CGPoint(x:31,y:59))
            p.addCurve(to:CGPoint(x:5,y:45),control1:CGPoint(x:12,y:59),control2:CGPoint(x:6,y:54))
        },
        Path { p in // 4
            p.move(to:CGPoint(x:30,y:64))
            p.addLine(to:CGPoint(x:30,y:5))
            p.addLine(to:CGPoint(x:27,y:5))
            p.addLine(to:CGPoint(x:5,y:40))
            p.addLine(to:CGPoint(x:5,y:44))
            p.addLine(to:CGPoint(x:42,y:44))
        },
        Path { p in // 5
            p.move(to:CGPoint(x:38,y:5))
            p.addLine(to:CGPoint(x:8,y:5))
            p.addLine(to:CGPoint(x:6,y:31))
            p.addCurve(to:CGPoint(x:22,y:24),control1:CGPoint(x:11,y:26),control2:CGPoint(x:16,y:24))
            p.addCurve(to:CGPoint(x:37,y:41),control1:CGPoint(x:32,y:24),control2:CGPoint(x:37,y:31))
            p.addCurve(to:CGPoint(x:21,y:59),control1:CGPoint(x:37,y:52),control2:CGPoint(x:31,y:59))
            p.addCurve(to:CGPoint(x:5,y:46),control1:CGPoint(x:12,y:59),control2:CGPoint(x:6,y:54))
        },
        Path { p in // 6
            p.move(to:CGPoint(x:36,y:17))
            p.addCurve(to:CGPoint(x:22,y:5),control1:CGPoint(x:35,y:10),control2:CGPoint(x:30,y:5))
            p.addCurve(to:CGPoint(x:5,y:27),control1:CGPoint(x:11,y:5),control2:CGPoint(x:5,y:12))
            p.addLine(to:CGPoint(x:5,y:41))
            p.addCurve(to:CGPoint(x:21,y:59),control1:CGPoint(x:5,y:52),control2:CGPoint(x:11,y:59))
            p.addCurve(to:CGPoint(x:37,y:42),control1:CGPoint(x:31,y:59),control2:CGPoint(x:37,y:52))
            p.addCurve(to:CGPoint(x:21,y:26),control1:CGPoint(x:37,y:32),control2:CGPoint(x:31,y:26))
            p.addCurve(to:CGPoint(x:5,y:42),control1:CGPoint(x:11,y:26),control2:CGPoint(x:5,y:33))
        },
        Path { p in // 7
            p.move(to:CGPoint(x:1,y:5))
            p.addLine(to:CGPoint(x:37,y:5))
            p.addLine(to:CGPoint(x:37,y:9))
            p.addLine(to:CGPoint(x:13,y:62))
        },
        Path { p in // 8
            p.move(to:CGPoint(x:21,y:31))
            p.addCurve(to:CGPoint(x:6,y:18),control1:CGPoint(x:11,y:31),control2:CGPoint(x:6,y:26))
            p.addCurve(to:CGPoint(x:21,y:5),control1:CGPoint(x:6,y:10),control2:CGPoint(x:12,y:5))
            p.addCurve(to:CGPoint(x:36,y:18),control1:CGPoint(x:30,y:5),control2:CGPoint(x:36,y:10))
            p.addCurve(to:CGPoint(x:21,y:31),control1:CGPoint(x:36,y:26),control2:CGPoint(x:31,y:31))
            p.addCurve(to:CGPoint(x:5,y:45),control1:CGPoint(x:10,y:31),control2:CGPoint(x:5,y:36))
            p.addCurve(to:CGPoint(x:21,y:59),control1:CGPoint(x:5,y:54),control2:CGPoint(x:11,y:59))
            p.addCurve(to:CGPoint(x:37,y:45),control1:CGPoint(x:31,y:59),control2:CGPoint(x:37,y:54))
            p.addCurve(to:CGPoint(x:21,y:31),control1:CGPoint(x:37,y:36),control2:CGPoint(x:32,y:31))
        },
        Path { p in // 9
            p.move(to:CGPoint(x:6,y:47))
            p.addCurve(to:CGPoint(x:20,y:59),control1:CGPoint(x:7,y:54),control2:CGPoint(x:12,y:59))
            p.addCurve(to:CGPoint(x:37,y:37),control1:CGPoint(x:31,y:59),control2:CGPoint(x:37,y:52))
            p.addLine(to:CGPoint(x:37,y:23))
            p.addCurve(to:CGPoint(x:21,y:5),control1:CGPoint(x:37,y:12),control2:CGPoint(x:31,y:5))
            p.addCurve(to:CGPoint(x:5,y:22),control1:CGPoint(x:11,y:5),control2:CGPoint(x:5,y:12))
            p.addCurve(to:CGPoint(x:21,y:38),control1:CGPoint(x:5,y:32),control2:CGPoint(x:11,y:38))
            p.addCurve(to:CGPoint(x:37,y:22),control1:CGPoint(x:31,y:38),control2:CGPoint(x:37,y:31))
        }
    ]
}

struct ClockAppearanceSettings: View {
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:CalicoStore
    private var dateChoice:Binding<ClockDate> {
        Binding(get:{store.data.clockDate},set:{ format in
            var saved = store.data.faceCalendar ?? [:]
            saved["Shared"] = format.fields
            store.data.faceCalendar = saved
            store.persist()
        })
    }
    private func option(_ face:ClockLayout, at date:Date) -> some View {
        let chosen = store.data.currentFace == face
        return Button { store.chooseFace(face) } label: {
            VStack(spacing:4) {
                ClockFaceView(date:date,compact:true,previewLayout:face,thumbnail:true)
                    .frame(width:110,height:110)
                Text(face.title).font(.subheadline.bold()).foregroundStyle(chosen ? colors.text:ink)
            }.padding(.vertical,10).frame(maxWidth:.infinity)
                    .background(chosen ? colors.highlight(0.12):milk,in:RoundedRectangle(cornerRadius:18))
                .overlay(RoundedRectangle(cornerRadius:18).stroke(chosen ? colors.text:.clear,lineWidth:2))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(face.title).accessibilityAddTraits(chosen ? .isSelected:[])
    }
    var body: some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            VStack(alignment:.leading,spacing:10) {
                Text("Clock style").font(.headline)
                HStack(spacing:10) {
                    option(.numbered,at:tick.date)
                    option(.minimal,at:tick.date)
                }
                Text("Show date").font(.subheadline.bold())
                Picker("Show date",selection:dateChoice) {
                    ForEach(ClockDate.allCases,id:\.self) { format in
                        Text(format == .hidden ? "Off":format.text(tick.date)).tag(format)
                    }
                }.pickerStyle(.segmented)
                Toggle("Smooth second hand", isOn: Binding(
                    get: { store.data.sweep == true },
                    set: { store.data.sweep = $0; store.persist() }
                ))
                AccentChooser()
            }.foregroundStyle(ink).padding(.vertical,4)
        }
    }
}

struct ClockStage:View {
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @State private var controls = true
    @State private var reset = UUID()
    @AppStorage("clockBedsideBrightness") private var brightness = 0.45
    @State var bedside:Bool
    @State private var ambient = false
    init(bedside:Bool) {
        _bedside = State(initialValue:bedside)
    }
    var body:some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                TimelineView(.periodic(from:.now,by:1)) { tick in
                    if bedside || ambient {
                        Text(clockText(tick.date,.current,clock.use24))
                            .font(.system(size:min(geo.size.width*0.31,geo.size.height*0.64),weight:.medium,design:.rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.28)
                            .foregroundStyle(bedside ? Look.rgb(0xFF9979):.white).opacity(bedside ? brightness:1).padding()
                    } else {
                        let wide = geo.size.width > geo.size.height
                        let layout = wide ? AnyLayout(HStackLayout()):AnyLayout(VStackLayout())
                        layout {
                            ClockFaceView(date:tick.date,expanded:true)
                                .frame(maxWidth:min(geo.size.width*0.94,geo.size.height*0.8))
                        }.padding(12)
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
                 .onTapGesture { controls.toggle(); reset = UUID() }
                 .accessibilityAction(named:"Show controls") { controls = true; reset = UUID() }
                if controls {
                    VStack {
                        Spacer()
                        HStack {
                            Button { ambient = false; bedside.toggle(); reset = UUID() } label: {
                                Image(systemName:bedside ? "clock":"moon.fill").frame(width:44,height:44)
                            }.accessibilityLabel(bedside ? "Clock":"Bedside")
                            if !bedside {
                                Button { ambient.toggle(); reset = UUID() } label: {
                                    Image(systemName:ambient ? "clock":"textformat.123").frame(width:44,height:44)
                                }.accessibilityLabel(ambient ? "Show face":"Time only")
                            }
                            if bedside {
                                Slider(value:$brightness,in:0.1...1).frame(maxWidth:230)
                                    .accessibilityLabel("Bedside brightness").onChange(of:brightness) { _,_ in reset = UUID() }
                            }
                            Button { dismiss() } label: { Image(systemName:"xmark").frame(width:44,height:44) }.accessibilityLabel("Close")
                        }.foregroundStyle(.white).padding(5).background(.ultraThinMaterial,in:Capsule())
                            .environment(\.colorScheme,.dark).padding(.bottom,8)
                    }
                }
            }
        }.statusBarHidden()
        .task(id:reset) {
            try? await Task.sleep(for:.seconds(4))
            if !Task.isCancelled && !UIAccessibility.isVoiceOverRunning { controls = false }
        }
        .onChange(of: phase, initial: true) { _, value in
            UIApplication.shared.isIdleTimerDisabled = value == .active
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}



struct ClockComparison {
    let reference: Date
    let selected: Date

    init(reference: Date, hours: Double) {
        self.reference = reference
        selected = reference.addingTimeInterval(hours * 3600)
    }

    func localLabel(calendar: Calendar = .current) -> String {
        if selected == reference { return "Your time" }
        if calendar.isDate(selected, inSameDayAs: reference) { return "Today" }
        return selected < reference ? "Yesterday" : "Tomorrow"
    }

    func comparisonCue(calendar: Calendar = .current) -> String {
        guard selected != reference else { return "" }
        guard calendar.isDate(selected, inSameDayAs: reference) else {
            return localLabel(calendar: calendar)
        }
        let minutes = Int((abs(selected.timeIntervalSince(reference)) / 60).rounded())
        let amount = minutes < 60 ? "\(minutes)m" :
            "\(minutes / 60)" + (minutes % 60 == 0 ? "h" : "\u{00BD}h")
        return amount + (selected > reference ? " ahead" : " behind")
    }

}

// Comparison is temporary and never saved with the user's list of cities.
struct ClockComparisonSession {
    private(set) var hours = 0.0
    private(set) var deadline: ContinuousClock.Instant?
    private(set) var sliding = false
    enum ScrollArea: Hashable { case dashboard, cities }
    private var scrolling: Set<ScrollArea> = []

    mutating func select(_ value: Double, at now: ContinuousClock.Instant = ContinuousClock().now) {
        hours = value
        renew(at: now)
    }

    mutating func setSliding(_ active: Bool, at now: ContinuousClock.Instant = ContinuousClock().now) {
        sliding = active
        renew(at: now)
    }

    mutating func setScrolling(_ active: Bool, in area: ScrollArea = .dashboard,
                               at now: ContinuousClock.Instant = ContinuousClock().now) {
        if active { scrolling.insert(area) } else { scrolling.remove(area) }
        renew(at: now)
    }

    // An interruption can suppress the last idle or drag-ended event.
    mutating func interruptInteractions(at now: ContinuousClock.Instant = ContinuousClock().now) {
        guard sliding || !scrolling.isEmpty else { return }
        sliding = false
        scrolling.removeAll()
        renew(at: now)
    }

    private mutating func renew(at now: ContinuousClock.Instant) {
        deadline = hours == 0 || sliding || !scrolling.isEmpty ? nil : now.advanced(by: .seconds(120))
    }

    mutating func expireIfNeeded(at now: ContinuousClock.Instant = ContinuousClock().now) {
        if let deadline, now >= deadline { reset() }
    }

    mutating func reset() { self = Self() }
}

// The dashboard and the pinned comparison card share the same edges.
struct ClockSpacing {
    let viewport: CGSize
    init(_ viewport: CGSize) { self.viewport = viewport }

    var short: Bool { viewport.height < 600 }
    var compact: Bool { viewport.height < 670 }
    var narrow: Bool { viewport.width < 370 }
    var small: Bool { viewport.width < 395 }
    var outer: CGFloat { narrow ? 14 : (small ? 16 : 20) }
    var inset: CGFloat { narrow ? 12 : (small ? 14 : 16) }
    var gap: CGFloat { compact ? 6 : 8 }
    var section: CGFloat { short ? 8 : (compact ? 10 : 12) }
    var rowHeight: CGFloat { short ? 50 : (compact ? 52 : 56) }
    var timeSize: CGFloat { narrow ? 19 : (small ? 20 : 21) }

    // The mode switch lives outside this viewport. Reserve the action row.
    private var headerHeight: CGFloat { 44 + 3 * gap }

    var minimumFace: CGFloat { short ? 104 : 128 }
    func faceHeight(in scrollHeight: CGFloat) -> CGFloat {
        max(minimumFace, scrollHeight - headerHeight)
    }

    func cityLimit(title: CGFloat, controls: CGFloat) -> CGFloat {
        let room = max(0, viewport.height - title - controls - gap - 1)
        let afterFace = room - headerHeight - minimumFace
        // On exceptionally short screens both areas can scroll independently.
        return min(viewport.height * 0.46, room * 0.66, max(rowHeight, afterFace))
    }
}

// The scroll view and the fixed controls use one instant, even at midnight.
struct ClockComparisonLayout<Content: View>: View {
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = ClockComparisonSession()
    let spacing: ClockSpacing
    let content: (ClockComparison, CGFloat) -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
            let comparison = ClockComparison(reference: tick.date, hours: session.hours)
            VStack(spacing: 0) {
                GeometryReader { area in
                    content(comparison, area.size.height)
                        .onScrollPhaseChange { _, phase in
                            if scenePhase == .active { session.setScrolling(phase != .idle) }
                        }
                }
                if !clock.cityIDs.isEmpty {
                    ComparisonPanel(time: comparison, session: $session, spacing: spacing)
                        .frame(maxWidth: 610)
                        .padding(.horizontal, spacing.outer)
                        .padding(.bottom, spacing.gap)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onChange(of: clock.cityIDs.isEmpty) { _, empty in
            if empty { session.reset() }
        }
        .onDisappear { session.reset() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .inactive { session.interruptInteractions() }
            if phase == .background { session.reset() }
            if phase == .active { session.expireIfNeeded() }
        }
        .task(id: session.deadline) {
            guard let deadline = session.deadline else { return }
            do { try await ContinuousClock().sleep(until: deadline) }
            catch { return }
            session.expireIfNeeded()
        }
    }
}

// Project each touch onto the same track, independent of speed and event count.
struct ComparisonTrack {
    static let thumbWidth: CGFloat = 31
    static let limit = 12.0
    static let step = 0.5
    let travel: CGFloat

    init(width: CGFloat) {
        travel = max(1, width - Self.thumbWidth)
    }

    func center(for hours: Double) -> CGFloat {
        Self.thumbWidth / 2 + travel * CGFloat((hours / Self.limit + 1) / 2)
    }

    // Keep the finger's original contact point on the thumb. Taps elsewhere seek.
    func grabOffset(start: CGFloat, hours: Double) -> CGFloat {
        let delta = start - center(for: hours)
        return abs(delta) <= Self.thumbWidth / 2 ? delta : 0
    }

    func hours(at x: CGFloat, grab: CGFloat) -> Double {
        let distance = x - grab - center(for: 0)
        let hours = Double(distance) * (2 * Self.limit) / Double(travel)
        return min(Self.limit, max(-Self.limit, hours))
    }

    static func snapped(_ hours: Double) -> Double {
        min(limit, max(-limit, (hours / step).rounded() * step))
    }
}

private struct ComparisonSlider: View {
    @Environment(\.calicoColors) private var colors
    @Environment(\.layoutDirection) private var direction
    @Environment(\.scenePhase) private var phase
    @Binding var session: ClockComparisonSession
    @GestureState private var touching = false
    @State private var grab: CGFloat?
    @State private var position: Double?

    private func select(_ hours: Double) {
        let tick = ComparisonTrack.snapped(hours)
        if tick != session.hours { session.select(tick) }
    }

    private func move(_ drag: DragGesture.Value, width: CGFloat, track: ComparisonTrack) {
        // A second finger can press Back to now before the first finger lifts.
        guard phase == .active, grab == nil || session.sliding else { return }
        func distance(_ x: CGFloat) -> CGFloat { direction == .rightToLeft ? width - x : x }
        let offset = grab ?? track.grabOffset(start: distance(drag.startLocation.x), hours: session.hours)
        if grab == nil {
            grab = offset
            session.setSliding(true)
        }
        // Only this view follows sub-step motion. Cities update at half-hour boundaries.
        let raw = track.hours(at: distance(drag.location.x), grab: offset)
        position = raw
        select(raw)
    }

    private func finish() {
        guard grab != nil else { return }
        position = nil
        grab = nil
        if session.sliding { session.setSliding(false) }
    }

    var body: some View {
        GeometryReader { area in
            let width = area.size.width
            let track = ComparisonTrack(width: width)
            let center = track.center(for: session.sliding ? (position ?? session.hours) : session.hours)
            let now = track.center(for: 0)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.25)).frame(height: 6)
                // Fill only the interval between now and the comparison time.
                Capsule().fill(colors.sliderTint)
                    .frame(width: abs(center - now), height: 6)
                    .padding(.leading, min(center, now))
                Capsule().fill(colors.sliderTint)
                    .frame(width: 2, height: 12)
                    .padding(.leading, now - 1)
                Capsule().fill(Color.white)
                    .frame(width: ComparisonTrack.thumbWidth, height: 24)
                    .overlay {
                        HStack(spacing: 3) {
                            Image(systemName: "chevron.left")
                            Image(systemName: "chevron.right")
                        }
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color(white: 0.32))
                    }
                    .shadow(color: .black.opacity(0.19), radius: 4, y: 2)
                    .padding(.leading, center - ComparisonTrack.thumbWidth / 2)
            }
            .frame(width: width, height: 44, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .updating($touching) { _, active, _ in active = true }
                .onChanged { move($0, width: width, track: track) }
                .onEnded {
                    if grab != nil { move($0, width: width, track: track) }
                    finish()
                })
        }
        .frame(height: 44)
        .transaction { $0.animation = nil }
        // System gestures can cancel a drag without delivering onEnded.
        .onChange(of: touching) { _, active in if !active { finish() } }
        .onChange(of: phase) { _, state in if state != .active { finish() } }
        .onDisappear { finish() }
        .accessibilityElement(children: .ignore)
        .accessibilityAdjustableAction { adjustment in
            switch adjustment {
            case .increment: select(session.hours + ComparisonTrack.step)
            case .decrement: select(session.hours - ComparisonTrack.step)
            @unknown default: break
            }
        }
    }
}

// Keep the rows and controls together. Only the rows scroll when the list is tall.
private struct ComparisonPanel: View {
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Environment(\.calicoColors) private var colors
    @Environment(\.scenePhase) private var scenePhase
    @State private var rowsHeight: CGFloat?
    @State private var titleHeight: CGFloat = 36
    @State private var controlsHeight: CGFloat = 110
    let time: ClockComparison
    @Binding var session: ClockComparisonSession
    let spacing: ClockSpacing

    var body: some View {
        let active = time.selected != time.reference
        let outline = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let limit = spacing.cityLimit(title: titleHeight, controls: controlsHeight)
        let estimate = CGFloat(clock.cityIDs.count) * spacing.rowHeight + 4
        let cityBackground = colors.highlight(0.06).opacity(active ? 0.32 : 0)
        VStack(spacing: 0) {
            Text("Compare time zones")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.text)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, spacing.inset).padding(.top, spacing.section + 2).padding(.bottom, 4)
                .background(cityBackground)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    titleHeight = $0
                }
            ScrollView {
                ComparisonCities(comparison: time, spacing: spacing)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        rowsHeight = $0
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(rowsHeight ?? estimate, limit))
            .background(cityBackground)
            .onScrollPhaseChange { _, phase in
                if scenePhase == .active { session.setScrolling(phase != .idle, in: .cities) }
            }
            colors.sliderTint.opacity(0.22).frame(height: 1)
            ComparisonBar(time: time, session: $session, use24: clock.use24, spacing: spacing)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    controlsHeight = $0
                }
        }
        .background(paper)
        .clipShape(outline)
        .overlay {
            outline.strokeBorder(active ? colors.sliderTint.opacity(0.36) : ruleColor, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

private struct ComparisonCities: View {
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Environment(\.calicoColors) private var colors
    let comparison: ClockComparison
    let spacing: ClockSpacing

    var body: some View {
        let now = comparison.selected
        VStack(alignment:.leading,spacing:0) {
            ForEach(clock.selectedCities) { city in
                let id = city.id
                if let zone = TimeZone(identifier:city.timeZoneID) {
                    let components = Calendar.current.dateComponents(in:zone,from:now)
                    if id != clock.cityIDs.first { Divider().padding(.horizontal, spacing.inset) }
                    HStack(spacing: 0) {
                        VStack(alignment:.leading,spacing:2) {
                            Text(city.shortLabel)
                                .font((spacing.narrow ? Font.subheadline : (spacing.small ? Font.callout : Font.body)).weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                            Text(now.formatted(Date.FormatStyle(timeZone: zone).weekday(.abbreviated).month(.abbreviated).day()))
                                .font(.caption).foregroundStyle(dim)
                        }
                        Spacer(minLength: spacing.narrow ? 4 : 8)
                        let daytime = (6..<18).contains(components.hour ?? 0)
                        Image(systemName:daytime ? "sun.max.fill":"moon.fill")
                            .font(.subheadline).foregroundStyle(colors.text).frame(width: 20)
                            .padding(.trailing, spacing.narrow ? 4 : 6)
                            .accessibilityHidden(true)
                        // Reserve two hour digits so the icons stay aligned across noon and midnight.
                        ZStack(alignment:.trailing) {
                            Text(clock.use24 ? "00:00":"00:00 AM").hidden().accessibilityHidden(true)
                            Text(clockText(now,zone,clock.use24))
                                .foregroundStyle(comparison.selected == comparison.reference ? ink : colors.text)
                        }.digits(spacing.timeSize).layoutPriority(1)
                    }
                    .padding(.horizontal, spacing.inset)
                    .padding(.vertical, spacing.section - 3)
                    .frame(minHeight: spacing.rowHeight)
                    .contentShape(Rectangle()).contextMenu {
                        Button("Remove",role:.destructive) {
                            clock.removeCity(id)
                        }
                    }.draggable(city.id)
                    .dropDestination(for: String.self) { values, _ in
                        guard values.count == 1, let source = values.first else { return false }
                        return clock.moveLocalCity(source, to: id)
                    }
                    .accessibilityAction(named: "Remove city") { clock.removeCity(id) }
                }
            }
        }
        .padding(.bottom, 4)
    }
}

private struct ComparisonBar: View {
    @Environment(\.calicoColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    let time: ClockComparison
    @Binding var session: ClockComparisonSession
    let use24: Bool
    let spacing: ClockSpacing
    private var hours: Double { session.hours }

    @ScaledMetric(relativeTo: .title2) private var comparisonSize: CGFloat = 26
    private var instruction: some View {
        Text("Slide to preview city times")
            .font(.footnote.weight(.medium))
            .foregroundStyle(colors.text)
            // VoiceOver announces the slider's adjustable action and half-hour step.
            .accessibilityHidden(true)
    }

    private var readout: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(clockText(time.selected, .current, use24))
                .font(.system(size: comparisonSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(hours == 0 ? ink : colors.text)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .layoutPriority(1)
            if hours != 0 {
                Text(time.comparisonCue())
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(colors.text)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(0.82)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var slider: some View {
        ComparisonSlider(session: $session)
            .accessibilityLabel("Compare time zones")
            .accessibilityValue(clockText(time.selected, .current, use24) + ", " +
                (hours == 0 ? "current time" : time.comparisonCue()))
            .accessibilityHint("Adjust in half-hour steps to compare all cities.")
    }

    private var reset: some View {
        Button { session.reset() } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.uturn.backward").accessibilityHidden(true)
                Text("Back to now")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(colors.text)
            .padding(.horizontal, spacing.small ? 8 : 10).padding(.vertical, 7)
            .background(paper, in: Capsule())
            .overlay(Capsule().strokeBorder(colors.text.opacity(0.20)))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows the current time in every city")
        // Reserve the same space when crossing zero so the slider never moves.
        .opacity(hours == 0 ? 0 : 1)
        .disabled(hours == 0)
        .accessibilityHidden(hours == 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Choose by screen width and text size, never by the current time string.
            if !spacing.narrow && typeSize <= .large {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        instruction
                        readout
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    reset.fixedSize(horizontal: true, vertical: false)
                }
            } else if !typeSize.isAccessibilitySize {
                HStack(spacing: 8) {
                    instruction
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    reset.fixedSize(horizontal: true, vertical: false)
                }
                readout
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    instruction
                    readout
                    reset
                }
            }
            slider
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, spacing.inset)
        .padding(.top, spacing.narrow ? 4 : spacing.section)
        .padding(.bottom, spacing.short ? 2 : 4)
        .background(colors.highlight(0.12).opacity(0.80))
    }
}

struct CalicoFacePanel: View {
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @EnvironmentObject var store: CalicoStore
    let comparison: ClockComparison
    let faceHeight: CGFloat

    var body: some View {
        VStack(spacing:16) {
            ClockFaceView(date:comparison.reference)
                .frame(maxWidth:326,maxHeight:326)
                .frame(height:faceHeight,alignment:.center)
                .contentShape(Rectangle())
                .simultaneousGesture(DragGesture(minimumDistance:24).onEnded { gesture in
                    let delta = gesture.translation
                    if abs(delta.width) > max(36,abs(delta.height)*1.35) { store.stepFace() }
                })
                .contextMenu {
                    Button("Full screen") { store.stage = .face }
                    Button("Bedside mode") { store.stage = .bedside }
                }
            if clock.cityIDs.isEmpty {
                EmptyToolList(symbol:"globe",title:"Compare time zones",hint:"Tap Add city to see the time somewhere else.")
            }
        }
    }
}

func dialSeconds(_ date:Date, calendar:Calendar = .current) -> Double {
    let hours = calendar.component(.hour,from:date)
    let minutes = calendar.component(.minute,from:date)
    let seconds = calendar.component(.second,from:date)
    return Double(hours*3600 + minutes*60 + seconds)
}
