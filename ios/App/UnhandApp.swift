import SwiftUI

@main
struct UnhandApp: App {
    private let model = AppModel.shared

    init() { Language.begin(isNew: model.isNew) }

    var body: some Scene {
        WindowGroup {
            Styled {
                // Until the language is known it looks as while iOS starts the app.
                if Language.isOpen { Color.page.ignoresSafeArea() } else { RootView(model: model) }
            }
            .task {
                await Language.settle()
                Demo.start(model)
                await model.run()
            }
        }
    }
}

private struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            if model.setup == .done || model.isSetupLater {
                HomeView(model: model)
            } else {
                SetupView(model: model)
            }
        }
        .onOpenURL(perform: model.opened)
        .alert(Text(.reconnectCall), isPresented: $model.asksAboutCall) {
            Button(role: .destructive) { model.reconnect(isAgreed: true) } label: { Text(.reconnectGo) }
            Button(role: .cancel) {} label: { Text(.commonCancel) }
        } message: { Text(.reconnectGoBody) }
    }
}

/// What holds for every window of the app.
struct Styled<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            // Text has one size, whatever the phone is set to. This is for the parts that the system draws.
            .dynamicTypeSize(.large)
            .tint(.ink)
            .symbolRenderingMode(.monochrome)
            .environment(\.locale, Language.now.locale)
            .background { Look.Setter(look: .now).accessibilityHidden(true) }
    }
}
