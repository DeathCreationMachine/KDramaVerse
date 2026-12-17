import SwiftUI

/// A single diary entry / review with likes, comments, share card and moderation actions.
struct ReviewDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let logId: UUID
    @State private var entry: LogEntry?
    @State private var loaded = false
    @State private var reveal = false
    @State private var reporting = false

    var body: some View {
        ScrollView {
            if let e = entry {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            NavigationLink(value: Route.user(e.userId)) {
                                HStack(spacing: 8) {
                                    AvatarView(profile: e.author, size: 30)
                                    Text("Review by").font(.subheadline).foregroundStyle(Theme.textDim)
                                    UserNameLabel(profile: e.author)
                                }
                            }
                            .buttonStyle(.plain)
                            NavigationLink(value: Route.drama(e.showId)) {
                                Text(e.showName).font(Theme.title(26)).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                            }
                            .buttonStyle(.plain)
                            if let s = e.scopeLabel { Text(s).font(.subheadline.weight(.bold)).foregroundStyle(Theme.roseSoft) }
                            HStack(spacing: 10) {
                                StarsView(rating10: e.rating, size: 16)
                                if e.liked { Image(systemName: "heart.fill").foregroundStyle(Theme.rose).accessibilityLabel("Liked") }
                                if e.rewatch { Label("Rewatch", systemImage: "arrow.triangle.2.circlepath").font(.caption).foregroundStyle(Theme.lavender) }
                            }
                            Text("Watched \(e.watchedOn.formatted(.dateTime.month(.wide).day().year()))").font(.caption).foregroundStyle(Theme.textDim)
                        }
                        Spacer(minLength: 0)
                        PosterLink(snapshot: e.snapshot, width: 92)
                    }
                    if e.hasReview {
                        if e.containsSpoilers && !reveal && e.userId != model.userID {
                            Button { reveal = true } label: {
                                Label("This review contains spoilers. Tap to read.", systemImage: "eye.slash").foregroundStyle(Theme.roseSoft)
                            }
                        } else {
                            Text(e.review).font(.body).foregroundStyle(Theme.text.opacity(0.95)).textSelection(.enabled)
                        }
                    }
                    if !e.tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(e.tags, id: \.self) { t in
                                    Text(t).font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim)
                                        .padding(.horizontal, 10).padding(.vertical, 5).overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                                }
                            }
                        }
                    }
                    HStack(spacing: 18) {
                        LikeButton(liked: e.likedByMe, count: e.likeCount) { liked in
                            guard model.requireSignIn(), e.userId != model.userID else { return }
                            entry?.likedByMe = liked; entry?.likeCount += liked ? 1 : -1
                            model.run { try await model.backend.setLike(target: .log, id: e.id, liked: liked) }
                        }
                        .disabled(e.userId == model.userID)
                        Spacer()
                        if e.userId == model.userID {
                            Button { model.openLog(e.snapshot, existing: e) } label: { Label("Edit", systemImage: "pencil") }
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.roseSoft)
                        }
                    }
                    Divider().overlay(Theme.stroke)
                    CommentsSection(target: .log, targetId: e.id, ownerId: e.userId) { n in entry?.commentCount = n }
                }
                .padding(16)
            } else if loaded {
                EmptyState(symbol: "text.badge.xmark", title: "Review unavailable", message: "It may have been deleted or hidden.").padding(.top, 80)
            } else { ProgressView().frame(maxWidth: .infinity).padding(80) }
        }
        .screenBackground()
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let e = entry {
                ToolbarItem(placement: .primaryAction) { ShareCardButton(content: .entry(e, author: e.author), title: e.showName) }
                if e.userId != model.userID {
                    ToolbarItem(placement: .primaryAction) {
                        ContentMenu(target: .log, id: e.id, authorId: e.userId, onChange: { dismiss() }, reporting: $reporting)
                    }
                }
            }
        }
        .sheet(isPresented: $reporting) { ReportSheet(target: .log, id: logId) }
        .task(id: model.revision) { entry = try? await model.backend.log(id: logId); loaded = true }
        .accessibilityIdentifier("reviewScreen")
    }
}

/// Comments under a review or list, with a composer, report/block and owner deletion.
struct CommentsSection: View {
    @Environment(AppModel.self) private var model
    let target: CommentTarget
    let targetId: UUID
    let ownerId: UUID
    var onCount: (Int) -> Void = { _ in }
    @State private var comments: [Comment] = []
    @State private var text = ""
    @State private var error: String?
    @State private var showTerms = false
    @State private var reportItem: ReportItem?
    @State private var sending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(comments.count) comment\(comments.count == 1 ? "" : "s")").font(.headline).foregroundStyle(Theme.text)
            ForEach(comments) { c in
                HStack(alignment: .top, spacing: 10) {
                    NavigationLink(value: Route.user(c.authorId)) { AvatarView(profile: c.author, size: 30) }.buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            UserNameLabel(profile: c.author, font: .caption.weight(.bold))
                            Text(c.createdAt.relative).font(.caption2).foregroundStyle(Theme.textDim)
                        }
                        Text(c.body).font(.subheadline).foregroundStyle(Theme.text.opacity(0.92))
                    }
                    Spacer(minLength: 0)
                    Menu {
                        if c.authorId == model.userID || ownerId == model.userID {
                            Button(role: .destructive) {
                                model.run { try await model.backend.deleteOwn(target: .comment, id: c.id); await load() }
                            } label: { Label("Delete", systemImage: "trash") }
                        }
                        if c.authorId != model.userID {
                            Button { if model.requireSignIn() { reportItem = ReportItem(target: .comment, id: c.id) } } label: { Label("Report", systemImage: "flag") }
                            Button(role: .destructive) {
                                guard model.requireSignIn() else { return }
                                model.run { try await model.backend.block(userId: c.authorId); await load() }
                            } label: { Label("Block User", systemImage: "hand.raised") }
                        }
                    } label: {
                        Image(systemName: "ellipsis").foregroundStyle(Theme.textDim).frame(width: 28, height: 28).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Comment actions")
                }
                .padding(.vertical, 10).overlay(alignment: .bottom) { Rule() }
            }
            if let error { ErrorBanner(message: error) }
            HStack(alignment: .bottom, spacing: 10) {
                TextField(model.signedIn ? "Add a comment…" : "Sign in to comment", text: $text, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Theme.surface1, in: RoundedRectangle(cornerRadius: 6, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                    .disabled(!model.signedIn)
                    .onTapGesture { _ = model.requireSignIn() }
                    .accessibilityIdentifier("commentField")
                Button { Task { await send() } } label: {
                    Text("Post").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accent).padding(.vertical, 10)
                }
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || sending)
                .accessibilityLabel("Post comment")
            }
        }
        .task { await load() }
        .sheet(item: $reportItem) { ReportSheet(target: $0.target, id: $0.id) }
        .sheet(isPresented: $showTerms) { TermsAgreementView { Task { await send() } } }
    }

    private func load() async {
        comments = (try? await model.backend.comments(target: target, id: targetId)) ?? []
        onCount(comments.count)
    }

    private func send() async {
        guard model.requireSignIn() else { return }
        error = nil
        if ProfanityFilter.shared.containsProfanity(text) { error = BackendError.profanity.localizedDescription; return }
        if !model.acceptedTerms {
            model.acceptedTerms = (try? await model.backend.hasAcceptedTerms(version: Legal.termsVersion)) ?? false
            if !model.acceptedTerms { showTerms = true; return }
        }
        sending = true; defer { sending = false }
        do {
            let c = try await model.backend.addComment(target: target, id: targetId, body: text)
            comments.append(c)
            onCount(comments.count)
            text = ""
        } catch { self.error = error.localizedDescription }
    }
}

/// All reviews of one drama: Popular / Friends / Recent.
struct ShowReviewsView: View {
    enum Sort: String, CaseIterable, Identifiable { case popular, friends, recent; var id: String { rawValue } }
    @Environment(AppModel.self) private var model
    let showId: Int
    let showName: String
    @State private var sort: Sort = .popular
    @State private var reviews: [LogEntry] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Sort", selection: $sort) { ForEach(Sort.allCases) { Text($0.rawValue.capitalized).tag($0) } }.pickerStyle(.segmented)
                if reviews.isEmpty { EmptyState(symbol: "text.quote", title: "No reviews yet", message: "Be the first to review \(showName).") }
                ForEach(reviews) { ReviewCard(entry: $0, showPoster: false) }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Reviews of \(showName)")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: sort) {
            switch sort {
            case .popular: reviews = (try? await model.backend.popularReviews(showId: showId)) ?? []
            case .friends: reviews = ((try? await model.backend.friendsReviews(showId: showId)) ?? []).filter(\.hasReview)
            case .recent: reviews = ((try? await model.backend.popularReviews(showId: showId)) ?? []).sorted { $0.createdAt > $1.createdAt }
            }
        }
    }
}
