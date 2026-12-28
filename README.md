# 理账 · LiZhang

用 SwiftUI 编写的 iPhone 本地记账应用。选一张付款截图，在手机上识别金额、日期和商户，核对后保存。月底可以查看钱花在了哪里，也可以导出筛选后的账单。

A local-first iPhone ledger built with SwiftUI and Apple Vision. Track spending, budgets, savings goals and recurring investments. The interface is in Simplified Chinese.

![理账的账本、收支分析、定投核对和存钱目标四个页面，均使用虚构数据](docs/preview.png)

*SwiftUI 静态预览，使用示例数据。首次启动时账本和定投计划均为空。*

## 用 Xcode 运行

需要 Mac、完整的 Xcode 和 iOS 17 或更高版本的设备或模拟器。项目没有第三方包依赖。

```sh
git clone https://github.com/Andy9223/LiZhang.git
cd LiZhang
open LiZhang.xcodeproj
```

- **模拟器**　选择 `LiZhang` 方案和一台 iPhone 模拟器，按 ⌘R。
- **真机**　在应用目标的 Signing & Capabilities 中选择自己的 Team，启用自动签名，并把 `com.example.LiZhang` 换成自己唯一的 Bundle Identifier。连接并解锁 iPhone，按 Xcode 提示完成设备设置，再按 ⌘R。
- **升级**　保留自己的签名团队和应用标识，直接覆盖安装。删除应用可能同时删除本地数据。

## 从第一笔账开始

| 想做什么 | 在哪里操作 |
| --- | --- |
| 记一笔收支 | 点底部加号，输入金额、分类，可附上标签、备注和凭证。金额以人民币分存储，日期按北京时间计算。 |
| 导入付款截图 | 点「图片导入」。第一张用于识别，其余作为同一笔账的附件。核对结果和重复提示后再保存。 |
| 看预算与趋势 | 在「预算与设置」中填写日预算、月预算，留空可关闭。到「分析」查看趋势和分类占比。 |
| 核对定投 | 在「定投」中添加自己的计划。到期后按实际回执确认、修改或跳过，待确认记录不计入支出。 |
| 存钱和导出 | 「目标」单独记录存取进度。「搜索与导出」可按日期、标签、分类等筛选并导出 CSV。 |

## 隐私和数据边界

- 账本和附件保存在应用的本地目录。文字识别由 Apple Vision 在设备上完成。附件会被压缩，重要凭证请保留原件。
- CSV 只导出筛选后的已确认账单，不包含附件、定投计划或储蓄记录，无法用作完整备份。
- 新增计划时「关注公开公告」默认开启。保存前可以关闭。启用后，应用按基金代码请求天天基金的公开页面和公告，不在请求中附带账本、图片或投资金额。暂停计划不会自动关闭关注。
- 理账不读取支付宝账户，也不会发起交易。公开渠道的状态和限额可能与实际扣款渠道不同。后台刷新由 iOS 调度，公告也可能延迟。
- 交易日模式使用 [Market.swift](Sources/Market.swift) 中的 2026–2027 年日历，部分休市日期为预估。临时停投可在计划中单独添加。超出覆盖年份后需要更新日历。

## 测试与贡献

在安装了 Xcode 的 Mac 上，从仓库根目录运行以下命令。测试使用临时账本和模拟付款凭证。

```sh
bash Tests/check.sh          # 离线逻辑检查
bash Tests/check.sh --ocr    # 另含 Vision 识别与图片指纹检查
```

可选的联网测试需要先将环境变量 `FUND_CODE` 设为用于查询的六位代码，再运行 `bash Tests/check.sh --live`。在 Xcode 中选择 iPhone 模拟器并按 ⌘U，可运行使用临时账本的界面测试。

欢迎通过 [Issues](https://github.com/Andy9223/LiZhang/issues) 反馈问题，或提交带回归测试的 Pull Request。复现识别问题时请使用虚构的付款凭证，不要上传真实账单、交易单号、账户信息或签名文件。

## 许可证

[MIT](LICENSE)
