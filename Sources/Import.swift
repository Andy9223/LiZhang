import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

struct Scan {
  var amount: Cents?
  var date: Date?
  var order: String?
  var merchant = ""
  var category: Category = .other
  var text = ""
  init(_ input: String) {
    text = input
    let s = input.replacingOccurrences(of: "：", with: ":").replacingOccurrences(of: "．", with: ".")
      .replacingOccurrences(of: "，", with: ",").replacingOccurrences(of: "￥", with: "¥")
    let lines = s.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
    let compact = lines.map { $0.replacingOccurrences(of: " ", with: "") }.joined(separator: "\n")
    func find(_ pattern: String, _ string: String) -> [String]? {
      guard let regex = try? NSRegularExpression(pattern: pattern),
        let m = regex.firstMatch(in: string, range: NSRange(string.startIndex..., in: string))
      else { return nil }
      return (0..<m.numberOfRanges).map { i in
        Range(m.range(at: i), in: string).map { String(string[$0]) } ?? ""
      }
    }
    let number = #"([0-9]{1,9}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?)(?![0-9.])"#
    for pattern in [
      #"(?:实付金额|实付款|实付|付款金额|支付金额|收款金额|实际支付|应付金额|交易金额|收入金额|扣款金额|合计)[:\s]*[+−\-¥]*\s*"# + number,
      #"(?:^|\n)[+−\-]\s*¥?\s*"# + number, #"¥\s*"# + number,
      #"(?:^|\n)(\d{1,9}(?:,\d{3})*\.\d{2})(?:元|\n|$)"#,
    ] {
      if let m = find(pattern, compact), let a = parseMoney(m[1]) {
        amount = a
        break
      }
    }
    if let m = find(
      #"(20\d\d)[年./-](\d{1,2})[月./-](\d{1,2})日?(?:\s*(\d{1,2}):(\d{2})(?::(\d{2}))?)?"#, compact)
    {
      let parts = DateComponents(
        year: Int(m[1]), month: Int(m[2]), day: Int(m[3]), hour: Int(m[4]) ?? 0,
        minute: Int(m[5]) ?? 0, second: Int(m[6]) ?? 0)
      if let d = cal.date(from: parts), cal.component(.day, from: d) == parts.day,
        cal.component(.month, from: d) == parts.month
      {
        date = d
      }
    }
    order = find(#"(?:交易单号|订单编号|交易号|订单号|流水号|商户单号)[:\s]*([A-Za-z0-9_-]{8,80})"#, compact)?[1]
    if let m = find(#"(?:收款方|商户名称|商家名称|交易对方|商品说明|收款商户)[:\s]*([^\n]{2,42})"#, compact) {
      merchant = m[1]
    } else if let first = lines.prefix(6).first(where: { str in
      (2...28).contains(str.count) && find(#"[\p{Han}a-zA-Z]"#, str) != nil
        && find(#"账单|成功|交易|详情|金额|支付|付款|微信|订单|单号|时间|转账|服务|收款|日期|[¥:]|^\d"#, str) == nil
    }) {
      merchant = first
    }
    category = Category.infer(compact)
    if category == .other && find(#"(?:^|\n)\+¥?\d"#, compact) != nil { category = .extra }
  }
}
enum AppProblem: LocalizedError {
  case image, network, storage
  var errorDescription: String? {
    switch self {
    case .image: return "图片无法读取，请换一张清晰的截图。"
    case .network: return "无法获取公告，请检查网络或稍后重试。"
    case .storage: return "账本读取失败。为保护原始记录，已停止写入。请先备份数据。"
    }
  }
}
struct ParsedImage {
  let photo: Receipt, data: Data, scan: Scan
  static func process(_ input: Data, recognize: Bool) throws -> ParsedImage {
    guard let src = CGImageSourceCreateWithData(input as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(
        src, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: 3000,
        ] as CFDictionary)
    else { throw AppProblem.image }
    let output = NSMutableData()
    guard
      let dst = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw AppProblem.image }
    CGImageDestinationAddImage(
      dst, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
    guard CGImageDestinationFinalize(dst) else { throw AppProblem.image }
    var text = ""
    if recognize {
      let request = VNRecognizeTextRequest()
      request.recognitionLevel = .accurate
      request.recognitionLanguages = ["zh-Hans", "en-US"]
      request.usesLanguageCorrection = true
      try VNImageRequestHandler(cgImage: image).perform([request])
      text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(
        separator: "\n")
    }
    let scan = Scan(text)
    let data = output as Data
    let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    return ParsedImage(photo: Receipt(digest: digest, order: scan.order), data: data, scan: scan)
  }
}
struct Feed {
  private struct Response: Decodable {
    struct Article: Decodable {
      var FUNDCODE: String, TITLE: String, PUBLISHDATE: String, ID: String
    }
    var Data: [Article]
  }
  static func decode(_ data: Data, code: String) throws -> [Notice] {
    let result = try JSONDecoder().decode(Response.self, from: data)
    guard !result.Data.isEmpty else { throw AppProblem.network }
    return result.Data.compactMap { item in
      guard item.FUNDCODE == code,
        item.ID.range(of: #"^AN[0-9]+$"#, options: .regularExpression) != nil,
        item.TITLE.range(of: "申购|限额|定期定额|定投|限购|大额|购买上限|暂停购买|恢复购买|转换转入", options: .regularExpression)
          != nil
      else { return nil }
      return Notice(
        code: code, article: item.ID, title: item.TITLE, date: String(item.PUBLISHDATE.prefix(10)))
    }
  }
  static func load(_ code: String) async throws -> [Notice] {
    guard code.range(of: #"^[0-9]{6}$"#, options: .regularExpression) != nil,
      let url = URL(
        string:
          "https://api.fund.eastmoney.com/f10/JJGG?fundcode=\(code)&type=0&pageIndex=1&pageSize=50")
    else { throw AppProblem.network }
    var request = URLRequest(
      url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
    request.setValue("https://fundf10.eastmoney.com/", forHTTPHeaderField: "Referer")
    request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
    request.httpShouldHandleCookies = false
    let (data, response) = try await PublicData.read(request)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw AppProblem.network }
    return try decode(data, code: code)
  }
}
