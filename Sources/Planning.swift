import SwiftUI

struct Funds: View {
  @EnvironmentObject var store: Store
  @Binding var route: Route?
  @State var showAll = false
  @State var segment = 0
  @State var review = false
  var body: some View {
    let b = store.book
    return Page {
      DailySummary()
      HStack {
        Chip("待核对", segment == 0) { segment = 0 }
        Chip("全部计划", segment == 1) { segment = 1 }
        Chip("公告", segment == 2) { segment = 2 }
      }
      if segment == 0 {
        if b.pending.contains(where: { day($0.date) == day(Date()) }) {
          Action("逐笔勾选今日扣款", "checklist", false) { review = true }
        }
        if b.pending.isEmpty { Empty("checkmark.circle", "暂无待确认投资", "到期的计划会在这里显示。") }

        if !b.pending.isEmpty {
          Heading("待确认 · \(b.pending.count) 笔")
          ForEach(b.pending) { e in
            Button {
              route = .edit(e, false)
            } label: {
              HStack {
                Glyph("clock", .clay, 36)
                VStack(alignment: .leading, spacing: 5) {
                  Text(e.title).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                    .multilineTextAlignment(.leading)
                  Text(dateLabel(e.date) + "  ·  " + money(e.amount)).numeral(14).foregroundStyle(
                    Color.ink)
                  if let p = b.plans.first(where: { $0.id == e.planID }), p.watch {
                    MarketLabel(plan: p, compact: true)
                  }
                }
                Spacer()
                Text("核对").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.clay)
                  .fixedSize()
                Image(systemName: "chevron.right").hint()
              }.card()
            }
          }
        }
      }
      if segment == 1 || b.plans.isEmpty {
        Action("添加定投计划", "plus") { route = .plan(Plan(frequency: .trading)) }
        if b.plans.isEmpty {
          Empty("chart.line.uptrend.xyaxis", "添加你的第一只基金", "按支付宝定投计划生成记录，逐笔确认后入账。")
        }
        ForEach(b.plans) { p in
          Button {
            route = .plan(p)
          } label: {
            VStack(alignment: .leading, spacing: 10) {
              HStack {
                Text(p.name).font(.headline)
                Spacer()
                Text(p.amount == 0 ? "仅关注" : money(p.amount)).numeral(17).layoutPriority(1)
              }
              HStack {
                Text(p.code + " · " + p.frequency.rawValue)
                Spacer()
                Text(p.next(shift(day(Date()), 1)).map { "下次 " + fmt($0, "M月d日") } ?? "已暂停")
              }.hint()
              if p.watch {
                MarketLabel(plan: p, compact: false)
                Divider()
                if store.failures.contains(p.code) {
                  Text("行情或公告未能更新，请手动核实").font(.footnote).foregroundStyle(Color.coral)
                } else {
                  Text(b.refreshed[p.code].map { "公告检查于 " + fmt($0, "M月d日 HH:mm") } ?? "等待首次检查公告")
                    .hint()
                }
              }
            }.card()
          }
        }
      }
      if segment == 2 {
        HStack {
          Heading("申购与限额公告")
          Spacer()
          if store.checking { ProgressView().controlSize(.small) }
          if b.notices.contains(where: { !$0.read }) {
            Button("全部已读") {
              store.change { book in for i in book.notices.indices { book.notices[i].read = true } }
            }.foregroundStyle(Color.clay)
          }
        }
        Text("按基金代码查询天天基金公开公告，标题命中申购、定投或限额等词时提示。支付宝渠道限制请在蚂蚁财富核实。系统决定后台刷新时间。").hint()
        if b.notices.isEmpty { Text("暂无匹配的公告").hint().card() }
        ForEach(Array(b.notices.prefix(showAll ? b.notices.count : 5))) { n in NoticeView(notice: n)
        }
        if b.notices.count > 5 {
          Button(showAll ? "收起" : "查看全部公告") { showAll.toggle() }.foregroundStyle(Color.clay)
        }
      }
      Action("开启系统通知", "bell", false) { Task { await store.requestNotifications() } }
    }.sheet(isPresented: $review) { ReviewDay() }
  }
}
struct NoticeView: View {
  @EnvironmentObject var store: Store
  @Environment(\.openURL) var open
  let notice: Notice
  var body: some View {
    Button {
      if let url = notice.url { open(url) }
      store.change { b in
        if let i = b.notices.firstIndex(where: { $0.id == notice.id }) { b.notices[i].read = true }
      }
    } label: {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          if !notice.read { Circle().fill(Color.coral).frame(width: 8, height: 8) }
          Text(notice.code + " · " + notice.date).hint()
          Spacer()
          Image(systemName: "arrow.up.right").hint()
        }
        Text(notice.title).font(.callout).multilineTextAlignment(.leading)
      }.card()
    }
  }
}
struct PlanEditor: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var close
  @State var p: Plan
  @State var amount: String
  @State var exception = Date()
  @State var deleting = false
  @State var error = ""
  init(initial: Plan) {
    _p = State(initialValue: initial)
    _amount = State(initialValue: initial.amount > 0 ? raw(initial.amount) : "")
  }
  var exists: Bool { store.book.plans.contains { $0.id == p.id } }
  var body: some View {
    Modal(exists ? "编辑定投" : "添加定投") {
      Page {
        VStack(spacing: 10) {
          Field("基金名称", "如 纳斯达克100", $p.name)
          Divider()
          Field("基金代码", "六位数字", $p.code).disabled(exists)
          Divider()
          Field("每次扣款", "¥ 0.00", $amount, true)
        }.card()
        VStack(spacing: 12) {
          Picker("定投频率", selection: $p.frequency) {
            ForEach(Frequency.allCases, id: \.self) { Text($0.rawValue).tag($0) }
          }
          DatePicker(
            "起始日期", selection: $p.start, in: shift(day(Date()), -10, .year)...,
            displayedComponents: .date)
          Toggle("启用计划", isOn: $p.active)
          Divider()
          Toggle("关注公开公告", isOn: $p.watch)
        }.card()
        if p.frequency == .trading {
          VStack(alignment: .leading, spacing: 12) {
            Toggle("跳过美股全日休市", isOn: $p.skipUS)
            Text("周六日及境内节假日跳过。已内置 2026、2027 年日历，境外休市仅作预估。").hint()
            HStack {
              DatePicker("另行停投", selection: $exception, displayedComponents: .date)
              Button("添加") { p.excluded.insert(Market.key(exception)) }.foregroundStyle(Color.clay)
            }
            ForEach(p.excluded.sorted(), id: \.self) { n in
              HStack {
                Text(String(n))
                Spacer()
                Button("移除") { p.excluded.remove(n) }.foregroundStyle(Color.coral)
              }
            }
          }.card()
        }
        Text("按北京时间计算。新增计划会补齐起始日至今的待确认记录，修改仅影响后续日期。关闭计划仍可关注恢复公告。").hint()
        Text("本应用只记账。请在支付宝设置实际扣款。开启公告检查后，仅向天天基金提交基金代码查询，不传金额、图片或账本。").hint()
        if !error.isEmpty { Text(error).foregroundStyle(Color.coral) }
        Action("保存定投计划") { save() }
        if exists {
          Button("删除计划", role: .destructive) { deleting = true }.foregroundStyle(Color.coral)
        }
      }
    }.alert("删除计划？已有记录将保留。", isPresented: $deleting) {
      Button("删除", role: .destructive) {
        if store.change({ $0.plans.removeAll { $0.id == p.id } }) { close() }
      }
      Button("取消", role: .cancel) {}
    }
  }
  func save() {
    p.name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !p.name.isEmpty, p.code.range(of: #"^[0-9]{6}$"#, options: .regularExpression) != nil,
      let n = (!p.active && amount.isEmpty) ? 0 : parseMoney(amount)
    else {
      error = "请检查名称、六位基金代码和金额。"
      return
    }
    p.amount = n
    p.start = day(p.start)
    if let old = store.book.plans.first(where: { $0.id == p.id }), !old.active && p.active {
      p.lastRun = max(old.lastRun ?? .distantPast, shift(day(Date()), -1))
    }
    if store.change({ b in
      b.plans.removeAll { $0.id == p.id }
      b.plans.append(p)
      b.generate(Date())
    }) {
      close()
      Task { await store.refresh(force: true) }
    }
  }
}
struct Goals: View {
  @EnvironmentObject var store: Store
  @Binding var route: Route?
  var body: some View {
    let goals = store.book.goals
    let total = goals.reduce(Cents(0)) { $0 + $1.saved }
    return Page {
      HStack {
        VStack(alignment: .leading, spacing: 9) {
          Text("累计存入").font(.callout)
          AmountTitle(value: total, size: 34)
          Text("已达成 \(goals.filter{$0.saved >= $0.target}.count) / \(goals.count) 个目标")
            .font(.callout).foregroundStyle(Color.apricot)
        }.layoutPriority(1)
        Spacer()
        BeadMark().frame(maxWidth: 83, maxHeight: 68)
      }.padding(21).foregroundStyle(.white).background(LedgerSurface())
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
      Action("新建目标", "plus") { route = .goal(Goal()) }
      if goals.isEmpty { Empty("flag.fill", "为下一件想做的事存钱", "设定一个金额，每次存入后都能看到进度。") }
      ForEach(goals) { g in
        Button {
          route = .goal(g)
        } label: {
          VStack(spacing: 14) {
            HStack {
              Glyph(g.symbol)
              Text(g.name).font(.headline)
              Spacer()
              Text(g.saved >= g.target ? "已达成" : "\(Int(100*ratio(g.saved,g.target)))%").numeral(18)
                .foregroundStyle(Color.clay)
            }
            Track(value: ratio(g.saved, g.target))
            HStack {
              Text(money(g.saved)).numeral(17)
              Spacer()
              Text("目标 " + money(g.target)).hint()
            }
          }.card()
        }
      }
      Text("目标单独记录储蓄进度，不重复计入日常收支。").hint()
    }
  }
}
struct GoalEditor: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var close
  @State var g: Goal
  @State var target: String
  @State var add = ""
  @State var error = ""
  @State var deleting = false
  @State var withdraw = false
  init(initial: Goal) {
    _g = State(initialValue: initial)
    _target = State(initialValue: initial.target > 0 ? raw(initial.target) : "")
  }
  var exists: Bool { store.book.goals.contains { $0.id == g.id } }
  var body: some View {
    Modal(exists ? "目标详情" : "新建目标") {
      Page {
        HStack {
          ForEach(
            [
              "airplane", "house.fill", "camera.fill", "car.fill", "heart.fill",
              "graduationcap.fill",
            ], id: \.self
          ) { s in
            Button {
              g.symbol = s
            } label: {
              Glyph(s, g.symbol == s ? .clay : .dim, 38).overlay {
                Circle().stroke(g.symbol == s ? Color.clay : .clear, lineWidth: 2)
              }
            }.frame(maxWidth: .infinity)
          }
        }.card(10)
        VStack {
          Field("目标名称", "如 旅行基金", $g.name)
          Divider()
          Field("目标金额", "¥ 0.00", $target, true)
        }.card()
        VStack(alignment: .leading, spacing: 12) {
          Text("已存 " + money(g.saved)).numeral(20)
          Track(value: ratio(g.saved, parseMoney(target) ?? 0))
          if exists {
            Picker("操作", selection: $withdraw) {
              Text("存入").tag(false)
              Text("取出").tag(true)
            }.pickerStyle(.segmented)
          }
          Field(exists ? "本次金额" : "初始存款", "选填", $add, true)
        }.card()
        if !error.isEmpty { Text(error).foregroundStyle(Color.coral) }
        Action("保存目标") { save() }
        if !g.deposits.isEmpty {
          Heading("存取记录")
          ForEach(g.deposits.reversed()) { d in
            HStack {
              Text(fmt(d.date, "yyyy-MM-dd HH:mm")).hint()
              Spacer()
              Text((d.amount > 0 ? "+" : "") + money(d.amount)).numeral()
            }.card()
          }
        }
        if exists {
          Button("删除目标", role: .destructive) { deleting = true }.foregroundStyle(Color.coral)
        }
      }
    }.alert("删除目标和存取记录？", isPresented: $deleting) {
      Button("删除", role: .destructive) {
        if store.change({ $0.goals.removeAll { $0.id == g.id } }) { close() }
      }
      Button("取消", role: .cancel) {}
    }
  }
  func save() {
    g.name = g.name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !g.name.isEmpty, let t = parseMoney(target), let n = add.isEmpty ? 0 : parseMoney(add),
      !withdraw || n <= g.saved
    else {
      error = "请检查名称和金额，取出金额不能超过已存金额。"
      return
    }
    var copy = g
    copy.target = t
    if n > 0 { copy.deposits.append(Deposit(amount: withdraw ? -n : n)) }
    if store.change({
      $0.goals.removeAll { $0.id == copy.id }
      $0.goals.insert(copy, at: 0)
    }) {
      close()
    }
  }
}
