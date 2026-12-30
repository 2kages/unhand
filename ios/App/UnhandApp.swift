import SwiftUI

@main
struct UnhandApp: App {
    private let model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                // Text has one size, whatever the phone is set to. This is for the parts that the system draws.
                .dynamicTypeSize(.large)
                .tint(.ink)
                .symbolRenderingMode(.monochrome)
                .task { Demo.start(model); await model.run() }
        }
    }
}

private struct RootView: View {
    let model: AppModel

    var body: some View {
        Group {
            if model.setup == .done || model.isSetupLater {
                HomeView(model: model)
            } else {
                SetupView(model: model)
            }
        }
        // Whatever the owner is doing: the AI's page waits for two minutes.
        .fullScreenCover(item: Binding { model.status?.asking } set: { _ in }) { asking in
            SignInRequest(asking: asking) { await model.answer($0) }
        }
    }
}
