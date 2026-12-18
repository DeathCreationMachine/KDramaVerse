import SwiftUI

/// Community tab with segmented journal layout:
/// Boards (with category filter chips + threads), Activity (friends/you/incoming), and Members.
struct CommunityHubView: View {
    @Environment(AppModel.self) private var model
    @State private var boards: [Board] = []
    @State private var threads: [ForumThread] = []
    @State private var selectedBoardId: String? = nil
    @State private var members: [PublicProfile] = []
    @State private var memberQuery = ""
    @State private var composing = false

    private var filteredThreads: [ForumThread] {
        guard let selectedBoardId else { return threads }
        return threads.filter { $0.boardId == selectedBoardId }
    }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            Picker("Section", selection: $model.communitySegment) {
                Text("Boards").tag(0)
                Text("Activity").tag(1)
                Text("Members").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, Theme.Space.s)

            if model.communitySegment == 0 {
                boardsContent
                    .accessibilityIdentifier("communityScreen")
            } else if model.communitySegment == 1 {
                ActivityView()
            } else {
                membersContent
            }
        }
        .screenBackground()
        .navigationTitle("Community")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { composing = true } label: {
                    Image(systemName: "square.and.pencil")
                }
                .accessibilityLabel("Start a thread")
            }
        }
        .sheet(isPresented: $composing) {
            ThreadComposer(boardId: selectedBoardId ?? "general", showId: nil, showName: nil) {
                Task { await loadBoards() }
            }
        }
        .task { await loadBoards() }
        .task(id: memberQuery) { await loadMembers() }
    }

    private var boardsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.s) {
                        Button("All boards") { selectedBoardId = nil }
                            .buttonStyle(ChipStyle(selected: selectedBoardId == nil))
                        ForEach(boards) { board in
                            Button(board.title) {
                                selectedBoardId = (selectedBoardId == board.id) ? nil : board.id
                            }
                            .buttonStyle(ChipStyle(selected: selectedBoardId == board.id))
                        }
                    }
                }
                if filteredThreads.isEmpty {
                    EmptyState(symbol: "bubble.left.and.bubble.right", title: "Quiet board",
                               message: "No threads here yet. Start the first one with the pencil button.")
                }
                ForEach(filteredThreads) { t in
                    NavigationLink(value: Route.thread(t)) {
                        ThreadRow(thread: t, showBoard: true)
                    }
                    .buttonStyle(.plain)
                }
                Text("Be kind. Mark spoilers. Report anything that breaks the Community Guidelines.")
                    .font(Theme.caption).foregroundStyle(Theme.inkSoft).frame(maxWidth: .infinity)
                BannerSlot().frame(maxWidth: .infinity)
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.bottom, Theme.Space.xl)
        }
        .refreshable { await loadBoards() }
    }

    private var membersContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                TextField("Find members by username", text: $memberQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.medium))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.medium).strokeBorder(Theme.hairline, lineWidth: 1))
                    .padding(.bottom, Theme.Space.s)

                SectionHeader(title: memberQuery.isEmpty ? "Members to follow" : "Matching members")
                if members.isEmpty {
                    EmptyState(symbol: "person.2", title: "No members found",
                               message: "Search by username to find other K-drama fans to follow.")
                }
                ForEach(members) { m in
                    MemberRow(profile: m)
                    Hairline()
                }
                BannerSlot().frame(maxWidth: .infinity)
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.bottom, Theme.Space.xl)
        }
    }

    private func loadBoards() async {
        boards = (try? await model.backend.boards()) ?? []
        threads = (try? await model.backend.threads(boardId: nil, showId: nil)) ?? []
    }

    private func loadMembers() async {
        let q = memberQuery.trimmingCharacters(in: .whitespaces)
        members = (try? await model.backend.searchMembers(q.isEmpty ? "a" : q)) ?? []
    }
}

struct CommunityView: View {
    @Environment(AppModel.self) private var model
    @State private var boards: [Board] = []
    @State private var latest: [ForumThread] = []
    @State private var composing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(spacing: 0) {
                    ForEach(boards) { b in
                        NavigationLink(value: Route.board(b)) {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(b.title).font(Theme.display(20, relativeTo: .headline)).foregroundStyle(Theme.text).lineLimit(1)
                                    Text(b.subtitle).font(.system(size: 13)).foregroundStyle(Theme.textMuted).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                Text("→").foregroundStyle(Theme.accent)
                            }
                            .padding(.vertical, 12)
                            .overlay(alignment: .bottom) { Rule() }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .overlay(alignment: .top) { Rule() }
                SectionHeader(title: "Latest threads")
                if latest.isEmpty { EmptyState(symbol: "bubble.left.and.bubble.right", title: "It's quiet here", message: "Start the first thread!") }
                ForEach(latest) { t in
                    NavigationLink(value: Route.thread(t)) { ThreadRow(thread: t, showBoard: true) }.buttonStyle(.plain)
                }
                Text("Be kind. Mark spoilers. Report anything that breaks the Community Guidelines.")
                    .font(.caption).foregroundStyle(Theme.textDim).frame(maxWidth: .infinity)
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Community")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { composing = true } label: { Image(systemName: "square.and.pencil") }
                    .accessibilityLabel("New thread")
            }
        }
        .sheet(isPresented: $composing) { ThreadComposer(boardId: "general", showId: nil, showName: nil) { Task { await load() } } }
        .task { await load() }
        .refreshable { await load() }
        .accessibilityIdentifier("communityScreen")
    }

    private func load() async {
        boards = (try? await model.backend.boards()) ?? []
        latest = (try? await model.backend.threads(boardId: nil, showId: nil)) ?? []
    }
}

struct ThreadRow: View {
    let thread: ForumThread
    var showBoard: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                AvatarView(profile: thread.author, size: 26)
                UserNameLabel(profile: thread.author, font: .caption.weight(.semibold))
                Text("· \(thread.createdAt.relative)").font(.caption).foregroundStyle(Theme.textDim)
                Spacer()
                if let show = thread.showName {
                    Text(show).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accent).lineLimit(1)
                } else if showBoard {
                    Text(thread.boardId.capitalized).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.textMuted)
                }
            }
            Text(thread.title).font(Theme.display(19, relativeTo: .headline)).foregroundStyle(Theme.text).lineLimit(2)
            Text(thread.body).font(Theme.reading(15)).foregroundStyle(Theme.textMuted).lineLimit(2)
            HStack(spacing: 16) {
                Label("\(thread.likeCount)", systemImage: thread.likedByMe ? "heart.fill" : "heart")
                Label("\(thread.replyCount)", systemImage: "bubble.right")
            }
            .font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim)
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rule() }
    }
}

struct BoardView: View {
    @Environment(AppModel.self) private var model
    let board: Board
    var showId: Int? = nil
    var showName: String? = nil
    @State private var threads: [ForumThread] = []
    @State private var composing = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if threads.isEmpty { EmptyState(symbol: board.symbol, title: "No threads yet", message: "Start the first conversation.") }
                ForEach(threads) { t in
                    NavigationLink(value: Route.thread(t)) { ThreadRow(thread: t, showBoard: false) }.buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle(board.title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { composing = true } label: { Image(systemName: "square.and.pencil") }.accessibilityLabel("New thread")
            }
        }
        .sheet(isPresented: $composing) {
            ThreadComposer(boardId: showId != nil ? "drama" : board.id, showId: showId, showName: showName) { Task { await load() } }
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        threads = (try? await model.backend.threads(boardId: showId == nil ? board.id : nil, showId: showId)) ?? []
    }
}

struct ThreadView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var thread: ForumThread
    @State private var posts: [Post] = []
    @State private var replyText = ""
    @State private var replyingTo: Post?
    @State private var reportTarget: ReportItem?
    @State private var showTerms = false
    @State private var sending = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        NavigationLink(value: Route.user(thread.authorId)) {
                            HStack(spacing: 10) {
                                AvatarView(profile: thread.author, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    UserNameLabel(profile: thread.author)
                                    Text(thread.createdAt.relative).font(.caption).foregroundStyle(Theme.textDim)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        ContentMenu(target: .thread, id: thread.id, authorId: thread.authorId, onChange: { dismiss() },
                                    reporting: Binding(get: { reportTarget != nil }, set: { if $0 { reportTarget = ReportItem(target: .thread, id: thread.id) } else { reportTarget = nil } }))
                    }
                    if let show = thread.showName, let id = thread.showId {
                        NavigationLink(value: Route.drama(id)) {
                            Label(show, systemImage: "film").font(.caption.weight(.bold)).foregroundStyle(Theme.roseSoft)
                        }
                    }
                    Text(thread.title).font(Theme.title(22)).foregroundStyle(Theme.text)
                    Text(thread.body).font(.body).foregroundStyle(Theme.text.opacity(0.92))
                    HStack(spacing: 18) {
                        LikeButton(liked: thread.likedByMe, count: thread.likeCount) { liked in
                            thread.likedByMe = liked; thread.likeCount += liked ? 1 : -1
                            model.run { try await model.backend.setLike(target: .thread, id: thread.id, liked: liked) }
                        }
                        Label("\(posts.count) replies", systemImage: "bubble.right").font(.subheadline).foregroundStyle(Theme.textDim)
                    }
                }
                .padding(16).card()

                ForEach(posts) { p in
                    PostRow(post: p, replyTo: posts.first { $0.id == p.parentPostId }, onReply: { replyingTo = p; focused = true },
                            onLike: { liked in toggleLike(p, liked) }, onReport: { reportTarget = ReportItem(target: .post, id: p.id) },
                            onChange: { Task { await load() } })
                }
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom) { composer }
        .screenBackground()
        .navigationTitle("Thread")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $reportTarget) { item in ReportSheet(target: item.target, id: item.id) }
        .sheet(isPresented: $showTerms) { TermsAgreementView { Task { await send() } } }
        .accessibilityIdentifier("threadScreen")
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let error { ErrorBanner(message: error) }
            if let replyingTo {
                HStack {
                    Text("Replying to \(replyingTo.author?.username ?? "post")").font(.caption).foregroundStyle(Theme.textDim)
                    Button { self.replyingTo = nil } label: { Image(systemName: "xmark.circle.fill") }.foregroundStyle(Theme.textDim)
                }
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField(model.signedIn ? "Write a reply…" : "Sign in to reply", text: $replyText, axis: .vertical)
                    .lineLimit(1...5)
                    .focused($focused)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Theme.surface1, in: RoundedRectangle(cornerRadius: 6, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                    .disabled(!model.signedIn)
                    .onTapGesture { _ = model.requireSignIn() }
                Button { Task { await send() } } label: {
                    Text("Post").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accent).padding(.vertical, 10)
                }
                .disabled(replyText.trimmingCharacters(in: .whitespaces).isEmpty || sending)
                .accessibilityLabel("Send reply")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Theme.canvas).overlay(alignment: .top) { Rule() }
    }

    private func toggleLike(_ p: Post, _ liked: Bool) {
        guard model.requireSignIn(), let i = posts.firstIndex(where: { $0.id == p.id }) else { return }
        posts[i].likedByMe = liked
        posts[i].likeCount += liked ? 1 : -1
        model.run { try await model.backend.setLike(target: .post, id: p.id, liked: liked) }
    }

    private func send() async {
        guard model.requireSignIn() else { return }
        error = nil
        if ProfanityFilter.shared.containsProfanity(replyText) { error = BackendError.profanity.localizedDescription; return }
        if !model.acceptedTerms {
            model.acceptedTerms = (try? await model.backend.hasAcceptedTerms(version: Legal.termsVersion)) ?? false
            if !model.acceptedTerms { showTerms = true; return }
        }
        sending = true; defer { sending = false }
        do {
            let p = try await model.backend.reply(threadId: thread.id, parentPostId: replyingTo?.id, body: replyText)
            posts.append(p)
            replyText = ""; replyingTo = nil; focused = false
        } catch { self.error = error.localizedDescription }
    }

    private func load() async {
        posts = (try? await model.backend.posts(threadId: thread.id)) ?? []
    }
}

struct ReportItem: Identifiable { var target: ReportTarget; var id: UUID }

struct PostRow: View {
    let post: Post
    var replyTo: Post?
    var onReply: () -> Void
    var onLike: (Bool) -> Void
    var onReport: () -> Void
    var onChange: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                NavigationLink(value: Route.user(post.authorId)) {
                    HStack(spacing: 8) {
                        AvatarView(profile: post.author, size: 30)
                        UserNameLabel(profile: post.author)
                    }
                }
                .buttonStyle(.plain)
                Text(post.createdAt.relative).font(.caption).foregroundStyle(Theme.textDim)
                Spacer()
                ContentMenu(target: .post, id: post.id, authorId: post.authorId, onChange: onChange,
                            reporting: Binding(get: { false }, set: { if $0 { onReport() } }))
            }
            if let replyTo {
                Text("↪︎ \(replyTo.author?.username ?? "reply"): \(replyTo.body)").font(.caption).foregroundStyle(Theme.textDim).lineLimit(1)
                    .padding(6).background(Theme.elevated.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
            }
            Text(post.body).font(Theme.reading(16)).foregroundStyle(Theme.text).lineSpacing(2)
            HStack(spacing: 18) {
                LikeButton(liked: post.likedByMe, count: post.likeCount, action: onLike)
                Button("Reply", action: onReply).font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim)
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Rule() }
    }
}

struct LikeButton: View {
    let liked: Bool
    let count: Int
    var action: (Bool) -> Void
    var body: some View {
        Button { action(!liked) } label: {
            Label("\(count)", systemImage: liked ? "heart.fill" : "heart")
                .font(.subheadline.weight(.semibold)).foregroundStyle(liked ? Theme.rose : Theme.textDim)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(liked ? "Unlike" : "Like")
    }
}

/// "…" menu on community content: report, block author, delete own (Guideline 1.2).
struct ContentMenu: View {
    @Environment(AppModel.self) private var model
    let target: ReportTarget
    let id: UUID
    let authorId: UUID
    var onChange: () -> Void
    @Binding var reporting: Bool
    @State private var confirmBlock = false

    var body: some View {
        Menu {
            if authorId == model.userID {
                Button(role: .destructive) {
                    model.run { try await model.backend.deleteOwn(target: target, id: id); onChange() }
                } label: { Label("Delete", systemImage: "trash") }
            } else {
                Button { if model.requireSignIn() { reporting = true } } label: { Label("Report", systemImage: "flag") }
                Button(role: .destructive) { if model.requireSignIn() { confirmBlock = true } } label: { Label("Block User", systemImage: "hand.raised") }
            }
        } label: {
            Image(systemName: "ellipsis").font(.headline).foregroundStyle(Theme.textDim).frame(width: 32, height: 32).contentShape(Rectangle())
        }
        .accessibilityLabel("More actions")
        .confirmationDialog("Block this user?", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Block", role: .destructive) { model.run { try await model.backend.block(userId: authorId); onChange() } }
        } message: {
            Text("You won't see their threads, replies or reviews. You can unblock them in Settings.")
        }
    }
}

struct ReportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let target: ReportTarget
    let id: UUID
    @State private var reason: ReportReason = .spam
    @State private var note = ""
    @State private var sent = false

    var body: some View {
        NavigationStack {
            Form {
                if sent {
                    Section {
                        Label("Thanks — our moderators will review this within 24 hours.", systemImage: "checkmark.shield.fill")
                            .foregroundStyle(Theme.gold)
                    }
                    .listRowBackground(Theme.card)
                } else {
                    Section("Why are you reporting this?") {
                        Picker("Reason", selection: $reason) {
                            ForEach(ReportReason.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.inline).labelsHidden()
                    }
                    .listRowBackground(Theme.card)
                    Section("Details (optional)") { TextField("Add context", text: $note, axis: .vertical) }
                        .listRowBackground(Theme.card)
                }
            }
            .screenBackground()
            .navigationTitle("Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(sent ? "Done" : "Cancel") { dismiss() } }
                if !sent {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Submit") {
                            model.run {
                                try await model.backend.report(target: target, id: id, reason: reason, note: note.isEmpty ? nil : note)
                                sent = true
                            }
                        }
                        .bold()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ThreadComposer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let boardId: String
    let showId: Int?
    let showName: String?
    var onPosted: () -> Void
    @State private var board = "general"
    @State private var boards: [Board] = []
    @State private var title = ""
    @State private var text = ""
    @State private var error: String?
    @State private var showTerms = false

    var body: some View {
        NavigationStack {
            Form {
                if let showName {
                    Section { Label(showName, systemImage: "film").foregroundStyle(Theme.roseSoft) }.listRowBackground(Theme.card)
                } else {
                    Section("Board") {
                        Picker("Board", selection: $board) { ForEach(boards.filter { $0.id != "drama" }) { Text($0.title).tag($0.id) } }
                    }
                    .listRowBackground(Theme.card)
                }
                Section("Thread") {
                    TextField("Title", text: $title)
                    TextField("Say something…", text: $text, axis: .vertical).lineLimit(5...12)
                }
                .listRowBackground(Theme.card)
                if let error { Section { ErrorBanner(message: error) }.listRowBackground(Color.clear) }
                Section {
                    Text("Posts must follow the Community Guidelines. Mark spoilers in the title.").font(.caption).foregroundStyle(Theme.textDim)
                }
                .listRowBackground(Color.clear)
            }
            .screenBackground()
            .navigationTitle("New Thread")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Post") { Task { await post() } }.bold() }
            }
            .task {
                board = boardId
                boards = (try? await model.backend.boards()) ?? []
                if !model.signedIn { dismiss(); model.showAuth = true }
            }
            .sheet(isPresented: $showTerms) { TermsAgreementView { Task { await post() } } }
        }
    }

    private func post() async {
        error = nil
        if ProfanityFilter.shared.containsProfanity(title + " " + text) { error = BackendError.profanity.localizedDescription; return }
        if !model.acceptedTerms {
            model.acceptedTerms = (try? await model.backend.hasAcceptedTerms(version: Legal.termsVersion)) ?? false
            if !model.acceptedTerms { showTerms = true; return }
        }
        do {
            _ = try await model.backend.createThread(boardId: showId != nil ? "drama" : board, showId: showId, showName: showName, title: title, body: text)
            onPosted()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

/// Users must agree to the Terms (EULA) — no tolerance for objectionable content or abusive users — before posting.
struct TermsAgreementView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var onAccepted: () -> Void
    @State private var agreed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: "hand.raised.fill").font(.largeTitle).foregroundStyle(Theme.rose)
                    Text("Community Terms").font(Theme.title(26)).foregroundStyle(Theme.text)
                    Text("Before you post, please agree to the KDramaVerse Terms of Use (EULA). In short:").foregroundStyle(Theme.textDim)
                    ForEach([
                        "There is zero tolerance for objectionable content or abusive users.",
                        "No harassment, hate speech, sexual content, threats or spam.",
                        "Mark spoilers. Don't share links to pirated video.",
                        "Anyone can report posts or block users. We review reports within 24 hours and remove offending content and users.",
                    ], id: \.self) { line in
                        Label(line, systemImage: "checkmark.circle.fill").foregroundStyle(Theme.text).font(.subheadline)
                    }
                    NavigationLink("Read the full Terms of Use") { LegalDocView(doc: .terms) }.foregroundStyle(Theme.roseSoft)
                    Toggle("I agree to the Terms of Use and Community Guidelines", isOn: $agreed).tint(Theme.rose)
                        .accessibilityIdentifier("agreeToggle")
                    Button("Agree & Continue") {
                        model.run {
                            try await model.backend.acceptTerms(version: Legal.termsVersion)
                            model.acceptedTerms = true
                            dismiss()
                            onAccepted()
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!agreed).opacity(agreed ? 1 : 0.5)
                }
                .padding(20)
            }
            .screenBackground()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
