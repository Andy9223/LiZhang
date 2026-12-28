import SwiftUI
import UniformTypeIdentifiers

enum Route: Identifiable {
  case edit(Entry, Bool)
  case search, budget
  case plan(Plan)
  case goal(Goal)
  case calendar
  var id: String { String(describing: self) }
}
struct Root: View {
  @EnvironmentObject var store: Store
  @Environment(\.scenePhase) var phase
  @State var tab = 0
  @State var selected = month(Date())
  @State var route: Route?
  @State var hidden = false
  var items: [Entry] { store.book.entries.within(selected, shift(selected, 1, .month)) }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 9) {
        Text(["理账", "收支分析", "基金定投", "存钱目标"][tab])
          .font(.system(size: 25, weight: .bold, design: .serif))
          .lineLimit(1).minimumScaleFactor(0.8)
        if tab < 2 {
          Button {
            route = .calendar
          } label: {
            HStack(spacing: 5) {
              Text(
                fmt(
                  selected,
                  cal.component(.year, from: selected) == cal.component(.year, from: Date())
                    ? "M月" : "yy年M月")
              )
              .font(.system(size: 15, weight: .medium))
              Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
            }.foregroundStyle(Color.dim).padding(.horizontal, 7).frame(height: 44).contentShape(
              Rectangle())
          }.accessibilityLabel("选择月份，" + fmt(selected, "yyyy年M月"))
        }
        Spacer()
        if tab == 2 {
          RoundButton("arrow.clockwise", "检查公告") { Task { await store.refresh(force: true) } }
        }
        RoundButton("magnifyingglass", "搜索与导出") { route = .search }
        RoundButton("slider.horizontal.3", "预算与设置") { route = .budget }
      }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 3)
      if store.locked { Text("账本读取失败，写入已暂停").foregroundStyle(Color.coral) }
      Group {
        switch tab {
        case 0: home
        case 1: Analytics(selected: selected, open: { route = .edit($0, false) })
        case 2: Funds(route: $route)
        default: Goals(route: $route)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity).id(tab)
      HStack(spacing: 0) {
        nav(0, "账本", "book.closed")
        nav(1, "分析", "chart.bar")
        Button {
          route = .edit(Entry(), false)
        } label: {
          Image(systemName: "plus").font(.system(size: 23, weight: .semibold)).foregroundStyle(
            Color.white
          ).frame(width: 54, height: 54).background(Color(hex: 0xC15835), in: Circle()).shadow(
            color: .amberClay.opacity(0.25), radius: 5, y: 3)
        }.accessibilityLabel("记一笔").padding(.horizontal, 9)
        nav(2, "定投", "chart.line.uptrend.xyaxis")
        nav(3, "目标", "flag")
      }.padding(.horizontal, 12).padding(.vertical, 7).background(.white).overlay(alignment: .top) {
        Color.rule.frame(height: 0.6)
      }
    }.background(Color.mist).foregroundStyle(Color.ink).buttonStyle(.plain).tint(.clay)
      .preferredColorScheme(.light).environment(\.locale, Locale(identifier: "zh_CN")).environment(
        \.timeZone, cal.timeZone
      )
      .sheet(item: $route) { r in
        switch r {
        case .edit(let e, let scan): Editor(initial: e, scanning: scan)
        case .search: FindBills()
        case .budget: Budget()
        case .plan(let p): PlanEditor(initial: p)
        case .goal(let g): GoalEditor(initial: g)
        case .calendar: MonthPicker(selected: $selected)
        }
      }
      .alert(
        "理账",
        isPresented: Binding(
          get: { store.problem != nil && route == nil }, set: { if !$0 { store.problem = nil } })
      ) {
        Button("知道了") { store.problem = nil }
      } message: {
        Text(store.problem ?? "")
      }
      .task(id: phase) {
        guard phase == .active else { return }
        while !Task.isCancelled {
          store.generate()
          await store.refresh()
          try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
      }
      .onChange(of: phase) { _, new in
        #if os(iOS)
          if new == .background && !store.book.codes.isEmpty { Background.schedule() }
        #endif
      }
  }
  func nav(_ index: Int, _ name: String, _ icon: String) -> some View {
    Button {
      tab = index
    } label: {
      VStack(spacing: 4) {
        Image(systemName: icon).symbolVariant(index == tab ? .fill : .none).font(
          .system(size: 20, weight: .medium)
        ).frame(height: 25)
          .overlay(alignment: .topTrailing) {
            if index == 2
              && (!store.book.pending.isEmpty || store.book.notices.contains(where: { !$0.read }))
            {
              Circle().fill(Color.coral).frame(width: 8, height: 8).offset(x: 6)
            }
          }
        Text(name).font(.system(size: 12, weight: .medium))
      }.frame(maxWidth: .infinity).foregroundStyle(index == tab ? Color.clay : .dim).contentShape(
        Rectangle())
    }.accessibilityLabel(name)
  }
  var home: some View {
    let b = store.book
    let list = items
    let spent = list.expenses
    let income = list.income
    let today = b.entries.within(day(Date()), shift(day(Date()), 1)).expenses
    let current = selected == month(Date())
    return Page {
      VStack(alignment: .leading, spacing: 13) {
        HStack(spacing: 10) {
          VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
              Text(current ? "本月支出" : "月支出").font(.system(size: 15, weight: .medium))
              Button {
                hidden.toggle()
              } label: {
                Image(systemName: hidden ? "eye.slash" : "eye").frame(width: 34, height: 32)
              }.accessibilityLabel(hidden ? "显示收支" : "隐藏收支")
            }.foregroundStyle(Color.white.opacity(0.84))
            AmountTitle(value: spent, hidden: hidden)
          }.layoutPriority(1)
          Spacer(minLength: 0)
          BeadMark().frame(maxWidth: 83, maxHeight: 68)
        }
        Rectangle().fill(Color.white.opacity(0.14)).frame(height: 0.6)
        HStack(spacing: 16) {
          summary("收入", income, "arrow.down.left")
          summary("结余", income - spent, "equal")
        }
      }.padding(.horizontal, 21).padding(.vertical, 17).foregroundStyle(.white)
        .background(LedgerSurface()).clipShape(
          RoundedRectangle(cornerRadius: 24, style: .continuous))
      if !b.pending.isEmpty || b.notices.contains(where: { !$0.read }) {
        Button {
          tab = 2
        } label: {
          HStack {
            Image(systemName: "clock.badge.checkmark")
            Text(!b.pending.isEmpty ? "\(b.pending.count) 笔投资待确认" : "有新的基金公告").font(
              .system(size: 15, weight: .medium))
            Spacer()
            Image(systemName: "chevron.right")
          }.font(.system(size: 15, weight: .medium)).foregroundStyle(Color(hex: 0x924020)).padding(
            .horizontal, 16
          ).frame(minHeight: 46).background(
            Color(hex: 0xF8E8DC), in: RoundedRectangle(cornerRadius: 16))
        }
      }
      Button {
        route = .budget
      } label: {
        VStack(spacing: 16) {
          if b.monthly == 0 && b.daily == 0 {
            HStack {
              Glyph("gauge.with.dots.needle.50percent")
              VStack(alignment: .leading, spacing: 4) {
                Text("设置消费预算").font(.headline)
                Text("按月或按天管理支出，超支时提醒").hint()
              }
              Spacer()
              Image(systemName: "chevron.right").hint()
            }
          }
          if b.monthly > 0 { budgetLine("月预算", spent, b.monthly) }
          if b.daily > 0 && current { budgetLine("日预算", today, b.daily) }
          if !current && b.monthly == 0 && b.daily > 0 { Text("仅本月显示日预算 · 调整预算").hint() }
        }.card()
      }
      HStack {
        Heading("收支明细")
        if !list.isEmpty { Text("\(list.count) 笔").hint() }
        Spacer()
        if !list.isEmpty {
          Button {
            route = .edit(Entry(), true)
          } label: {
            Label("图片导入", systemImage: "viewfinder").font(.system(size: 14, weight: .semibold))
              .foregroundStyle(Color.clay).padding(.vertical, 7)
          }
        }
      }
      if list.isEmpty {
        VStack(spacing: 12) {
          Glyph("receipt", .clay, 50)
          Text(current ? "记下第一笔收支" : "这个月暂无记录").font(.headline)
          Text("从账单截图识别，或手动填写").hint()
          HStack {
            Action("图片导入", "photo", false) { route = .edit(Entry(), true) }
            Action("记一笔", "plus") { route = .edit(Entry(), false) }
          }
        }.padding(.vertical, 8).card()
      } else {
        Entries(items: list, hidden: hidden) { route = .edit($0, false) }
      }
    }
  }
  func summary(_ name: String, _ n: Cents, _ icon: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 5) {
        Image(systemName: icon).foregroundStyle(Color.apricot)
        Text(name)
      }.font(.system(size: 13)).foregroundStyle(.white.opacity(0.85))
      Text(hidden ? "••••" : money(n)).numeral(18)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  func budgetLine(_ title: String, _ spent: Cents, _ cap: Cents) -> some View {
    VStack(spacing: 9) {
      HStack {
        Text(title).font(.system(size: 15, weight: .semibold))
        Text(hidden ? "••••" : money(cap)).hint()
        Spacer()
        Text(hidden ? "••••" : (spent > cap ? "超出 " : "剩余 ") + money(abs(cap - spent))).numeral(14)
          .foregroundStyle(
            spent > cap ? Color.coral : .clay)
      }
      Track(value: hidden ? 0 : ratio(spent, cap), color: spent > cap ? .coral : .amberClay)
    }
  }
}
struct MonthPicker: View {
  @Environment(\.dismiss) var close
  @Binding var selected: Date
  @State var year = cal.component(.year, from: Date())
  var body: some View {
    Modal("选择月份") {
      Page {
        HStack {
          RoundButton("chevron.left", "上一年") { year -= 1 }
          Spacer()
          Text(String(year) + "年").numeral(22)
          Spacer()
          RoundButton("chevron.right", "下一年") { year += 1 }
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 15) {
          ForEach(1...12, id: \.self) { m in
            let date = cal.date(from: DateComponents(year: year, month: m))!
            Button {
              selected = date
              close()
            } label: {
              Text("\(m) 月").frame(maxWidth: .infinity, minHeight: 55).foregroundStyle(
                date == selected ? Color.white : .ink
              ).background(
                date == selected ? Color.clay : .white, in: RoundedRectangle(cornerRadius: 16))
            }
          }
        }
        Action("回到本月", "calendar") {
          selected = month(Date())
          close()
        }
      }
    }.onAppear { year = cal.component(.year, from: selected) }.presentationDetents([
      .medium, .large,
    ])
  }
}
struct Budget: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var close
  @State var monthly = ""
  @State var daily = ""
  @State var large = ""
  @State var error = ""
  var body: some View {
    Modal("预算与设置") {
      Page {
        VStack {
          Field("月预算", "留空关闭", $monthly, true)
          Divider()
          Field("日预算", "留空关闭", $daily, true)
          Divider()
          Field("大额支出起点", "500.00", $large, true)
        }.card()
        Text("金额单位为人民币元。预算按自然月、自然日计算，仅包含已入账的支出。").hint()
        if !error.isEmpty { Text(error).foregroundStyle(Color.coral) }
        Action("保存设置") { save() }
        Heading("提醒与数据")
        Action("允许系统通知", "bell", false) { Task { await store.requestNotifications() } }
        Text("超支、定投核对和基金相关公告也会在应用内显示。账本和票据保存在本机。通过首页搜索可筛选并导出 CSV。").hint()
        Text("理账  1.1   ·   人民币").hint()
      }
    }.onAppear {
      let b = store.book
      monthly = b.monthly > 0 ? raw(b.monthly) : ""
      daily = b.daily > 0 ? raw(b.daily) : ""
      large = raw(b.large)
    }
  }
  func save() {
    guard let a = monthly.isEmpty ? 0 : parseMoney(monthly),
      let b = daily.isEmpty ? 0 : parseMoney(daily), let c = parseMoney(large)
    else {
      error = "请输入正数，最多保留两位小数。"
      return
    }
    if store.change({
      $0.monthly = a
      $0.daily = b
      $0.large = c
    }) {
      close()
      let w = store.book.warnings(Date())
      if !w.isEmpty { store.problem = w.joined(separator: "，") }
    }
  }
}
struct TableFile: FileDocument {
  static var readableContentTypes: [UTType] { [.commaSeparatedText] }
  let data: Data
  init(_ items: [Entry]) { data = Data(CSV.export(items).utf8) }
  init(configuration: ReadConfiguration) throws {
    data = configuration.file.regularFileContents ?? Data()
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}
struct FindBills: View {
  @EnvironmentObject var store: Store
  @State var filter = Search()
  @State var low = ""
  @State var high = ""
  @State var editing: Entry?
  @State var export = false
  @State var advanced = false
  @State var start = month(Date())
  @State var end = Date()
  @State var dated = false
  var results: [Entry] {
    var f = filter
    f.min = parseMoney(low)
    f.max = parseMoney(high)
    return store.book.entries.filter {
      f.matches($0) && (!dated || ($0.date >= day(start) && $0.date < shift(day(end), 1)))
    }.sorted { $0.date > $1.date }
  }
  var body: some View {
    let list = results
    return Modal("搜索与导出") {
      Page {
        HStack {
          Image(systemName: "magnifyingglass")
          TextField("搜索商户、备注、标签或金额", text: $filter.text).accessibilityIdentifier("search.query")
          Button {
            advanced.toggle()
          } label: {
            Image(systemName: "line.3.horizontal.decrease.circle").font(.title2).foregroundStyle(
              Color.clay)
          }
        }.card()
        HStack {
          Chip("全部", filter.direction == 0) { filter.direction = 0 }
          Chip("支出", filter.direction == 1) { filter.direction = 1 }
          Chip("收入", filter.direction == 2) { filter.direction = 2 }
          Spacer()
          Button(advanced ? "收起" : "筛选") { advanced.toggle() }.foregroundStyle(Color.clay)
        }
        if advanced {
          VStack(spacing: 12) {
            HStack {
              Picker("分类", selection: $filter.category) {
                Text("全部分类").tag(nil as Category?)
                ForEach(Category.allCases) { c in Text(c.rawValue).tag(Optional(c)) }
              }.labelsHidden()
              Spacer()
              Picker("标签", selection: $filter.tag) {
                Text("全部标签").tag("")
                ForEach(store.book.tags, id: \.self) { t in Text("#" + t).tag(t) }
              }.labelsHidden()
            }
            Divider()
            HStack {
              TextField("最低金额", text: $low).inputMoney()
              Text("至")
              TextField("最高金额", text: $high).inputMoney()
            }
            Toggle("限定日期", isOn: $dated)
            if dated {
              DatePicker("开始", selection: $start, displayedComponents: .date)
              DatePicker("结束", selection: $end, in: start..., displayedComponents: .date)
            }
            Button("清空筛选") {
              filter = Search()
              low = ""
              high = ""
              dated = false
            }.foregroundStyle(Color.clay)
          }.card()
        }
        HStack {
          Text("共 \(list.count) 笔").hint()
          Spacer()
          Button {
            export = true
          } label: {
            Label("导出 CSV", systemImage: "square.and.arrow.up").foregroundStyle(Color.clay)
          }.disabled(list.isEmpty)
        }
        if list.isEmpty { Empty("magnifyingglass", "没有匹配的账单", "只显示已入账记录") }
        Entries(items: list) { editing = $0 }
      }
    }.sheet(item: $editing) { Editor(initial: $0, scanning: false) }
      .fileExporter(
        isPresented: $export, document: TableFile(list), contentType: .commaSeparatedText,
        defaultFilename: "理账-" + fmt(Date())
      ) { result in if case .failure(let err) = result { store.problem = err.localizedDescription }
      }
  }
}
