import Foundation

typealias Cents = Int64
func parseMoney(_ input: String) -> Cents? {
  let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
    .replacingOccurrences(of: "，", with: ",").replacingOccurrences(of: "。", with: ".")
  guard
    s.range(
      of: #"^(?:[0-9]{1,9}|[0-9]{1,3}(?:,[0-9]{3}){1,2})(?:\.[0-9]{0,2})?$"#,
      options: .regularExpression) != nil
  else { return nil }
  let parts = s.replacingOccurrences(of: ",", with: "").components(separatedBy: ".")
  let cents = Int64(parts[0])! * 100 + (parts.count == 2 ? Int64((parts[1] + "00").prefix(2))! : 0)
  return cents > 0 ? cents : nil
}
func raw(_ n: Cents) -> String { "\(n/100)." + String(format: "%02lld", abs(n % 100)) }
func money(_ n: Cents, unit: Bool = true) -> String {
  let digits = String(abs(n) / 100)
  let str = digits.enumerated().map { i, c in
    (i > 0 && (digits.count - i) % 3 == 0 ? "," : "") + String(c)
  }.joined()
  return (n < 0 ? "−" : "") + (unit ? "¥" : "") + str + String(format: ".%02lld", abs(n % 100))
}
func ratio(_ a: Cents, _ b: Cents) -> Double { b > 0 ? Double(a) / Double(b) : 0 }
let cal: Calendar = {
  var c = Calendar(identifier: .gregorian)
  c.timeZone = TimeZone(identifier: "Asia/Shanghai")!
  return c
}()
func day(_ d: Date) -> Date { cal.startOfDay(for: d) }
func month(_ d: Date) -> Date { cal.dateInterval(of: .month, for: d)!.start }
func shift(_ date: Date, _ n: Int, _ component: Calendar.Component = .day) -> Date {
  cal.date(byAdding: component, value: n, to: date)!
}
func fmt(_ d: Date, _ format: String = "yyyy-MM-dd") -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "zh_CN")
  f.calendar = cal
  f.timeZone = cal.timeZone
  f.dateFormat = format
  return f.string(from: d)
}
func dateLabel(_ d: Date) -> String {
  cal.isDateInToday(d) ? "今天" : cal.isDateInYesterday(d) ? "昨天" : fmt(d, "M月d日")
}
func cleanTags(_ text: String) -> [String] {
  var used = Set<String>()
  return text.components(
    separatedBy: CharacterSet(charactersIn: ",，#、").union(.whitespacesAndNewlines)
  )
  .filter { !$0.isEmpty && used.insert($0).inserted }
}
enum Category: String, CaseIterable, Codable, Identifiable {
  case food = "餐饮"
  case travel = "交通"
  case shopping = "购物"
  case home = "居家"
  case fun = "娱乐"
  case health = "医疗"
  case study = "学习"
  case sport = "运动"
  case trip = "旅行"
  case gift = "人情"
  case invest = "投资"
  case other = "其他"
  case salary = "工资"
  case bonus = "奖金"
  case side = "兼职"
  case returns = "理财收益"
  case refund = "退款"
  case extra = "其他收入"
  var id: String { rawValue }
  var income: Bool { [Self.salary, .bonus, .side, .returns, .refund, .extra].contains(self) }
  var symbol: String {
    switch self {
    case .food: return "fork.knife"
    case .travel: return "tram.fill"
    case .shopping: return "bag.fill"
    case .home: return "house.fill"
    case .fun: return "gamecontroller.fill"
    case .health: return "cross.case.fill"
    case .study: return "book.fill"
    case .sport: return "figure.run"
    case .trip: return "airplane"
    case .gift: return "gift.fill"
    case .invest: return "chart.line.uptrend.xyaxis"
    case .other: return "square.grid.2x2.fill"
    case .salary: return "briefcase.fill"
    case .bonus: return "medal.fill"
    case .side: return "laptopcomputer"
    case .returns: return "chart.pie.fill"
    case .refund: return "arrow.uturn.left"
    case .extra: return "plus.circle.fill"
    }
  }
  static func infer(_ s: String) -> Self {
    let rules: [(Self, String)] = [
      (.refund, "退款成功|退款到账"), (.invest, "基金定投|基金申购|蚂蚁财富|买入基金"), (.salary, "工资收入|工资入账"),
      (.travel, "地铁|公交|打车|出行|停车|铁路|滴滴|加油"),
      (.food, "餐|茶|咖啡|外卖|麦当劳|肯德基|饭|面馆|火锅|小吃|瑞幸|星巴克|美团|便利店|蛋糕|饿了么"),
      (.shopping, "淘宝|京东|天猫|超市|拼多多|商城"), (.health, "医院|药房|门诊"), (.home, "房租|物业|水费|电费"),
      (.fun, "电影|游戏"), (.sport, "健身|球馆"), (.trip, "酒店|机票"), (.study, "图书|课程|书店"),
      (.extra, "收款成功|已收款|转账收入|收入金额"),
    ]
    return rules.first { s.range(of: $0.1, options: .regularExpression) != nil }?.0 ?? .other
  }
}
struct Receipt: Codable, Identifiable, Equatable {
  var id = UUID()
  var digest: String
  var order: String?
}
struct Entry: Codable, Identifiable, Equatable {
  var id = UUID()
  var date = Date()
  var amount: Cents = 0
  var category: Category = .food
  var merchant = ""
  var tags = [String]()
  var note = ""
  var pictures = [Receipt]()
  var pending = false
  var planID: UUID?
  var title: String { merchant.isEmpty ? category.rawValue : merchant }
  var income: Bool { category.income }
}
extension Array where Element == Entry {
  var expenses: Cents { reduce(0) { $0 + ($1.income || $1.pending ? 0 : $1.amount) } }
  var income: Cents { reduce(0) { $0 + ($1.income && !$1.pending ? $1.amount : 0) } }
  func within(_ start: Date, _ end: Date) -> [Entry] {
    filter { !$0.pending && $0.date >= start && $0.date < end }
  }
}
struct Search {
  var text = "", tag = ""
  var category: Category?
  var direction = 0
  var min: Cents?, max: Cents?
  func matches(_ e: Entry) -> Bool {
    let words = ([e.merchant, e.note, e.category.rawValue, raw(e.amount)] + e.tags).joined(
      separator: " ")
    return !e.pending && (direction == 0 || e.income == (direction == 2))
      && (category == nil || category == e.category)
      && (tag.isEmpty || e.tags.contains(tag))
      && (text.isEmpty || words.localizedCaseInsensitiveContains(text))
      && e.amount >= (min ?? 0) && e.amount <= (max ?? .max)
  }
}
enum Frequency: String, Codable, CaseIterable {
  case trading = "交易日"
  case daily = "每天"
  case workday = "周一至周五"
  case weekly = "每周"
  case monthly = "每月"
}
struct Plan: Codable, Identifiable, Equatable {
  var id = UUID()
  var code = "", name = ""
  var amount: Cents = 0
  var start = day(Date())
  var frequency: Frequency = .monthly
  var skipUS = false
  var excluded = Set<Int>()
  var lastRun: Date?
  var active = true
  var watch = true
  func due(_ d: Date) -> Bool {
    guard active, day(d) >= day(start) else { return false }
    switch frequency {
    case .trading: return Market.reason(d, plan: self) == nil
    case .daily: return true
    case .workday: return (2...6).contains(cal.component(.weekday, from: d))
    case .weekly: return cal.component(.weekday, from: start) == cal.component(.weekday, from: d)
    case .monthly:
      return cal.component(.day, from: d)
        == min(cal.component(.day, from: start), cal.range(of: .day, in: .month, for: d)!.count)
    }
  }
  func next(_ date: Date) -> Date? {
    guard active else { return nil }
    let base = max(day(start), day(date))
    return (0...31).lazy.map { shift(base, $0) }.first(where: due)
  }
}
struct Deposit: Codable, Identifiable, Equatable {
  var id = UUID()
  var date = Date()
  var amount: Cents
}
struct Goal: Codable, Identifiable, Equatable {
  var id = UUID()
  var name = ""
  var target: Cents = 0
  var symbol = "airplane"
  var deposits = [Deposit]()
  var saved: Cents { deposits.reduce(0) { $0 + $1.amount } }
}
struct Notice: Codable, Identifiable, Equatable {
  var code: String, article: String, title: String, date: String
  var read = false
  var id: String { code + "-" + article }
  var url: URL? {
    if article.hasPrefix("trade-") {
      return URL(string: "https://fundf10.eastmoney.com/jjfl_\(code).html")
    }
    return URL(string: "https://fund.eastmoney.com/gonggao/\(code),\(article).html")
  }
}
struct Book: Codable, Equatable {
  var entries = [Entry]()
  var goals = [Goal]()
  var plans = [Plan]()
  var monthly: Cents = 0, daily: Cents = 0, large: Cents = 50000
  var notices = [Notice]()
  var quotes = [String: Quote]()
  var refreshed = [String: Date]()
  var tags: [String] { Array(Set(entries.flatMap(\.tags))).sorted() }
  var pending: [Entry] { entries.filter(\.pending).sorted { $0.date > $1.date } }
  var codes: [String] { Array(Set(plans.filter { $0.watch }.map(\.code))).sorted() }
  @discardableResult mutating func generate(_ now: Date) -> Int {
    let startCount = entries.count
    for i in plans.indices where plans[i].active {
      let p = plans[i]
      var d = max(day(p.start), p.lastRun.map { shift(day($0), 1) } ?? day(p.start))
      guard d <= day(now) else { continue }
      while d <= day(now) {
        if p.due(d) {
          entries.append(
            Entry(
              date: d, amount: p.amount, category: .invest, merchant: p.name, tags: ["定投", p.code],
              note: "支付宝 · 蚂蚁财富", pending: true, planID: p.id))
        }
        d = shift(d, 1)
      }
      plans[i].lastRun = day(now)
    }
    return entries.count - startCount
  }
  func duplicate(_ entry: Entry) -> (Entry, String)? {
    let others = entries.filter { $0.id != entry.id }
    for pic in entry.pictures {
      if let e = others.first(where: { $0.pictures.contains { p in p.digest == pic.digest } }) {
        return (e, "这张图片已关联其他账单")
      }
      if let order = pic.order,
        let e = others.first(where: { $0.pictures.contains { $0.order == order } })
      {
        return (e, "识别到相同的交易单号")
      }
    }
    if let e = others.first(where: {
      ($0.planID == nil || entry.planID == nil || $0.planID == entry.planID)
        && cal.isDate($0.date, inSameDayAs: entry.date) && $0.amount == entry.amount
        && $0.income == entry.income
        && (!$0.pictures.isEmpty || !entry.pictures.isEmpty
          || ($0.category == .invest && entry.category == .invest))
    }) {
      return (e, "同一天有相同金额的记录")
    }
    return nil
  }
  func warnings(_ d: Date) -> [String] {
    let a = entries.within(month(d), shift(month(d), 1, .month)).expenses
    let b = entries.within(day(d), shift(day(d), 1)).expenses
    var messages = [String]()
    if monthly > 0 && a > monthly { messages.append("月预算已超出 " + money(a - monthly)) }
    if daily > 0 && b > daily { messages.append("日预算已超出 " + money(b - daily)) }
    return messages
  }
  mutating func merge(_ items: [Notice], code: String, now: Date) -> [Notice] {
    let existing = Set(notices.map(\.id))
    let fresh = items.filter { !existing.contains($0.id) }
    let new = fresh.filter { refreshed[code] != nil || $0.date >= fmt(day(now)) }
    notices += fresh.map {
      var n = $0
      n.read = !new.contains(n)
      return n
    }
    notices.sort { $0.date > $1.date }
    refreshed[code] = now
    return new
  }
}
enum CSV {
  static func export(_ entries: [Entry]) -> String {
    func quote(_ input: String) -> String {
      var s = input
      if let c = s.trimmingCharacters(in: .whitespacesAndNewlines).first, "=+-@＝＋－＠".contains(c) {
        s = "'" + s
      }
      return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    let lines = entries.filter { !$0.pending }.map { e in
      [
        fmt(e.date, "yyyy-MM-dd HH:mm:ss"), e.income ? "收入" : "支出", e.category.rawValue,
        raw(e.amount), e.merchant, e.tags.joined(separator: "、"), e.note, String(e.pictures.count),
      ].map(quote).joined(separator: ",")
    }
    return "\u{FEFF}时间,收支,分类,金额（元）,商户或项目,标签,备注,附件数\r\n" + lines.joined(separator: "\r\n") + "\r\n"
  }
}

extension Book {
  mutating func confirm(_ ids: Set<UUID>, date: Date) {
    for i in entries.indices
    where entries[i].pending && ids.contains(entries[i].id) && day(entries[i].date) == day(date) {
      entries[i].pending = false
    }
  }
}
