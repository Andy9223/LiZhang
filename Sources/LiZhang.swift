import SwiftUI

@main
struct LiZhang: App {
  @StateObject var store = Store.shared
  init() {
    #if os(iOS)
      Background.register()
    #endif
  }
  var body: some Scene {
    #if os(macOS)
      Window("理账", id: "ledger") {
        Root().environmentObject(store).frame(
          minWidth: 415, idealWidth: 456, maxWidth: 660, minHeight: 650, idealHeight: 827)
      }
      .defaultSize(width: 456, height: 827).windowResizability(.contentMinSize)
    #else
      WindowGroup { Root().environmentObject(store) }
    #endif
  }
}
