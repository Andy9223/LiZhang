import Foundation

// Local ledger dates use China Standard Time to keep the daily plan, history and budget in sync.
enum Market {
  static func key(_ d: Date) -> Int {
    let parts = cal.dateComponents([.year, .month, .day], from: d)
    return parts.year! * 10000 + parts.month! * 100 + parts.day!
  }
  static let domestic: [ClosedRange<Int>] = [
    20_260_101...20_260_103, 20_260_215...20_260_223, 20_260_404...20_260_406,
    20_260_501...20_260_505,
    20_260_619...20_260_621, 20_260_925...20_260_927, 20_261_001...20_261_007,
    20_270_101...20_270_103, 20_270_205...20_270_213, 20_270_403...20_270_405,
    20_270_501...20_270_505,
    20_270_609...20_270_609, 20_270_915...20_270_915, 20_271_001...20_271_007,
  ]
  static let us: Set<Int> = [
    20_260_101, 20_260_119, 20_260_216, 20_260_403, 20_260_525, 20_260_619, 20_260_703, 20_260_907,
    20_261_126, 20_261_225,
    20_270_101, 20_270_118, 20_270_215, 20_270_326, 20_270_531, 20_270_618, 20_270_705, 20_270_906,
    20_271_125, 20_271_224,
  ]
  static func reason(_ d: Date, plan p: Plan) -> String? {
    let n = key(d)
    if !(2...6).contains(cal.component(.weekday, from: d)) { return "周末" }
    if domestic.contains(where: { $0.contains(n) }) { return "境内节假日" }
    if p.excluded.contains(n) { return "手动停投" }
    if p.skipUS && us.contains(n) { return "美股休市预估" }
    return nil
  }
}
struct Quote: Codable, Equatable {
  var status: String, regular: String, limit: String
  var checked: Date
  var summary: String { "\(status) · 定投\(regular) · \(limit)" }
  func concern(_ p: Plan) -> String? {
    if day(checked) != day(Date()) { return "尚未更新" }
    if status.contains("暂停") || regular.contains("不支持") || regular.contains("暂停")
      || limit == "0.00元" || limit == "0元"
    {
      return "可能暂停，请核实"
    }
    if let n = parseMoney(limit.replacingOccurrences(of: "元", with: "")), n < p.amount {
      return "可能超限，请核实"
    }
    if !status.contains("开放") && !status.contains("限大额") { return "状态待核实" }
    return nil
  }
  static func read(_ html: String, now: Date) throws -> Self {
    func cell(_ key: String) throws -> String {
      let regex = try NSRegularExpression(
        pattern: "<td[^>]*>\\s*" + key + "\\s*</td>\\s*<td[^>]*>\\s*([^<]{1,50})</td>",
        options: .caseInsensitive)
      guard let m = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
        let range = Range(m.range(at: 1), in: html)
      else { throw AppProblem.network }
      let value = String(html[range]).trimmingCharacters(in: .whitespacesAndNewlines)
      guard !value.isEmpty && value != "--" else { throw AppProblem.network }
      return value
    }
    return try Quote(
      status: cell("申购状态"), regular: cell("定投状态"), limit: cell("日累计申购限额"), checked: now)
  }
  static func fetch(_ code: String) async throws -> Quote {
    guard code.range(of: #"^[0-9]{6}$"#, options: .regularExpression) != nil,
      let url = URL(string: "https://fundf10.eastmoney.com/jjfl_\(code).html")
    else { throw AppProblem.network }
    var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
    req.httpShouldHandleCookies = false
    let (data, response) = try await PublicData.read(req)
    guard (response as? HTTPURLResponse)?.statusCode == 200,
      let html = String(data: data, encoding: .utf8)
    else { throw AppProblem.network }
    return try read(html, now: Date())
  }
}
extension Book {
  mutating func update(_ code: String, _ quote: Quote) -> String? {
    let previous = quotes.updateValue(quote, forKey: code)
    guard let previous, previous.summary != quote.summary else { return nil }
    let info = previous.summary + " → " + quote.summary
    notices.insert(
      Notice(
        code: code, article: "trade-" + UUID().uuidString, title: "天天基金交易状态变化 · " + info,
        date: fmt(quote.checked)), at: 0)
    return info
  }
}

enum PublicData {
  // Retry transient failures only. Never replace a valid prior reading with guessed values.
  static func read(_ request: URLRequest) async throws -> (Data, URLResponse) {
    for attempt in 0...2 {
      try Task.checkCancellation()
      do {
        let result = try await URLSession.shared.data(for: request)
        if let status = (result.1 as? HTTPURLResponse)?.statusCode,
           (500...599).contains(status), attempt < 2 {
          try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 800_000_000)
          continue
        }
        return result
      } catch let error as URLError {
        guard attempt < 2, [.networkConnectionLost, .timedOut, .cannotConnectToHost,
          .cannotFindHost, .dnsLookupFailed].contains(error.code) else { throw error }
        try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 800_000_000)
      }
    }
    throw AppProblem.network
  }
}
