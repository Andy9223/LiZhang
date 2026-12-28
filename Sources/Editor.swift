import PhotosUI
import SwiftUI

struct Editor: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var close
  let initial: Entry, scanning: Bool
  @State var e: Entry
  @State var amount: String
  @State var tags: String
  @State var photos = [PhotosPickerItem]()
  @State var images = [UUID: Data]()
  @State var busy = false
  @State var show = false
  @State var recognize = false
  @State var confirm = false
  @State var deleting = false
  @State var duplicate: Entry?
  @State var reason = ""
  @State var status = ""
  @State var ocr = ""
  @State var error = ""
  @State var expanded = false
  @State var preview: Receipt?
  @State var openPicker = false
  init(initial: Entry, scanning: Bool) {
    self.initial = initial
    self.scanning = scanning
    _e = State(initialValue: initial)
    _amount = State(initialValue: initial.amount > 0 ? raw(initial.amount) : "")
    _tags = State(initialValue: initial.tags.joined(separator: " "))
  }
  var exists: Bool { store.book.entries.contains { $0.id == initial.id } }
  var body: some View {
    Modal(initial.pending ? "核对投资" : exists ? "编辑账单" : scanning ? "识别账单" : "记一笔") {
      Page {
        if initial.pending { Text("实际扣款请以支付宝为准。确认前不计入支出。").hint() }
        if scanning || e.planID != nil { scanButton }
        if busy { ProgressView("正在本机识别图片…") }
        if !status.isEmpty { Text(status).font(.callout).foregroundStyle(Color.clay).card(12) }
        if !ocr.isEmpty {
          DisclosureGroup("查看识别原文") { Text(ocr).font(.footnote).textSelection(.enabled) }.hint()
        }
        amountPanel
        if e.planID == nil { categories }
        details
        attachments
        if !scanning && e.planID == nil { scanButton }
        if exists {
          Button(initial.pending ? "跳过这笔投资" : "删除账单", role: .destructive) { deleting = true }
            .foregroundStyle(Color.coral).frame(maxWidth: .infinity, minHeight: 44)
        }
      }
      VStack(spacing: 8) {
        if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(Color.coral) }
        Action(e.category == .invest ? "核对并确认投资" : "保存账单", "checkmark") { validate() }.disabled(
          busy
        ).opacity(busy ? 0.4 : 1)
      }.padding(.horizontal, 18).padding(.vertical, 10)
    }.photosPicker(isPresented: $show, selection: $photos, maxSelectionCount: 12, matching: .images)
      .onChange(of: photos) { _, new in if !new.isEmpty { Task { await load(new) } } }
      .task {
        if scanning && !openPicker {
          openPicker = true
          try? await Task.sleep(nanoseconds: 400_000_000)
          recognize = true
          show = true
        }
      }
      .sheet(item: $preview) { p in
        Modal("账单附件") {
          if let im = photo(p) {
            GeometryReader { proxy in
              ScrollView([.vertical, .horizontal]) {
                im.resizable().scaledToFit().frame(width: proxy.size.width * (expanded ? 2 : 1))
                  .onTapGesture(count: 2) { expanded.toggle() }
              }
            }
            Button(expanded ? "适合屏幕" : "放大图片") { expanded.toggle() }.padding()
          }
        }
      }
      .alert("确认这笔投资已扣款？", isPresented: $confirm) {
        Button("已扣款，确认入账") { save() }
        Button("返回核对", role: .cancel) {}
      } message: {
        Text("\(e.title) · \(fmt(e.date)) · \(money(e.amount))\n只记录收支，不会发起实际扣款。")
      }
      .alert(
        "疑似重复账单",
        isPresented: Binding(get: { duplicate != nil }, set: { if !$0 { duplicate = nil } }),
        presenting: duplicate
      ) { d in
        Button("返回检查", role: .cancel) {}
        if d.pending && e.category == .invest && e.planID == nil && !exists {
          Button("关联待确认定投") {
            linked = d.id
            confirm = true
          }
        }
        Button("仍单独记账", role: .destructive) { proceed() }
      } message: { d in
        Text(duplicateMessage(d))
      }
      .alert(initial.pending ? "跳过这笔投资？" : "删除这笔账单及附件？", isPresented: $deleting) {
        Button("取消", role: .cancel) {}
        Button("确定", role: .destructive) { if store.remove(initial) { close() } }
      }
  }
  @State var linked: UUID?
  var scanButton: some View {
    Action("从账单截图识别", "viewfinder", false) {
      recognize = true
      show = true
    }.disabled(busy)
  }
  var amountPanel: some View {
    VStack(alignment: .leading, spacing: 15) {
      if e.planID == nil {
        HStack {
          Chip("支出", !e.income) { if e.income { e.category = .food } }
          Chip("收入", e.income) { if !e.income { e.category = .salary } }
          Spacer()
          DatePicker("", selection: $e.date, in: ...Date(), displayedComponents: .date)
            .labelsHidden()
        }
      } else {
        DatePicker("扣款日期", selection: $e.date, in: ...Date(), displayedComponents: .date)
      }
      HStack {
        Text("¥").numeral(26)
        TextField("0.00", text: $amount).accessibilityIdentifier("entry.amount").inputMoney()
          .numeral(36, .bold)
      }
      if let a = parseMoney(amount) {
        let candidate: Entry = {
          var x = e
          x.amount = a
          return x
        }()
        if let hit = store.book.duplicate(candidate) {
          Text("请核对 · " + hit.1 + "（" + hit.0.title + "）").font(.footnote).foregroundStyle(
            Color.coral)
        }
      }
    }.card()
  }
  var categories: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 15) {
      ForEach(Category.allCases.filter { $0.income == e.income }) { c in
        Button {
          e.category = c
        } label: {
          VStack(spacing: 7) {
            if e.category == c {
              Image(systemName: c.symbol).font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white).frame(width: 42, height: 42).background(
                  Color.clay, in: Circle())
            } else {
              Glyph(c.symbol, c.tint)
            }
            Text(c.rawValue).font(.system(size: 13, weight: e.category == c ? .bold : .regular))
              .foregroundStyle(e.category == c ? Color.clay : .ink)
          }.frame(maxWidth: .infinity)
        }
      }
    }.card()
  }
  var details: some View {
    VStack(alignment: .leading, spacing: 9) {
      Field("商户 / 项目", "选填", $e.merchant)
      Divider()
      Field("自定义标签", "空格或逗号分隔", $tags)
      if !store.book.tags.isEmpty {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack {
            ForEach(store.book.tags, id: \.self) { tag in
              let list = cleanTags(tags)
              Chip("#" + tag, list.contains(tag)) {
                tags = (list.contains(tag) ? list.filter { $0 != tag } : list + [tag]).joined(
                  separator: " ")
              }
            }
          }
        }.padding(.vertical, 4)
      }
      Divider()
      TextField("写点备注…", text: $e.note, axis: .vertical).lineLimit(2...8).padding(.vertical, 5)
    }.card()
  }
  var attachments: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("附件 · \(e.pictures.count)").font(.headline)
        Spacer()
        Button {
          recognize = false
          show = true
        } label: {
          Label("添加图片", systemImage: "photo.badge.plus").foregroundStyle(Color.clay)
        }
        .disabled(busy)
      }
      if !e.pictures.isEmpty {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack {
            ForEach(e.pictures) { p in
              ZStack(alignment: .topTrailing) {
                Button {
                  preview = p
                } label: {
                  if let im = photo(p) {
                    im.resizable().scaledToFill().frame(width: 88, height: 100).clipped().clipShape(
                      RoundedRectangle(cornerRadius: 10))
                  } else {
                    Text("文件缺失")
                  }
                }
                Button {
                  e.pictures.removeAll { $0.id == p.id }
                  images[p.id] = nil
                } label: {
                  Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.65)).font(.title2)
                }.padding(3)
              }
            }
          }
        }
      }
      Text("同一笔可附多张图片。识别时以第一张为准。").hint()
    }.card()
  }
  func photo(_ p: Receipt) -> Image? {
    guard let data = images[p.id] ?? (try? Data(contentsOf: store.disk.file(p.id))) else {
      return nil
    }
    #if os(iOS)
      return UIImage(data: data).map { Image(uiImage: $0) }
    #else
      return NSImage(data: data).map { Image(nsImage: $0) }
    #endif
  }
  @MainActor func load(_ list: [PhotosPickerItem]) async {
    busy = true
    status = ""
    error = ""
    defer {
      busy = false
      photos = []
    }
    for (i, item) in list.enumerated() {
      do {
        guard let input = try await item.loadTransferable(type: Data.self) else {
          throw AppProblem.image
        }
        let scan = recognize && i == 0
        let parsed = try await Task.detached(priority: .userInitiated) {
          try ParsedImage.process(input, recognize: scan)
        }.value
        let p = parsed.photo
        if !e.pictures.contains(where: { $0.digest == p.digest }) {
          images[p.id] = parsed.data
          e.pictures.append(p)
        } else {
          status = "已忽略同一笔中的重复图片。"
        }
        if scan {
          let receipt = parsed.scan
          ocr = receipt.text
          if let a = receipt.amount { amount = raw(a) }
          if let date = receipt.date, date <= Date() { e.date = date }
          if e.planID == nil {
            if !receipt.merchant.isEmpty { e.merchant = receipt.merchant }
            e.category = receipt.category
          }
          status = receipt.amount == nil ? "未读到明确金额，请手动填写并核对。" : "已填入识别结果，请核对金额、日期和分类。"
        }
      } catch { self.error = "部分图片未导入。" + error.localizedDescription }
    }
  }
  func duplicateMessage(_ d: Entry) -> String {
    let info = [
      fmt(d.date, "yyyy-MM-dd HH:mm"), d.title, money(d.amount), d.pending ? "（待确认）" : "",
    ]
    return reason + "\n" + info.joined(separator: "  ")
  }
  func validate() {
    error = ""
    linked = nil
    guard let n = parseMoney(amount) else {
      error = "请填写大于 0 的金额，最多两位小数。"
      return
    }
    e.amount = n
    e.tags = cleanTags(tags)
    e.merchant = e.merchant.trimmingCharacters(in: .whitespacesAndNewlines)
    if let (other, message) = store.book.duplicate(e) {
      reason = message
      duplicate = other
    } else {
      proceed()
    }
  }
  func proceed() { if e.category == .invest { confirm = true } else { save() } }
  func save() {
    var copy = e
    copy.pending = false
    if let linked, let d = store.book.pending.first(where: { $0.id == linked }) {
      copy.planID = d.planID
      if copy.merchant.isEmpty { copy.merchant = d.merchant }
      copy.tags = Array(Set(e.tags + d.tags)).sorted()
    }
    if store.put(copy, images: images, merge: linked) { close() }
  }
}
