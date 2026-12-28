import SwiftUI

struct DailySummary: View {
  @EnvironmentObject var store: Store
  var body: some View {
    let b = store.book
    let active = b.plans.filter(\.active)
    let due = active.filter { $0.due(Date()) }
    let amount = due.reduce(Cents(0)) { $0 + $1.amount }
    let unseen = b.notices.filter { !$0.read }.count
    let pending = b.pending.filter { day($0.date) == day(Date()) }
    return VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("今日计划 · \(due.count) 笔").font(.headline)
        Spacer()
        if store.checking { ProgressView().controlSize(.small) }
        Text("关注 \(b.codes.count) 只").font(.subheadline)
      }
      AmountTitle(value: amount, size: 34)
      HStack {
        Text("今日待确认 \(pending.count) 笔")
        Spacer()
        Text("新公告 \(unseen) 条")
      }.font(.system(size: 14)).foregroundStyle(Color.apricot)
      if due.isEmpty, let p = active.first, let reason = Market.reason(Date(), plan: p) {
        Text(reason + " · 今日暂无计划").font(.footnote)
      }
      if cal.component(.year, from: Date()) > 2027 {
        Text("请更新节假日数据，当前仅排除周末和自定休市日。").font(.footnote)
      }
      Divider().overlay(.white.opacity(0.3))
      Text("公开数据来自天天基金，实际扣款请核对支付宝。").font(.system(size: 12)).foregroundStyle(
        .white.opacity(0.87))
    }.padding(18).foregroundStyle(.white).background(LedgerSurface())
      .clipShape(RoundedRectangle(cornerRadius: 22))
  }
}
struct MarketLabel: View {
  @EnvironmentObject var store: Store
  let plan: Plan, compact: Bool
  var body: some View {
    let q = store.book.quotes[plan.code]
    let missing =
      store.failures.contains(plan.code) || q == nil
      || q.map { day($0.checked) != day(Date()) } == true
    let problem = missing ? "待核实" : q?.concern(plan)
    let summary = problem ?? "公开状态未见异常"
    let label = compact ? plan.code + " · " + summary : "天天基金 · " + (q?.summary ?? "暂无数据")
    VStack(alignment: .leading, spacing: 4) {
      Text(label).font(.system(size: 12)).foregroundStyle(problem == nil ? Color.dim : Color.clay)
      if !compact, let q {
        Text("更新 " + fmt(q.checked, "MM-dd HH:mm") + " · " + summary).hint()
      }
      if !compact && plan.active && plan.frequency == .trading,
        let reason = Market.reason(Date(), plan: plan)
      {
        Text("今天跳过 · " + reason).hint()
      }
    }
  }
}

struct ReviewDay: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var close
  @State var selected = Set<UUID>()
  @State var confirming = false
  var body: some View {
    let pending = store.book.pending.filter { day($0.date) == day(Date()) }
    let chosen = pending.filter { selected.contains($0.id) }
    let amount = chosen.reduce(Cents(0)) { $0 + $1.amount }
    return Modal("核对今日扣款") {
      Page {
        Text("对照支付宝逐笔勾选已扣款的项目。未选项继续待确认。实际金额不同或需要附图时，请返回单笔核对。").hint()
        ForEach(pending) { e in
          Button {
            if selected.contains(e.id) { selected.remove(e.id) } else { selected.insert(e.id) }
          } label: {
            HStack {
              Image(systemName: selected.contains(e.id) ? "checkmark.circle.fill" : "circle").font(
                .title2
              ).foregroundStyle(Color.clay)
              VStack(alignment: .leading, spacing: 5) {
                Text(e.title).font(.system(size: 15, weight: .medium)).lineLimit(2)
                if let plan = store.book.plans.first(where: { $0.id == e.planID }) {
                  MarketLabel(plan: plan, compact: true)
                }
              }
              Spacer()
              Text(money(e.amount)).numeral().layoutPriority(1)
            }.card(12)
          }
        }
      }
      Action("确认 \(chosen.count) 笔 · " + money(amount), "checkmark") { confirming = true }
        .disabled(chosen.isEmpty).opacity(chosen.isEmpty ? 0.4 : 1).padding(16)
    }.alert("已在支付宝核实所选扣款？", isPresented: $confirming) {
      Button("返回检查", role: .cancel) {}
      Button("已核实，入账") {
        if store.change({ b in b.confirm(selected, date: Date()) }) {
          close()
          let warnings = store.book.warnings(Date())
          if !warnings.isEmpty { store.problem = warnings.joined(separator: "，") }
        }
      }
    } message: {
      Text("将记录 \(chosen.count) 笔投资，共 " + money(amount) + "。不会发起实际扣款。")
    }
  }
}
