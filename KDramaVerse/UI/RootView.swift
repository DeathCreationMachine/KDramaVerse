import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("kdramaverse.hasOnboarded") private var hasOnboarded = false

    private var shouldShowOnboarding: Bool {
        model.scenario == "onboarding" || (model.booted && !hasOnboarded && !model.signedIn && model.scenario == nil)
    }

    var body: some View {
        @Bindable var model = model
        Group {
            if shouldShowOnboarding {
                OnboardingView()
            } else {
                TabView(selection: Binding(get: { model.tab }, set: { model.tab = $0; model.tabChanged(to: $0) })) {
                    Tab("Home", systemImage: "house", value: AppTab.home) {
                        NavigationStack(path: $model.homePath) { HomeView().routes() }
                    }
                    Tab("Discover", systemImage: "magnifyingglass", value: AppTab.search) {
                        NavigationStack(path: $model.searchPath) { SearchView().routes() }
                    }
                    Tab("Community", systemImage: "bubble.left.and.bubble.right", value: AppTab.community) {
                        NavigationStack(path: $model.communityPath) { CommunityHubView().routes() }
                    }
                    Tab("Diary", systemImage: "book", value: AppTab.diary) {
                        NavigationStack(path: $model.diaryPath) { DiaryListsHubView().routes() }
                    }
                    Tab("Profile", systemImage: "person.crop.circle", value: AppTab.profile) {
                        NavigationStack(path: $model.profilePath) { MyProfileView().routes() }
                    }
                }
                .tint(Theme.persimmon)
            }
        }
        .onChange(of: model.signedIn) { _, isSignedIn in
            if isSignedIn { hasOnboarded = true }
        }
        .sheet(isPresented: $model.showPaywall) { PaywallView() }
        .sheet(isPresented: $model.showAuth) { AuthView() }
        .sheet(isPresented: $model.showLogPicker) { LogPickerSheet() }
        .sheet(isPresented: $model.showNotifications) { NotificationCenterSheet() }
        .sheet(item: $model.logRequest) { req in LogSheet(request: req) }
        .sheet(item: Binding(get: { model.listEditor.map(ListEditorItem.init) }, set: { model.listEditor = $0?.draft })) { item in
            ListEditorSheet(draft: item.draft)
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

struct ListEditorItem: Identifiable {
    var draft: ListDraft
    var id: String { draft.id?.uuidString ?? "new" }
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
        case .person(let id): PersonView(personId: id)
        case .genre(let id, let name): BrowseView(title: name, kind: .genre(id))
        case .network(let id, let name): BrowseView(title: name, kind: .network(id))
        case .review(let id): ReviewDetailView(logId: id)
        case .list(let id): ListDetailView(listId: id)
        case .user(let id): MemberProfileView(userId: id)
        case .diary(let id): DiaryView(userId: id)
        case .followers(let id): MemberListView(userId: id, followers: true)
        case .following(let id): MemberListView(userId: id, followers: false)
        case .thread(let t): ThreadView(thread: t)
        case .board(let b): BoardView(board: b)
        case .showThreads(let id, let name): BoardView(board: Board(id: "drama", title: name, subtitle: "Drama discussion", symbol: "film", sort: 0), showId: id, showName: name)
        case .showReviews(let id, let name): ShowReviewsView(showId: id, showName: name)
        case .tracking: LibraryView()
        case .status(let s): StatusListView(status: s)
        case .stats: StatsView()
        case .yearInReview: YearInReviewView()
        case .editProfile: EditProfileView()
        case .settings: SettingsView()
        case .blocked: BlockedUsersView()
        case .legal(let doc): LegalDocView(doc: doc)
        }
    }
}
