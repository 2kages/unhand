import SwiftUI

@main
struct PhoneConnectorApp: App {
    private let model = Model.shared

    var body: some Scene {
        WindowGroup {
            HomeView(model: model)
                // Text has one size, whatever the phone is set to.
                .dynamicTypeSize(.large)
                // The app speaks Vietnamese only, also where iOS writes a date for it.
                .environment(\.locale, Locale(identifier: "vi"))
                .task { await model.run() }
        }
    }
}
