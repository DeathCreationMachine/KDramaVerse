import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            Tab("Discover", systemImage: "sparkles.tv", value: AppTab.discover) {
                NavigationStack(path: $model.discoverPath) { DiscoverView().routes() }
            }
            Tab("My Lists", systemImage: "rectangle.stack.fill", value: AppTab.library) {
                NavigationStack(path: $model.libraryPath) { LibraryView().routes() }
            }
            Tab("Community", systemImage: "bubble.left.and.bubble.right.fill", value: AppTab.community) {
                NavigationStack(path: $model.communityPath) { CommunityView().routes() }
            }
            Tab("Profile", systemImage: "person.crop.circle.fill", value: AppTab.profile) {
                NavigationStack(path: $model.profilePath) { ProfileView().routes() }
            }
        }
        .sheet(isPresented: $model.showPaywall) { PaywallView() }
        .sheet(isPresented: $model.showAuth) { AuthView() }
        .alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

extension View {
    func routes() -> some View {
        navigationDestination(for: Route.self) { route in RouteView(route: route) }
    }
}

struct RouteView: View {
    let route: Route
    var body: some View {
        switch route {
        case .drama(let id): DramaDetailView(showId: id)
        case .thread(let t): ThreadView(thread: t)
        case .board(let b): BoardView(board: b)
        case .showThreads(let id, let name): BoardView(board: Board(id: "drama", title: name, subtitle: "Drama discussion", symbol: "film", sort: 0), showId: id, showName: name)
        case .list(let id): CustomListView(listId: id)
        case .status(let s): StatusListView(status: s)
        case .stats: StatsView()
        case .editProfile: EditProfileView()
        case .settings: SettingsView()
        case .blocked: BlockedUsersView()
        case .legal(let doc): LegalDocView(doc: doc)
        case .user(let id): PublicProfileView(userId: id)
        }
    }
}
