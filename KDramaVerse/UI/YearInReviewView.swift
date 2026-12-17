import Charts
import SwiftUI

/// Plus: an extended look back at the year from the diary.
struct YearInReviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = model.stats
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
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
        VStack(alignment: .leading, spacing: 4) {
            Text("Your year in K-dramas").eyebrow().foregroundStyle(Theme.accent)
            Text(String(s.year)).font(Theme.display(96, relativeTo: .largeTitle)).monospacedDigit().foregroundStyle(Theme.text)
                .minimumScaleFactor(0.6).lineLimit(1)
            HStack(spacing: 0) {
                heroStat("\(s.yearDramas)", "dramas")
                heroStat("\(s.yearLogs)", "diary entries")
                heroStat(String(format: "%.0f", Double(s.yearMinutes) / 60), "hours")
            }
            .padding(.vertical, 14).padding(.top, 8)
            .overlay(alignment: .top) { Rule().padding(.top, 8) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heroStat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(Theme.display(34, relativeTo: .title)).monospacedDigit().foregroundStyle(Theme.text)
            Text(l).font(.system(size: 12)).foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func highlights(_ s: WatchStats) -> some View {
        VStack(spacing: 0) {
            fact("\(s.yearReviews)", "reviews written")
            fact("\(s.yearLikes)", "dramas and episodes liked")
            fact("\(s.yearRewatches)", "rewatches")
            fact("\(s.longestStreak) day\(s.longestStreak == 1 ? "" : "s")", "longest streak")
            fact(s.yearAverage.map { String(format: "%.1f★", $0) } ?? "–", "average rating")
            fact(s.busiestWeekday ?? "–", "favorite day to watch")
        }
        .overlay(alignment: .top) { Rule() }
    }

    private func fact(_ v: String, _ l: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(l).font(Theme.reading(17)).foregroundStyle(Theme.text)
            Spacer()
            Text(v).font(Theme.display(22, relativeTo: .title3)).monospacedDigit().foregroundStyle(Theme.accent)
        }
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rule() }
    }

    private func byMonth(_ s: WatchStats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Diary by month").font(Theme.display(22, relativeTo: .title3)).foregroundStyle(Theme.text)
            Chart(s.diaryMonths.map { m in MonthBucket(month: m.month, episodes: m.episodes + s.months[m.month - 1].episodes, minutes: 0) }) { m in
                BarMark(x: .value("Month", m.label), y: .value("Entries", m.episodes))
                    .foregroundStyle(Theme.accent).cornerRadius(1)
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine().foregroundStyle(Theme.border); AxisValueLabel().foregroundStyle(Theme.textDim) } }
            .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.textDim) } }
            .frame(height: 160)
            Text("Diary entries plus tracked episodes.").font(.caption).foregroundStyle(Theme.textDim)
        }
        .padding(.vertical, 6)
    }

    private func topRated(_ s: WatchStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Highest rated this year").font(Theme.display(22, relativeTo: .title3)).foregroundStyle(Theme.text)
            if s.highestRated.isEmpty { Text("Rate the dramas you log to build this list.").font(.subheadline).foregroundStyle(Theme.textDim) }
            ForEach(Array(s.highestRated.enumerated()), id: \.element.id) { i, r in
                NavigationLink(value: Route.drama(r.showId)) {
                    HStack(spacing: 12) {
                        Text("\(i + 1)").font(Theme.display(24)).monospacedDigit().foregroundStyle(Theme.accent).frame(width: 28)
                        PosterView(showId: r.showId, title: r.name, posterPath: nil, width: 34)
                        Text(r.name).font(Theme.reading(17)).foregroundStyle(Theme.text).lineLimit(1)
                        Spacer()
                        StarsView(rating10: r.rating, size: 11)
                    }
                }
                .buttonStyle(.plain)
            }
            if let top = s.topShowThisYear {
                Text("Most watched: \(top)").font(Theme.readingItalic(16)).foregroundStyle(Theme.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
    }

    private func tagsAndDays(_ s: WatchStats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your vibe").font(Theme.display(22, relativeTo: .title3)).foregroundStyle(Theme.text)
            if s.topTags.isEmpty {
                Text("Add tags when you log to see your top moods.").font(.subheadline).foregroundStyle(Theme.textDim)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(s.topTags) { t in
                            Text("\(t.tag) · \(t.count)").font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(Theme.text)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                        }
                    }
                }
            }
            if let g = s.topGenre { Text("Top genre: \(g)").font(Theme.readingItalic(16)).foregroundStyle(Theme.accent) }
            Chart(s.weekdays) { d in
                BarMark(x: .value("Day", d.label), y: .value("Entries", d.count)).foregroundStyle(Theme.accent).cornerRadius(1)
            }
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.textDim) } }
            .frame(height: 110)
        }
        .padding(.vertical, 6)
    }

    private var lock: some View {
        VStack(spacing: 12) {
            Text("Year in Review is a Plus feature").font(Theme.display(24, relativeTo: .title2)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            Text("Your highest rated dramas, longest streak, top tags and month-by-month diary.").font(.subheadline).foregroundStyle(Theme.textDim).multilineTextAlignment(.center)
            Button("Unlock with KDramaVerse Plus") { model.showPaywall = true }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 30)
                .accessibilityIdentifier("unlockYearInReview")
        }
        .padding(24)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.top, 30)
    }
}
