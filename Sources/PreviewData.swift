#if targetEnvironment(simulator)
  import Foundation

  extension Store {
    /// No device build includes the sample ledger. The UI tests use a private temporary directory.
    static func fixture() -> Store {
      let today = Date()
      var b = Book()
      b.monthly = 550000
      b.daily = 20000
      func entry(
        _ days: Int, _ amount: Cents, _ title: String, _ category: Category, _ tags: [String] = []
      ) {
        let stamp = shift(today, -days).addingTimeInterval(-Double(b.entries.count))
        b.entries.append(
          Entry(date: stamp, amount: amount, category: category, merchant: title, tags: tags))
      }
      entry(0, 3200, "午间简餐", .food, ["工作日"])
      entry(0, 600, "地铁出行", .travel, ["通勤"])
      entry(0, 1680, "冰拿铁", .food, ["咖啡"])
      entry(1, 25900, "跑步鞋", .shopping, ["运动"])
      entry(1, 10000, "指数基金", .invest, ["定投"])
      entry(3, 6800, "朋友聚餐", .food)
      entry(4, 32000, "羽毛球馆", .sport)
      entry(6, 22800, "日用品", .home)
      entry(7, 5120, "超市", .shopping)
      entry(10, 24800, "周末短途", .trip)
      entry(12, 70000, "房租", .home)
      entry(13, 6280, "晚餐", .food)
      entry(16, 850000, "工资", .salary)
      entry(18, 38500, "耳机", .shopping)
      b.goals = [
        Goal(name: "旅行基金", target: 1_200_000, deposits: [Deposit(amount: 780000)]),
        Goal(
          name: "新相机", target: 800000, symbol: "camera.fill", deposits: [Deposit(amount: 240000)]),
      ]
      b.generate(today)
      let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      return Store(root: root, preview: b)
    }
  }
#endif
