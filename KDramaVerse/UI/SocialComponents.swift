import SwiftUI

// MARK: - Stars

/// Read-only half-star rating (rating10: 1...10).
struct StarsView: View {
    let rating10: Int?
    var size: CGFloat = 12
    var body: some View {
        if let r = rating10, r > 0 {
            HStack(spacing: 1) {
                ForEach(0..<(r / 2), id: \.self) { _ in Image(systemName: "star.fill") }
                if r % 2 == 1 { Image(systemName: "star.leadinghalf.filled") }
            }
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(Theme.ochre)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Stars.label(r))
        }
    }
}

/// Tap or drag across five stars; half-star precision. Tapping the current value clears it.
struct StarPicker: View {
    @Binding var rating10: Int?
    var starSize: CGFloat = 36

    var body: some View {
        let width = starSize * 5 + 8 * 4
        HStack(spacing: 8) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: symbol(for: i))
                    .font(.system(size: starSize))
                    .foregroundStyle((rating10 ?? 0) >= i * 2 - 1 ? Theme.ochre : Theme.inkSoft.opacity(0.4))
            }
        }
        .frame(width: width)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in if abs(v.translation.width) >= 4 { set(x: v.location.x, width: width, tap: false) } }
                .onEnded { v in set(x: v.location.x, width: width, tap: abs(v.translation.width) < 4) }
        )
        .accessibilityElement()
        .accessibilityLabel("Rating")
        .accessibilityValue(Stars.label(rating10))
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: rating10 = min((rating10 ?? 0) + 1, 10)
            case .decrement: rating10 = (rating10 ?? 0) <= 1 ? nil : (rating10 ?? 0) - 1
            @unknown default: break
            }
        }
        .accessibilityIdentifier("starPicker")
    }

    private func symbol(for i: Int) -> String {
        let r = rating10 ?? 0
        if r >= i * 2 { return "star.fill" }
        if r == i * 2 - 1 { return "star.leadinghalf.filled" }
        return "star"
    }

    private func set(x: CGFloat, width: CGFloat, tap: Bool) {
        let clamped = min(max(x, 0), width - 0.1)
        let value = Int(clamped / width * 10) + 1
        if tap && value == rating10 { rating10 = nil } else { rating10 = value }
    }
}

struct HeartToggle: View {
    @Binding var liked: Bool
    var size: CGFloat = 30
    var body: some View {
        Button { liked.toggle() } label: {
            Image(systemName: liked ? "heart.fill" : "heart").font(.system(size: size)).foregroundStyle(liked ? Theme.signal : Theme.textMuted)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(liked ? "Liked" : "Like")
        .accessibilityIdentifier("likeToggle")
    }
}

// MARK: - Poster link

struct PosterLink: View {
    let snapshot: DramaSnapshot
    var width: CGFloat = 80
    var caption: Bool = false
    var rating: Int? = nil
    var body: some View {
        NavigationLink(value: Route.drama(snapshot.showId)) {
            VStack(alignment: .leading, spacing: 4) {
                PosterView(showId: snapshot.showId, title: snapshot.name, posterPath: snapshot.posterPath, width: width)
                if caption { Text(snapshot.name).font(Theme.reading(13)).foregroundStyle(Theme.text).lineLimit(1).frame(width: width, alignment: .leading) }
                if let rating { StarsView(rating10: rating, size: 9) }
            }
        }
        .buttonStyle(.plain)
    }
}

extension LogEntry {
    var snapshot: DramaSnapshot {
        DramaSnapshot(showId: showId, name: showName, posterPath: posterPath, genres: [], totalEpisodes: 0, runtimeMinutes: 60, year: nil)
    }
}

// MARK: - Review card

struct ReviewCard: View {
    @Environment(AppModel.self) private var model
    let entry: LogEntry
    var showPoster = true
    var onChange: () -> Void = {}
    @State private var reveal = false
    @State private var reporting = false

    var body: some View {
        NavigationLink(value: Route.review(entry.id)) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        AvatarView(profile: entry.author, size: 26)
                        UserNameLabel(profile: entry.author, font: .footnote.weight(.semibold))
                        StarsView(rating10: entry.rating, size: 11)
                        if entry.liked { Image(systemName: "heart.fill").font(.caption2).foregroundStyle(Theme.signal).accessibilityLabel("Liked") }
                        if entry.rewatch { Image(systemName: "arrow.triangle.2.circlepath").font(.caption2).foregroundStyle(Theme.textMuted).accessibilityLabel("Rewatch") }
                        Spacer(minLength: 0)
                    }
                    if showPoster {
                        HStack(spacing: 6) {
                            Text(entry.showName).font(Theme.display(19, relativeTo: .headline)).foregroundStyle(Theme.text).lineLimit(1)
                            if let s = entry.scopeLabel { Text(s).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent).monospacedDigit() }
                        }
                    } else if let s = entry.scopeLabel {
                        Text(s).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent).monospacedDigit()
                    }
                    if entry.containsSpoilers && !reveal && entry.userId != model.userID {
                        Button { reveal = true } label: {
                            Text("Contains spoilers. Tap to read.").font(.subheadline.weight(.medium)).foregroundStyle(Theme.accent)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(entry.review).font(Theme.reading(16)).foregroundStyle(Theme.text).lineSpacing(3).lineLimit(6).multilineTextAlignment(.leading)
                    }
                    HStack(spacing: 14) {
                        Label("\(entry.likeCount)", systemImage: entry.likedByMe ? "heart.fill" : "heart")
                            .foregroundStyle(entry.likedByMe ? Theme.signal : Theme.textMuted)
                        Label("\(entry.commentCount)", systemImage: "bubble.right").foregroundStyle(Theme.textMuted)
                        Spacer()
                        Text(entry.watchedOn.formatted(.dateTime.month(.abbreviated).day())).foregroundStyle(Theme.textDim)
                    }
                    .font(.caption.weight(.semibold))
                }
                if showPoster {
                    PosterView(showId: entry.showId, title: entry.showName, posterPath: entry.posterPath, width: 64)
                }
            }
            .padding(.vertical, 14)
            .overlay(alignment: .bottom) { Rule() }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reviewCard")
    }
}

// MARK: - List card

struct ListCard: View {
    let list: CustomList
    var showOwner = true
    var body: some View {
        NavigationLink(value: Route.list(list.id)) {
            VStack(alignment: .leading, spacing: 10) {
                PosterFan(snapshots: Array(list.items.prefix(5)))
                HStack(spacing: 6) {
                    Text(list.name).font(Theme.display(19, relativeTo: .headline)).foregroundStyle(Theme.text).lineLimit(1)
                    if list.ranked { Text("RANKED").font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(Theme.accent) }
                    if !list.isPublic { Image(systemName: "lock.fill").font(.caption).foregroundStyle(Theme.textDim).accessibilityLabel("Private") }
                }
                HStack(spacing: 10) {
                    if showOwner, let o = list.owner {
                        AvatarView(profile: o, size: 18)
                        UserNameLabel(profile: o, font: .caption.weight(.semibold))
                    }
                    Text("\(list.entries.count) drama\(list.entries.count == 1 ? "" : "s")").font(.caption).foregroundStyle(Theme.textDim)
                    Spacer()
                    Label("\(list.likeCount)", systemImage: list.likedByMe ? "heart.fill" : "heart").font(.caption.weight(.semibold))
                        .foregroundStyle(list.likedByMe ? Theme.signal : Theme.textMuted)
                    Label("\(list.commentCount)", systemImage: "bubble.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim)
                }
                if !list.description.isEmpty {
                    Text(list.description).font(.caption).foregroundStyle(Theme.textDim).lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            .padding(.vertical, 14)
            .overlay(alignment: .bottom) { Rule() }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("listCard")
    }
}

/// Overlapping posters, like a fanned stack.
struct PosterFan: View {
    let snapshots: [DramaSnapshot]
    var width: CGFloat = 62
    var body: some View {
        HStack(spacing: -width * 0.38) {
            ForEach(Array(snapshots.enumerated()), id: \.offset) { i, s in
                PosterView(showId: s.showId, title: s.name, posterPath: s.posterPath, width: width)
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.canvas, lineWidth: 2))
                    .zIndex(Double(snapshots.count - i))
            }
            if snapshots.isEmpty {
                RoundedRectangle(cornerRadius: 3).fill(Theme.surface2).frame(width: width, height: width * 1.5)
                    .overlay(Image(systemName: "rectangle.stack").foregroundStyle(Theme.textDim))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Histogram

struct RatingHistogramView: View {
    let histogram: RatingHistogram
    var body: some View {
        let maxCount = max(histogram.counts.max() ?? 0, 1)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(histogram.average.map { String(format: "%.1f", $0) } ?? "–").font(Theme.display(44, relativeTo: .largeTitle)).foregroundStyle(Theme.text).monospacedDigit()
                    Text("\(histogram.total) rating\(histogram.total == 1 ? "" : "s")").font(.caption).foregroundStyle(Theme.textMuted)
                }
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<10, id: \.self) { i in
                        Rectangle()
                            .fill(i % 2 == 1 ? Theme.ochre : Theme.sage)
                            .frame(height: max(2, CGFloat(histogram.counts[i]) / CGFloat(maxCount) * 52))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 52, alignment: .bottom)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 1).offset(y: 3) }
            }
            HStack {
                Text("\(histogram.watched) watched").monospacedDigit()
                Text("\(histogram.likes) likes").monospacedDigit()
                Spacer()
                Text("½ → 5 stars")
            }
            .font(.caption).foregroundStyle(Theme.textMuted)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ratings: average \(histogram.average.map { String(format: "%.1f", $0) } ?? "none") from \(histogram.total) members, \(histogram.likes) likes")
        .accessibilityIdentifier("ratingHistogram")
    }
}

// MARK: - Activity

struct ActivityRow: View {
    let item: ActivityItem
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            NavigationLink(value: Route.user(item.actorId)) { AvatarView(profile: item.actor, size: 34) }.buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 4) {
                sentence.font(.system(size: 15)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    StarsView(rating10: item.rating, size: 10)
                    Text(item.createdAt.relative).font(.caption2).foregroundStyle(Theme.textDim)
                }
            }
            Spacer(minLength: 0)
            if let id = item.showId, let name = item.showName {
                PosterView(showId: id, title: name, posterPath: item.posterPath, width: 40)
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rule() }
        .contentShape(Rectangle())
    }

    private var actorText: Text { Text(item.actor?.username ?? "someone").bold() }
    private var titleText: Text { Text(item.showName ?? item.targetTitle ?? "").bold().foregroundColor(Theme.accent) }
    private var subjectText: Text { Text(item.subject?.username ?? "a member").bold() }

    private var extraText: Text { Text(verbatim: item.targetTitle.map { " (\($0))" } ?? "") }
    private var targetText: Text { Text(verbatim: item.targetTitle ?? "").bold().foregroundColor(Theme.accent) }

    private var sentence: Text {
        switch item.kind {
        case .logged: return Text("\(actorText) watched \(titleText)\(extraText)")
        case .reviewed: return Text("\(actorText) reviewed \(titleText)\(extraText)")
        case .likedLog: return Text("\(actorText) liked \(subjectText)'s review of \(titleText)")
        case .likedList: return Text("\(actorText) liked \(subjectText)'s list \(targetText)")
        case .createdList: return Text("\(actorText) created the list \(targetText)")
        case .followed: return Text("\(actorText) followed \(subjectText)")
        case .commented: return Text("\(actorText) commented on \(subjectText)'s \(targetText)")
        case .likedShow: return Text("\(actorText) liked \(titleText)")
        }
    }

    var route: Route? {
        switch item.kind {
        case .logged, .reviewed, .likedLog: item.targetId.map(Route.review)
        case .likedList, .createdList: item.targetId.map(Route.list)
        case .followed: .user(item.subjectUserId ?? item.actorId)
        case .commented: nil
        case .likedShow: item.showId.map(Route.drama)
        }
    }
}

// MARK: - Members

struct MemberRow: View {
    @Environment(AppModel.self) private var model
    let profile: PublicProfile
    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: Route.user(profile.id)) {
                HStack(spacing: 12) {
                    AvatarView(profile: profile, size: 40)
                    UserNameLabel(profile: profile)
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            if profile.id != model.userID { FollowButton(userId: profile.id, compact: true) }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rule() }
    }
}

struct FollowButton: View {
    @Environment(AppModel.self) private var model
    let userId: UUID
    var compact = false
    var body: some View {
        let following = model.followingIDs.contains(userId)
        Button { model.setFollowing(userId, !following) } label: {
            Text(following ? "Following" : "Follow")
                .font(.system(size: compact ? 13 : 15, weight: .semibold))
                .foregroundStyle(following ? Theme.text : Theme.onAccent)
                .padding(.horizontal, compact ? 12 : 22).padding(.vertical, compact ? 6 : 9)
                .background(following ? Color.clear : Theme.accent, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(following ? Theme.border : Theme.accent, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("followButton")
    }
}

struct SegmentBar<T: Hashable & Identifiable>: View {
    let items: [T]
    @Binding var selection: T
    let title: (T) -> String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                ForEach(items) { item in
                    Button { selection = item } label: {
                        VStack(spacing: 7) {
                            Text(title(item)).font(.system(size: 15, weight: selection == item ? .semibold : .regular))
                                .foregroundStyle(selection == item ? Theme.text : Theme.textMuted)
                            Rectangle().fill(selection == item ? Theme.accent : .clear).frame(height: 2)
                        }
                        .fixedSize()
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == item ? .isSelected : [])
                    .accessibilityIdentifier("segment_\(title(item))")
                }
            }
            .padding(.horizontal, 16)
        }
        .overlay(alignment: .bottom) { Rule() }
    }
}
