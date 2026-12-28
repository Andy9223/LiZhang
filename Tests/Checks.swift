import Foundation

@main struct Checks {
  @MainActor static func main() async throws {
    var count = 0
    func check(_ ok: Bool, _ message: String) {
      precondition(ok, "失败：" + message)
      count += 1
      print("✓", message)
    }
    func d(_ y: Int, _ m: Int, _ day: Int) -> Date {
      cal.date(from: DateComponents(year: y, month: m, day: day))!
    }
    check(
      parseMoney("3.5") == 350 && parseMoney("1,205.09") == 120509 && parseMoney("0.01") == 1,
      "金额精度")
    check(
      ["0", "-1", "1.233", "1e5", "1,2", "abc", "9999999999"].allSatisfy { parseMoney($0) == nil },
      "拒绝无效金额")
    check(money(-109901) == "−¥1,099.01", "货币显示")
    check(cleanTags("#午饭, 工作  工作、外卖") == ["午饭", "工作", "外卖"], "自定义标签去重")
    let p = Plan(code: "900001", name: "示例", amount: 10000, start: d(2024, 1, 31))
    var b = Book()
    b.plans = [p]
    check(
      b.generate(d(2024, 3, 31)) == 3 && b.pending.contains(where: { $0.date == d(2024, 2, 29) }),
      "月末及闰年补记")
    check(b.generate(d(2024, 3, 31)) == 0 && b.entries.expenses == 0, "重复刷新及待确认排除")
    b.plans[0].amount = 8800
    check(
      b.generate(d(2024, 4, 30)) == 1 && b.pending.first?.amount == 8800
        && b.entries.first?.amount == 10000, "调整不追溯")
    b.plans[0].active = false
    check(b.generate(d(2024, 5, 31)) == 0, "暂停计划")
    var work = p
    work.frequency = .workday
    check(!work.due(d(2024, 2, 3)) && work.due(d(2024, 2, 2)), "周一至周五")
    work.frequency = .weekly
    check(work.due(d(2024, 2, 7)) && !work.due(d(2024, 2, 8)), "每周")
    b.entries[0].pending = false
    b.daily = 9900
    b.monthly = 9999
    check(b.warnings(d(2024, 1, 31)).count == 2 && b.warnings(d(2024, 2, 1)).isEmpty, "月日预算独立超支与重置")
    let pic = Receipt(digest: "x", order: "2026122001234567")
    let e = Entry(
      date: d(2024, 1, 4), amount: 2880, category: .food, merchant: "测试,咖啡", tags: ["加班", "夜宵"],
      note: "=1+2\n\"备注\"", pictures: [pic])
    b.entries.append(e)
    b.entries.append(Entry(date: e.date, amount: 30000, category: .salary))
    check(b.entries.income == 30000 && b.entries.expenses == 12880, "收支统计")
    var copy = e
    copy.id = UUID()
    check(b.duplicate(copy)?.1.contains("图片") == true, "重复图片")
    copy.pictures[0].digest = "new"
    check(b.duplicate(copy)?.1.contains("单号") == true, "同单号不同图片")
    copy.pictures[0].order = nil
    check(b.duplicate(copy)?.1.contains("金额") == true && b.duplicate(e) == nil, "日期金额提醒和编辑去重")
    let s = Search(text: "备注", tag: "夜宵", category: .food, direction: 1, min: 2000, max: 3000)
    check(b.entries.filter(s.matches) == [e], "多条件账单搜索")
    let csv = CSV.export(b.entries)
    check(
      csv.hasPrefix("\u{FEFF}") && csv.contains("\"测试,咖啡\"") && csv.contains("'=1+2\n\"\"备注\"\"")
        && !csv.contains("88.00"), "CSV 特殊字符、公式保护及排除待确认")
    let report = Report(book: b, selected: e.date, year: false)
    check(
      report.series.count == 31 && report.series[3].value == 2880 && report.mix.first?.0 == .invest,
      "按日趋势和消费偏好")
    check(Report(book: b, selected: e.date, year: true).series[0].value == 12880, "年度趋势")
    let g = Goal(
      name: "测试", target: 20000, deposits: [Deposit(amount: 12000), Deposit(amount: -2000)])
    check(g.saved == 10000 && ratio(g.saved, g.target) == 0.5, "储蓄存取与进度")
    b.goals = [g]
    let scan = Scan("星海咖啡\n支付成功\n-36.80\n交易时间  2026-12-20 12:38:20\n交易单号  202612201212345678")
    check(
      scan.amount == 3680 && scan.merchant == "星海咖啡" && scan.category == .food
        && scan.order == "202612201212345678" && scan.date.map { fmt($0) } == "2026-12-20", "截图字段提取"
    )
    let second = Scan("原价￥35.00\n实付金额：￥28.99\n2025年2月3日\n商品说明：地铁票")
    check(
      second.amount == 2899 && second.category == .travel
        && second.date.map { fmt($0) } == "2025-02-03", "优先实付金额")
    let payload = Data(
      #"{"Data":[{"FUNDCODE":"900001","TITLE":"关于恢复定期定额申购的公告","ID":"AN111","PUBLISHDATE":"2026-12-20T00:00:00"},{"FUNDCODE":"900001","TITLE":"年报","ID":"AN112","PUBLISHDATE":"2026-12-20T00:00:00"}]}"#
        .utf8)
    let notices = try Feed.decode(payload, code: "900001")
    check(notices.count == 1 && notices.first?.article == "AN111", "公告关键词过滤")
    check(
      b.merge(notices, code: p.code, now: d(2026, 12, 20)).count == 1
        && b.merge(notices, code: p.code, now: d(2026, 12, 20)).isEmpty, "公告幂等")
    let disk = Disk(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: disk.root) }
    _ = try disk.load()
    try disk.save(b, images: [pic.id: Data([3, 6])])
    let saved = try disk.load()
    check(
      saved == b && FileManager.default.fileExists(atPath: disk.file(pic.id).path), "账本与附件写入和重读")
    disk.collect(Book())
    check(!FileManager.default.fileExists(atPath: disk.file(pic.id).path), "清理无引用附件")
    let sampleDate = d(2026, 12, 21)
    let empty = Store(root: disk.root.appendingPathComponent("fresh")).book
    check(empty.plans.isEmpty && empty.codes.isEmpty && empty.entries.isEmpty, "首次启动无计划、关注或账单")
    var sample = Book()
    sample.plans = [
      Plan(code: "900001", name: "示例甲", amount: 2500, start: sampleDate,
           frequency: .trading, skipUS: true, excluded: [20_261_224]),
      Plan(code: "900002", name: "示例乙", amount: 2500, start: sampleDate,
           frequency: .trading, skipUS: true),
      Plan(code: "900003", name: "示例丙", amount: 0, start: sampleDate,
           frequency: .trading, active: false),
    ]
    check(sample.codes.count == 3 && sample.plans.filter(\.active).count == 2, "可单独关注暂停的计划")
    check(sample.generate(sampleDate) == 2 && sample.pending.reduce(Cents(0)) { $0 + $1.amount } == 5000,
          "交易日只生成启用的计划")
    check(sample.pending.allSatisfy { sample.duplicate($0) == nil }, "不同基金等额不误判")
    sample.confirm(Set(sample.pending.prefix(1).map(\.id)), date: sampleDate)
    check(sample.pending.count == 1 && sample.entries.expenses == 2500, "勾选确认不影响其他投资")
    let daily = sample.plans.filter(\.active)
    check(
      daily.filter { $0.due(d(2026, 12, 24)) }.count == 1
        && !daily.contains { $0.due(d(2026, 12, 25)) }, "单项暂停及美股休市")
    check(
      [
        d(2027, 1, 1), d(2027, 1, 31), d(2027, 2, 10), d(2027, 2, 14), d(2027, 3, 26),
        d(2027, 5, 8), d(2027, 10, 5),
      ].allSatisfy { date in !daily.contains { $0.due(date) } }, "元旦、春节、调休周末及国庆")
    var manual = daily[0]
    manual.excluded.insert(20_261_222)
    check(!manual.due(d(2026, 12, 22)) && manual.due(d(2026, 12, 23)), "单只基金自定义停投日")
    let html =
      "<td>申购状态</td><td>限大额</td><td>定投状态</td><td>支持</td><td class=\"x\">日累计申购限额</td><td>5.00元</td>"
    var quote = try Quote.read(html, now: Date())
    check(quote.limit == "5.00元" && sample.update("900001", quote) == nil, "限额基线无误报")
    quote.limit = "2.00元"
    check(
      sample.update("900001", quote) != nil && sample.update("900001", quote) == nil
        && quote.concern(daily[0]) != nil, "额度变化仅提醒一次")
    if CommandLine.arguments.contains("--ocr") {
      let data = try Data(contentsOf: URL(fileURLWithPath: "Tests/receipt.png"))
      let result = try ParsedImage.process(data, recognize: true)
      print(result.scan.text)
      let again = try ParsedImage.process(data, recognize: false)
      check(result.photo.digest == again.photo.digest, "图片归一化指纹")
      check(
        result.scan.amount == 3680 && result.scan.date.map { fmt($0) } == "2026-12-20",
        "Vision 端到端识别")
    }
    if CommandLine.arguments.contains("--live") {
      guard let code = ProcessInfo.processInfo.environment["FUND_CODE"],
        code.range(of: #"^[0-9]{6}$"#, options: .regularExpression) != nil
      else { throw AppProblem.network }
      let trade = try await Quote.fetch(code)
      print("实时交易状态", trade.summary)
      let events = try await Feed.load(code)
      print("实时请求成功，匹配 \(events.count) 条公告", events.first?.title ?? "")
    }
    print("通过 \(count) 项检查")
  }
}
