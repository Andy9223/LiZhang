import Charts
import SwiftUI

struct Bucket: Identifiable {
  let id: Int
  let label: String
  let value: Cents
}
struct Report {
  let series: [Bucket], entries: [Entry], previous: Cents
  let mix: [(Category, Cents)]
  init(book: Book, selected: Date, year: Bool) {
    let start = year ? cal.dateInterval(of: .year, for: selected)!.start : month(selected)
    let interval: Calendar.Component = year ? .year : .month
    let unit: Calendar.Component = year ? .month : .day
    let end = shift(start, 1, interval)
    let items = book.entries.within(start, end).filter { !$0.income }
    entries = items
    previous = book.entries.within(shift(start, -1, interval), start).expenses
    let count = year ? 12 : cal.range(of: .day, in: .month, for: start)!.count
    let grouped = Dictionary(grouping: items) { cal.component(unit, from: $0.date) }
    series = (1...count).map { i in
      Bucket(id: i, label: String(i) + (year ? "月" : "日"), value: grouped[i]?.expenses ?? 0)
    }
    mix = Dictionary(grouping: items, by: \.category).map { ($0.key, $0.value.expenses) }.sorted {
      $0.1 > $1.1
    }
  }
}
struct Analytics: View {
  @EnvironmentObject var store: Store
  let selected: Date
  let open: (Entry) -> Void
  @State var year = false
  @State var point: Int?
  var body: some View {
    let b = store.book
    let report = Report(book: b, selected: selected, year: year)
    let total = report.entries.expenses
    let top = report.entries.filter { $0.amount >= b.large }.sorted { $0.amount > $1.amount }
    return Page {
      HStack {
        Heading("支出趋势")
        Spacer()
        Chip("按日", !year) {
          year = false
          point = nil
        }
        Chip("全年", year) {
          year = true
          point = nil
        }
      }
      VStack(alignment: .leading, spacing: 10) {
        Text(year ? fmt(selected, "yyyy年支出") : fmt(selected, "M月支出")).hint()
        Text(money(total)).numeral(29, .bold)
        if let point, let bar = report.series.first(where: { $0.id == point }) {
          Text(bar.label + "  ·  " + money(bar.value)).font(.callout).foregroundStyle(Color.clay)
        } else if report.previous > 0 {
          Text(
            (year ? "较上年" : "较上月") + (total >= report.previous ? "多 " : "少 ")
              + money(abs(total - report.previous))
          ).hint()
        } else {
          Text("轻点柱形图查看金额").hint()
        }
        Chart(report.series) { bar in
          BarMark(
            x: .value("时间", bar.id), y: .value("支出", Double(bar.value) / 100),
            width: .fixed(year ? 14 : 5)
          )
          .cornerRadius(4).foregroundStyle(
            point == nil || point == bar.id ? Color.amberClay : Color.amberClay.opacity(0.24))
        }.chartXScale(domain: 0...(report.series.count + 1)).chartXAxis {
          AxisMarks(
            values: year ? [1, 3, 5, 7, 9, 11, 12] : [1, 5, 10, 15, 20, 25, report.series.count]
          ) { v in
            AxisValueLabel(anchor: .top) { if let n = v.as(Int.self) { Text(String(n)) } }
          }
        }.chartXSelection(value: $point).frame(height: 158)
      }.card()
      Heading("消费偏好")
      if total == 0 {
        Empty("chart.pie", "暂无支出数据", "记下支出后，这里会显示分类占比。")
      } else {
        VStack(spacing: 14) {
          HStack(spacing: 20) {
            Chart(report.mix, id: \.0) { pair in
              SectorMark(
                angle: .value("金额", Double(pair.1)), innerRadius: .ratio(0.7), angularInset: 1.5
              ).cornerRadius(4).foregroundStyle(pair.0.tint)
            }.frame(width: 118, height: 118)
            if let largest = report.mix.first {
              VStack(alignment: .leading, spacing: 7) {
                Text("支出最多").hint()
                Text(largest.0.rawValue).font(.title3.bold())
                Text(money(largest.1)).numeral(18)
              }
            }
            Spacer()
          }
          Divider()
          ForEach(report.mix, id: \.0) { pair in
            HStack {
              Circle().fill(pair.0.tint).frame(width: 10, height: 10)
              Text(pair.0.rawValue)
              Spacer()
              Text(money(pair.1)).numeral(15)
              Text(String(format: "%.1f%%", ratio(pair.1, total) * 100)).numeral(13, .medium)
                .foregroundStyle(Color.dim).frame(width: 62, alignment: .trailing)
            }
          }
        }.card()
      }
      HStack {
        Heading("大额开销")
        Spacer()
        Text("单笔 ≥ " + money(b.large)).hint()
      }
      if top.isEmpty { Text("暂无达到此金额的支出").hint().card() }
      ForEach(top) { e in
        Button {
          open(e)
        } label: {
          VStack(alignment: .leading, spacing: 5) {
            Text(fmt(e.date)).hint()
            ItemRow(e: e)
          }.card()
        }
      }
    }
  }
}
