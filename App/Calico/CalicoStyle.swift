import SwiftUI
import UIKit


struct Look {
    static func adaptive(_ light:Int,_ dark:Int) -> Color {
        Color(uiColor:UIColor { traits in
            let n = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red:CGFloat(n>>16)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:1)
        })
    }
    static func rgb(_ n:Int) -> Color {
        return Color(red:Double(n>>16)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255)
    }
}
var milk:Color { .curranSurface }
var paper:Color { .curranBackground }
var ink:Color { Look.adaptive(0x2A2826,0xFAFAF9) }
var dim:Color { Look.adaptive(0x635F5B,0xC7C5C2) }
var ruleColor:Color { ink.opacity(0.13) }
struct CalicoColors {
    let name:String
    let light:Int
    let dark:Int
    let text:Color
    let button:Color
    var accent:Color { Look.adaptive(light,dark) }
    private var isSky:Bool { name == Self.skyBlue.name }
    var switchTint:Color {
        if name == Self.beach.name { return Look.adaptive(0x008B83,0x00847E) }
        if name == Self.forest.name { return Look.adaptive(0x287451,0x36825B) }
        if isSky { return Look.adaptive(0x2486BB,0x2784B6) }
        return name == "Black/White" ? Look.adaptive(light,0x777B7D):accent
    }
    var sliderTint:Color { isSky ? Look.adaptive(0x1179AD,0x7ACEFF):text }
    func highlight(_ opacity:Double) -> Color {
        isSky ? Look.adaptive(0xDCEFFC,0x183549):accent.opacity(opacity)
    }
    var label:Color {
        if isSky { return Look.rgb(0x12293A) }
        if name == "Yellow" { return Look.rgb(0x211B0B) }
        if name == "Black/White" { return Look.adaptive(0xFFFFFF,0x191B1B) }
        return .white
    }
    static let beach = CalicoColors(name:"Beach",light:0xF45765,dark:0xFF9A9D,
        text:.curranAccent,button:.curranButton)
    static let forest = CalicoColors(name:"Forest",light:0x287451,dark:0xA4DDB6,
        text:Look.adaptive(0x205D43,0xA4DDB6),button:Look.rgb(0x205D43))
    static let skyBlue = CalicoColors(name:"Sky Blue",light:0x43B3ED,dark:0x7ACEFF,
        text:Look.adaptive(0x075E8C,0x90D8FF),button:Look.adaptive(0x92D8FF,0x82D1FF))
    static let options:[CalicoColors] = [
        beach,
        forest,
        CalicoColors(name:"Black/White",light:0x232525,dark:0xF7F7F5,text:Look.adaptive(0x222423,0xFFFFFF),button:Look.adaptive(0x232525,0xF7F7F5)),
        CalicoColors(name:"Green",light:0x08BFBC,dark:0x4BD7CE,text:Look.adaptive(0x006B69,0x78E9DF),button:Look.adaptive(0x006461,0x006F6B)),
        CalicoColors(name:"Red",light:0xE03943,dark:0xFF7176,text:Look.adaptive(0xAE202C,0xFF989C),button:Look.adaptive(0xAD2032,0xB32638)),
        CalicoColors(name:"Yellow",light:0xF3BE1F,dark:0xFFE36E,text:Look.adaptive(0x805A00,0xFFE175),button:Look.adaptive(0xF3BE1F,0xFFE36E)),
        CalicoColors(name:"Orange",light:0xF27B21,dark:0xFFA45E,text:Look.adaptive(0xA03D00,0xFFB87F),button:Look.adaptive(0xA23F04,0xAD4708)),
        CalicoColors(name:"Blue",light:0x245FD5,dark:0x739DFF,text:Look.adaptive(0x194FBD,0x9BBEFF),button:Look.adaptive(0x194FB5,0x285BBF)),
        CalicoColors(name:"Pink",light:0xE54F95,dark:0xFF8FC4,text:Look.adaptive(0xAC205F,0xFFA7D1),button:Look.adaptive(0xA91C5A,0xAE286A)),
        skyBlue,
    ]
    static func named(_ name:String?) -> CalicoColors {
        guard let name else { return beach }
        if name == "Light Blue" { return skyBlue }
        return options.first { $0.name == name } ?? beach
    }
}

private struct CalicoColorKey:EnvironmentKey {
    static let defaultValue = CalicoColors.beach
}
extension EnvironmentValues {
    var calicoColors:CalicoColors {
        get { self[CalicoColorKey.self] }
        set { self[CalicoColorKey.self] = newValue }
    }
}

struct AccentChooser:View {
    @EnvironmentObject var store:CalicoStore
    @Environment(\.calicoColors) private var colors
    var body:some View {
        VStack(alignment:.leading,spacing:4) {
            HStack {
                Text("Color").font(.subheadline.bold())
                Spacer()
                Text(colors.name).font(.subheadline).foregroundStyle(dim)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 0)], spacing: 4) {
                ForEach(CalicoColors.options,id:\.name) { choice in
                    let selected = choice.name == colors.name
                    Button {
                        store.data.accentName = choice.name
                        store.persist()
                    } label: {
                        ZStack {
                            Circle().fill(choice.accent).padding(4)
                            if selected {
                                Circle().strokeBorder(ink,lineWidth:2)
                                Image(systemName:"checkmark").font(.caption.bold())
                                    .foregroundStyle(paper).frame(width:17,height:17).background(ink,in:Circle())
                            }
                        }.aspectRatio(1,contentMode:.fit).frame(maxWidth:42)
                            .frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(choice.name)
                        .accessibilityAddTraits(selected ? .isSelected:[])
                }
            }
        }
    }
}

extension View {
    func panel(vertical:CGFloat = 17) -> some View {
        padding(.horizontal,17).padding(.vertical,vertical).background(milk,in:RoundedRectangle(cornerRadius:24))
            .overlay(RoundedRectangle(cornerRadius:24).strokeBorder(ruleColor))
    }
    func digits(_ size: CGFloat, minimum:CGFloat = 0.45) -> some View {
        font(.system(size:size,weight:.medium,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(minimum)
    }
}

struct EmptyToolList:View {
    @Environment(\.calicoColors) private var colors
    let symbol:String
    let title:String
    let hint:String
    var body:some View {
        VStack(spacing:7) {
            Image(systemName:symbol).font(.title).foregroundStyle(colors.text).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(hint).font(.subheadline).foregroundStyle(dim).multilineTextAlignment(.center)
        }.frame(maxWidth:.infinity).panel()
    }
}

struct ToneArtwork:View {
    let name:String
    var size:CGFloat = 28
    var body:some View {
        Image(name == "System" ? "WakeSystem":"Tone"+name)
            .renderingMode(.original).resizable().scaledToFit()
            .frame(width:size,height:size)
            .clipShape(RoundedRectangle(cornerRadius:size*0.27,style:.continuous))
            .accessibilityHidden(true)
    }
}

struct ToneChoices:View {
    @Environment(\.calicoColors) private var colors
    @Binding var selection:String
    let choices:[String]
    var columns:Int? = nil
    var body:some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:columns ?? choices.count),spacing:8) {
            ForEach(choices,id:\.self) { item in
                Button { selection = item } label: {
                    VStack(spacing:4) {
                        ToneArtwork(name:item,size:36)
                        Text(item).font(.caption.weight(.medium)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.72)
                    }.frame(maxWidth:.infinity).padding(.vertical,8)
                        .background(paper,in:RoundedRectangle(cornerRadius:14))
                        .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(selection == item ? colors.text:ruleColor,lineWidth:selection == item ? 2:1))
                }.buttonStyle(.plain).accessibilityAddTraits(selection == item ? .isSelected:[])
            }
        }
    }
}
