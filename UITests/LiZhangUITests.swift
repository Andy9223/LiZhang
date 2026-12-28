import XCTest

final class LiZhangUITests: XCTestCase {
  @MainActor
  func testLedger() throws {
    #if targetEnvironment(simulator)
      continueAfterFailure = false
      let app = XCUIApplication()
      app.launchArguments = [
        "-LiZhangUITest", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
      ]
      app.launch()
      func tap(_ name: String) {
        let button = app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 6), "找不到按钮 \(name)")
        button.tap()
      }
      func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.lifetime = .keepAlways
        shot.name = name
        add(shot)
      }
      func waitFor(_ label: String) {
        XCTAssertTrue(
          app.staticTexts[label].firstMatch.waitForExistence(timeout: 7), "找不到 \(label)")
      }
      waitFor("理账")
      capture("01-Ledger")
      tap("分析")
      waitFor("支出趋势")
      capture("02-Analysis")
      tap("全年")
      tap("定投")
      waitFor("基金定投")
      capture("03-Plans")
      tap("全部计划")
      tap("公告")
      tap("目标")
      waitFor("存钱目标")
      capture("04-Savings")
      tap("账本")
      tap("记一笔")
      let amount = app.textFields["entry.amount"].firstMatch
      XCTAssertTrue(amount.waitForExistence(timeout: 6))
      capture("05-Editor")
      amount.tap()
      amount.typeText("13.28")
      tap("保存账单")
      tap("搜索与导出")
      waitFor("搜索与导出")
      let search = app.textFields["search.query"].firstMatch
      XCTAssertTrue(search.waitForExistence(timeout: 5))
      search.tap()
      search.typeText("13.28")
      waitFor("共 1 笔")
      tap("关闭")
      tap("预算与设置")
      waitFor("预算与设置")
      tap("关闭")
      tap("隐藏收支")
      tap("显示收支")
    #else
      throw XCTSkip("界面测试仅允许在模拟器的临时账本中运行。")
    #endif
  }
}
