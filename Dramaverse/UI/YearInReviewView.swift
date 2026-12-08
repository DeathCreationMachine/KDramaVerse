import Charts
import SwiftUI

/// Plus: an extended look back at the year from the diary.
struct YearInReviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = model.stats
        ScrollView {
            VStack(spacing: 16) {
                hero(s)
                Group {
                    highlights(s)
                    byMonth(s)
                    topRated(s)
                    tagsAndDays(s)
                }
                .blur(radius: model.isPlus ? 0 : 8)
                .allowsHitTesting(model.isPlus)
                .overlay { if !model.isPlus { lock } }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Year in Review")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("yearInReviewScreen")
    }

    private func hero(_ s: WatchStats) -> some View {
        VStack(spacing: 8) {
            Text(String(s.year)).font(.system(size: 64, weight: .heavy, design: .serif)).foregroundStyle(Theme.plusGradient)
            Text("Your year in K-dramas").font(Theme.title(22)).foregroundStyle(Theme.text)
            HStack(spacing: 0) {
                heroStat("\(s.yearDramas)", "dramas")
                heroStat("\(s.yearLogs)", "diary entries")
                heroStat(String(format: "%.0f", Double(s.yearMinutes) / 60), "hours")
            }
            .padding(.top, 6)
        }
        .padding(.vertical, 22).frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Theme.rose.opacity(0.4), Theme.lavender.opacity(0.25), Theme.card], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func heroStat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(Theme.title(28)).foregroundStyle(Theme.text)
            Text(l).font(.caption).foregroundStyle(Theme.textDim)
        }
        .frame(maxWidth: .infinity)
    }

    private func highlights(_ s: WatchStats) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            fact("text.quote", "\(s.yearReviews)", "reviews written")
            fact("heart.fill", "\(s.yearLikes)", "dramas & episodes liked")
            fact("arrow.triangle.2.circlepath", "\(s.yearRewatches)", "rewatches")
            fact("flame.fill", "\(s.longestStreak) day\(s.longestStreak == 1 ? "" : "s")", "longest streak")
            fact("star.fill", s.yearAverage.map { String(format: "%.1f★", $0) } ?? "–", "average rating")
            fact("calendar", s.busiestWeekday ?? "–", "favorite day to watch")
        }
    }

    private func fact(_ symbol: String, _ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).foregroundStyle(Theme.roseSoft)
            Text(v).font(Theme.title(22)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
            Text(l).font(.caption).foregroundStyle(Theme.textDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).card()
    }

    private func byMonth(_ s: WatchStats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Diary by month").font(Theme.title(20)).foregroundStyle(Theme.text)
            Chart(s.diaryMonths.map { m in MonthBucket(month: m.month, episodes: m.episodes + s.months[m.month - 1].episodes, minutes: 0) }) { m in
                BarMark(x: .value("Month", m.label), y: .value("Entries", m.episodes))
                    .foregroundStyle(Theme.roseGradient).cornerRadius(4)
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine().foregroundStyle(Theme.stroke); AxisValueLabel().foregroundStyle(Theme.textDim) } }
            .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.textDim) } }
            .frame(height: 160)
            Text("Diary entries plus tracked episodes.").font(.caption2).foregroundStyle(Theme.textDim)
        }
        .padding(16).card()
    }

    private func topRated(_ s: WatchStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Highest rated this year").font(Theme.title(20)).foregroundStyle(Theme.text)
            if s.highestRated.isEmpty { Text("Rate the dramas you log to build this list.").font(.subheadline).foregroundStyle(Theme.textDim) }
            ForEach(Array(s.highestRated.enumerated()), id: \.element.id) { i, r in
                NavigationLink(value: Route.drama(r.showId)) {
                    HStack(spacing: 12) {
                        Text("\(i + 1)").font(Theme.title(20)).foregroundStyle(Theme.roseSoft).frame(width: 24)
                        PosterView(showId: r.showId, title: r.name, posterPath: nil, width: 34)
                        Text(r.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                        Spacer()
                        StarsView(rating10: r.rating, size: 11)
                    }
                }
                .buttonStyle(.plain)
            }
            if let top = s.topShowThisYear {
                Label("Most watched: \(top)", systemImage: "trophy.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.gold)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).card()
    }

    private func tagsAndDays(_ s: WatchStats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your vibe").font(Theme.title(20)).foregroundStyle(Theme.text)
            if s.topTags.isEmpty {
                Text("Add tags when you log to see your top moods.").font(.subheadline).foregroundStyle(Theme.textDim)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(s.topTags) { t in
                            Text("\(t.tag) · \(t.count)").font(.caption.weight(.semibold)).foregroundStyle(Theme.text)
                                .padding(.horizontal, 10).padding(.vertical, 6).background(Theme.elevated, in: Capsule())
                        }
                    }
                }
            }
            if let g = s.topGenre { Label("Top genre: \(g)", systemImage: "heart.text.square.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.roseSoft) }
            Chart(s.weekdays) { d in
                BarMark(x: .value("Day", d.label), y: .value("Entries", d.count)).foregroundStyle(Theme.lavender.gradient).cornerRadius(4)
            }
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.textDim) } }
            .frame(height: 110)
        }
        .padding(16).card()
    }

    private var lock: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles").font(.largeTitle).foregroundStyle(Theme.plusGradient)
            Text("Year in Review is a Plus feature").font(Theme.title(20)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            Text("Your highest rated dramas, longest streak, top tags and month-by-month diary.").font(.subheadline).foregroundStyle(Theme.textDim).multilineTextAlignment(.center)
            Button("Unlock with KDramaVerse Plus") { model.showPaywall = true }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 30)
                .accessibilityIdentifier("unlockYearInReview")
        }
        .padding(24)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.top, 30)
    }
}
