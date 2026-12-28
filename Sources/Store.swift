import SwiftUI
import UserNotifications

#if os(iOS)
  import BackgroundTasks
#endif

struct Disk {
  let root: URL
  var url: URL { root.appendingPathComponent("book.json") }
  func file(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString + ".jpg") }
  func load() throws -> Book {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    guard FileManager.default.fileExists(atPath: url.path) else { return Book() }
    return try JSONDecoder().decode(Book.self, from: Data(contentsOf: url))
  }
  func save(_ book: Book, images: [UUID: Data]) throws {
    #if os(iOS)
      let flags: Data.WritingOptions = [
        .atomic, .completeFileProtectionUntilFirstUserAuthentication,
      ]
    #else
      let flags: Data.WritingOptions = [.atomic]
    #endif
    for (id, data) in images { try data.write(to: file(id), options: flags) }
    try JSONEncoder().encode(book).write(to: url, options: flags)
  }
  func collect(_ book: Book) {
    let kept = Set(book.entries.flatMap { $0.pictures.map(\.id) })
    for path
      in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil))
      ?? [] where path.pathExtension == "jpg"
    {
      if let id = UUID(uuidString: path.deletingPathExtension().lastPathComponent),
        !kept.contains(id)
      {
        try? FileManager.default.removeItem(at: path)
      }
    }
  }
}
@MainActor final class Store: ObservableObject {
  @Published private(set) var book = Book()
  @Published var problem: String?
  @Published var checking = false
  @Published var failures = [String]()
  @Published var locked = false
  let disk: Disk
  static let shared: Store = {
    #if targetEnvironment(simulator)
      if ProcessInfo.processInfo.arguments.contains("-LiZhangUITest") { return fixture() }
    #endif
    return Store()
  }()
  init(root: URL? = nil, preview: Book? = nil) {
    disk = Disk(
      root: root
        ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LiZhang-Local"))
    if let preview {
      book = preview
      return
    }
    do {
      let fresh = !FileManager.default.fileExists(atPath: disk.url.path)
      book = try disk.load()
      if fresh {
        try disk.save(book, images: [:])
      }
      disk.collect(book)
    } catch {
      locked = true
      problem = AppProblem.storage.localizedDescription
    }
  }
  @discardableResult func change(images: [UUID: Data] = [:], _ edit: (inout Book) -> Void) -> Bool {
    guard !locked else {
      problem = AppProblem.storage.localizedDescription
      return false
    }
    var next = book
    edit(&next)
    guard next != book else { return true }
    do {
      try disk.save(next, images: images)
      let old = book
      book = next
      if old.entries.flatMap(\.pictures) != next.entries.flatMap(\.pictures) { disk.collect(next) }
      if old.plans != next.plans { scheduleReminders() }
      return true
    } catch {
      problem = "保存失败，未更改账本。" + error.localizedDescription
      return false
    }
  }
  func remove(_ e: Entry) -> Bool { change { $0.entries.removeAll { $0.id == e.id } } }
  func put(_ e: Entry, images: [UUID: Data], merge: UUID? = nil) -> Bool {
    let before = book.warnings(e.date)
    guard
      change(
        images: images,
        { b in
          b.entries.removeAll { $0.id == e.id || $0.id == merge }
          b.entries.insert(e, at: 0)
        })
    else { return false }
    let warnings = book.warnings(e.date)
    if !e.pending && !warnings.isEmpty && warnings != before {
      let message = fmt(e.date, "M月d日") + " · " + warnings.joined(separator: "，")
      problem = message
      notify(title: "预算提醒", text: message)
    }
    return true
  }
  func generate() {
    var added = 0
    if change({ added = $0.generate(Date()) }), added > 0 {
      notify(title: "定投待确认", text: "有 \(added) 笔新记录，请核实实际扣款。")
    }
  }
  private var attempts = [String: Date]()
  func refresh(force: Bool = false) async {
    #if targetEnvironment(simulator)
      if ProcessInfo.processInfo.arguments.contains("-LiZhangUITest") { return }
    #endif
    guard !checking, !locked else { return }
    let codes = book.codes.filter {
      force || Date().timeIntervalSince(attempts[$0] ?? .distantPast) >= 900
    }
    guard !codes.isEmpty else { return }
    checking = true
    defer { checking = false }
    for code in codes { attempts[code] = Date() }
    // Keep requests bounded. A missing feed must not overwrite the last successful quote.
    var changes = [(String, String)]()
    var results = [(String, [Notice]?, Quote?)]()
    for start in stride(from: 0, to: codes.count, by: 4) {
      if Task.isCancelled { break }
      await withTaskGroup(of: (String, [Notice]?, Quote?).self) { group in
        for code in codes[start..<min(start + 4, codes.count)] {
          group.addTask {
            async let articles = try? Feed.load(code)
            async let quote = try? Quote.fetch(code)
            return await (code, articles, quote)
          }
        }
        for await result in group { results.append(result) }
      }
    }
    var merged = book
    for (code, list, quote) in results where merged.codes.contains(code) {
      failures.removeAll { $0 == code }
      if list == nil || quote == nil { failures.append(code) }
      if let quote, let info = merged.update(code, quote) {
        changes.append(("\(code) · 公开限额或状态有变化", info))
      }
      if let list {
        let new = merged.merge(list, code: code, now: Date())
        if let first = new.first { changes.append(("\(code) · \(new.count) 条申购相关公告", first.title)) }
      }
    }
    if change({ $0 = merged }) {
      for (title, detail) in changes { notify(title: title, text: detail) }
    }
  }
  func requestNotifications() async {
    do {
      let ok = try await UNUserNotificationCenter.current().requestAuthorization(options: [
        .alert, .sound, .badge,
      ])
      if ok {
        scheduleReminders()
        problem = "已开启系统通知。"
      } else {
        problem = "通知未获授权，可在系统设置里允许理账发送通知。"
      }
    } catch { problem = error.localizedDescription }
  }
  func notify(title: String, text: String) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = text
    content.sound = .default
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil),
      withCompletionHandler: nil)
  }
  func scheduleReminders() {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: (0..<48).map { "due\($0)" })
    let active = book.plans.filter(\.active)
    guard !active.isEmpty else { return }
    var count = 0
    for i in 1...400 {
      let date = shift(day(Date()), i)
      guard active.contains(where: { $0.due(date) }) else { continue }
      var parts = cal.dateComponents([.year, .month, .day], from: date)
      parts.hour = 19
      parts.timeZone = cal.timeZone
      let content = UNMutableNotificationContent()
      content.title = "今天有定投计划"
      content.body = "请在支付宝核对扣款，再来理账确认。"
      content.sound = .default
      center.add(
        UNNotificationRequest(
          identifier: "due\(count)", content: content,
          trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)),
        withCompletionHandler: nil)
      count += 1
      if count == 48 { break }
    }
  }
}
#if os(iOS)
  enum Background {
    static let key = (Bundle.main.bundleIdentifier ?? "com.example.LiZhang") + ".refresh"
    static func schedule() {
      let request = BGAppRefreshTaskRequest(identifier: key)
      request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
      do { try BGTaskScheduler.shared.submit(request) } catch { print("系统未安排后台刷新", error) }
    }
    static func register() {
      BGTaskScheduler.shared.register(forTaskWithIdentifier: key, using: .main) { task in
        schedule()
        let update = Task { @MainActor in
          let store = Store.shared
          store.generate()
          await store.refresh()
          task.setTaskCompleted(success: !Task.isCancelled && store.failures.isEmpty)
        }
        task.expirationHandler = { update.cancel() }
      }
    }
  }
#endif
