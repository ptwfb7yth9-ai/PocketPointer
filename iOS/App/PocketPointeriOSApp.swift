import SwiftUI

@main
struct PocketPointeriOSApp: App {
    @State private var viewModel = PocketPointerViewModel()

    var body: some Scene {
        WindowGroup {
            MainTrackpadView(viewModel: viewModel)
                .preferredColorScheme(viewModel.settings.appearanceMode.colorScheme)
        }
    }
}
