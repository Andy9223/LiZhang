import SwiftUI

extension Color {
  init(hex: Int) {
    self.init(
      red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
      blue: Double(hex & 255) / 255)
  }
  static let ink = Color(hex: 0x302E2B)
  static let clay = Color(hex: 0xAC492C)
  static let amberClay = Color(hex: 0xCE6845)
  static let apricot = Color(hex: 0xFFBB91)
  static let mist = Color(hex: 0xF8F6F1)
  static let dim = Color(hex: 0x746C64)
  static let coral = Color(hex: 0xB52F34)
  static let rule = Color(hex: 0xEAE4DB)
}
extension Category {
  var tint: Color {
    let colors = [
      0xC05630, 0x516D97, 0x995881, 0x826A55, 0x7962A1, 0xC14651,
      0x536389, 0xAC6425, 0x99701C, 0xBA576D, 0x66527F, 0x706D69,
    ]
    return income ? .clay : Color(hex: colors[Self.allCases.firstIndex(of: self)!])
  }
}
extension View {
  func card(_ pad: CGFloat = 16) -> some View {
    padding(pad).frame(maxWidth: .infinity, alignment: .leading).background(
      Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous)
    )
    .overlay {
      RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(
        Color.rule.opacity(0.8), lineWidth: 0.75
      ).allowsHitTesting(false)
    }
  }
  func numeral(_ size: CGFloat = 16, _ weight: Font.Weight = .semibold) -> some View {
    font(.system(size: size, weight: weight, design: .rounded)).monospacedDigit().lineLimit(1)
      .minimumScaleFactor(0.55)
  }
  func hint() -> some View { font(.system(size: 13)).foregroundStyle(Color.dim) }
  func inputMoney() -> some View {
    #if os(iOS)
      keyboardType(.decimalPad)
    #else
      self
    #endif
  }
  func sheetSize() -> some View {
    #if os(macOS)
      frame(width: 452, height: 730)
    #else
      self
    #endif
  }
}
struct Glyph: View {
  let icon: String
  var color: Color = .clay
  var size: CGFloat = 42
  init(_ icon: String, _ color: Color = .clay, _ size: CGFloat = 42) {
    self.icon = icon
    self.color = color
    self.size = size
  }
  var body: some View {
    Image(systemName: icon).font(.system(size: size * 0.43, weight: .semibold)).foregroundStyle(
      color
    )
    .frame(width: size, height: size).background(color.opacity(0.11), in: Circle())
  }
}
struct RoundButton: View {
  let icon: String, label: String, action: () -> Void
  init(_ icon: String, _ label: String, _ action: @escaping () -> Void) {
    self.icon = icon
    self.label = label
    self.action = action
  }
  var body: some View {
    Button(action: action) {
      Image(systemName: icon).font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44)
        .background(.white, in: Circle()).overlay {
          Circle().strokeBorder(Color.rule, lineWidth: 0.75)
        }
    }.accessibilityLabel(label)
  }
}
struct Action: View {
  let title: String, icon: String
  var filled: Bool
  var run: () -> Void
  init(_ title: String, _ icon: String = "", _ filled: Bool = true, _ run: @escaping () -> Void) {
    self.title = title
    self.icon = icon
    self.filled = filled
    self.run = run
  }
  var body: some View {
    Button(action: run) {
      HStack(spacing: 7) {
        if !icon.isEmpty { Image(systemName: icon) }
        Text(title).lineLimit(1).minimumScaleFactor(0.7)
      }.font(.system(size: 16, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 49)
        .foregroundStyle(filled ? Color.white : Color.clay).background(
          filled ? Color.clay : Color.clay.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
    }
  }
}
struct Track: View {
  var value: Double
  var color: Color = .amberClay
  var base: Color = .rule
  var body: some View {
    GeometryReader { p in
      Capsule().fill(base).overlay(alignment: .leading) {
        Capsule().fill(color).frame(width: p.size.width * min(1, max(0, value)))
      }
    }.frame(height: 7)
  }
}
struct Empty: View {
  let icon: String, title: String, tip: String
  init(_ icon: String, _ title: String, _ tip: String) {
    self.icon = icon
    self.title = title
    self.tip = tip
  }
  var body: some View {
    VStack(spacing: 10) {
      Glyph(icon, .clay, 54)
      Text(title).font(.headline)
      Text(tip).hint().multilineTextAlignment(.center)
    }.frame(maxWidth: .infinity).padding(.vertical, 20).card().multilineTextAlignment(.center)
  }
}
/// A quiet illustration of the three rods in the app icon.
struct BeadMark: View {
  var body: some View {
    Canvas { canvas, size in
      let w = size.width
      let h = size.height
      let line = Color.apricot.opacity(0.45)
      for (col, positions) in [[0.18, 0.69, 0.88], [0.18, 0.57, 0.88], [0.18, 0.45, 0.88]]
        .enumerated()
      {
        let x = w * (CGFloat(col) + 0.5) / 3
        let rod = Path(
          roundedRect: CGRect(x: x - 0.9, y: 0, width: 1.8, height: h), cornerRadius: 1)
        canvas.fill(rod, with: .color(line))
        for (i, pos) in positions.enumerated() {
          let frame = CGRect(
            x: x - w * 0.127, y: h * (pos - 0.075), width: w * 0.254, height: h * 0.15)
          canvas.fill(
            Path(ellipseIn: frame),
            with: .color(i == 1 && col == 2 ? .apricot : Color(hex: 0x95634F)))
        }
      }
      canvas.fill(
        Path(roundedRect: CGRect(x: 0, y: h * 0.342, width: w, height: 2.2), cornerRadius: 1),
        with: .color(line))
    }.aspectRatio(1.33, contentMode: .fit).accessibilityHidden(true).allowsHitTesting(false)
  }
}
struct LedgerSurface: View {
  var body: some View {
    LinearGradient(
      colors: [Color(hex: 0x302B28), Color(hex: 0x453128)], startPoint: .bottomLeading,
      endPoint: .topTrailing)
  }
}
struct AmountTitle: View {
  let value: Cents
  var hidden = false
  var size: CGFloat = 40
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 4) {
      Text("¥").font(.system(size: size * 0.65, weight: .medium, design: .rounded))
      Text(hidden ? "••••••" : money(value, unit: false)).numeral(size, .semibold)
    }.accessibilityElement(children: .combine)
  }
}
struct Page<Content: View>: View {
  let content: Content
  init(@ViewBuilder content: () -> Content) { self.content = content() }
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 14) { content }.padding(.horizontal, 18).padding(
        .vertical, 12)
    }
    .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
  }
}
struct Modal<Content: View>: View {
  @Environment(\.dismiss) var dismiss
  @EnvironmentObject var store: Store
  let title: String, content: Content
  init(_ title: String, @ViewBuilder content: () -> Content) {
    self.title = title
    self.content = content()
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Text(title).font(.title2.bold())
        Spacer()
        RoundButton("xmark", "关闭") { dismiss() }
      }.padding(.horizontal, 18).padding(.top, 15).padding(.bottom, 4)
      content
    }.foregroundStyle(Color.ink).background(Color.mist).buttonStyle(.plain).textFieldStyle(.plain)
      .tint(.clay).sheetSize().preferredColorScheme(.light)
      .alert(
        "理账",
        isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })
      ) {
        Button("知道了") { store.problem = nil }
      } message: {
        Text(store.problem ?? "")
      }
  }
}
struct Field: View {
  let name: String, placeholder: String
  @Binding var text: String
  var numeric: Bool
  init(_ name: String, _ placeholder: String, _ text: Binding<String>, _ numeric: Bool = false) {
    self.name = name
    self.placeholder = placeholder
    _text = text
    self.numeric = numeric
  }
  var body: some View {
    HStack(spacing: 12) {
      Text(name).font(.system(size: 15, weight: .medium)).fixedSize()
      if numeric {
        TextField(placeholder, text: $text).inputMoney().multilineTextAlignment(.trailing).numeral()
      } else {
        TextField(placeholder, text: $text).multilineTextAlignment(.trailing)
      }
    }.frame(minHeight: 34)
  }
}
struct Chip: View {
  var name: String, on: Bool
  let action: () -> Void
  init(_ name: String, _ on: Bool, _ action: @escaping () -> Void) {
    self.name = name
    self.on = on
    self.action = action
  }
  var body: some View {
    Button(action: action) {
      Text(name).font(.system(size: 14, weight: .medium)).padding(.horizontal, 14).frame(height: 34)
        .foregroundStyle(on ? Color.white : .ink).background(
          on ? Color.ink : .white, in: Capsule())
    }
  }
}
struct Heading: View {
  let title: String
  init(_ title: String) { self.title = title }
  var body: some View { Text(title).font(.system(size: 19, weight: .bold)) }
}
struct ItemRow: View {
  let e: Entry
  var hidden = false
  var body: some View {
    HStack(spacing: 12) {
      Glyph(e.category.symbol, e.category.tint)
      VStack(alignment: .leading, spacing: 5) {
        Text(e.title).font(.system(size: 16, weight: .medium)).lineLimit(1)
        HStack(spacing: 5) {
          if !e.pictures.isEmpty { Image(systemName: "photo.on.rectangle") }
          Text(
            ([e.merchant.isEmpty ? fmt(e.date, "HH:mm") : e.category.rawValue]
              + e.tags.map { "#" + $0 } + (e.note.isEmpty ? [] : [e.note])).joined(separator: "  ")
          ).lineLimit(1)
        }.hint()
      }
      Spacer(minLength: 3)
      Text(hidden ? "••••" : (e.income ? "+" : "−") + money(e.amount, unit: false)).numeral(17)
        .foregroundStyle(
          e.income ? Color.clay : .ink
        ).layoutPriority(1)
    }.padding(.vertical, 5).contentShape(Rectangle())
  }
}
struct Entries: View {
  let items: [Entry]
  var hidden = false
  let open: (Entry) -> Void
  var body: some View {
    let groups = Dictionary(grouping: items, by: { day($0.date) })
    ForEach(groups.keys.sorted(by: >), id: \.self) { date in
      let rows = groups[date]!.sorted { $0.date > $1.date }
      VStack(spacing: 12) {
        HStack {
          Text(dateLabel(date) + "  " + fmt(date, "EEE")).font(.system(size: 14, weight: .semibold))
          Spacer()
          if !hidden && rows.income > 0 { Text("收 " + money(rows.income)).numeral(12, .medium) }
          if !hidden && rows.expenses > 0 { Text("支 " + money(rows.expenses)).numeral(12, .medium) }
        }.foregroundStyle(Color.dim)
        ForEach(rows) { e in
          if e.id != rows.first?.id { Divider().padding(.leading, 54) }
          Button {
            open(e)
          } label: {
            ItemRow(e: e, hidden: hidden)
          }
        }
      }.card()
    }
  }
}
