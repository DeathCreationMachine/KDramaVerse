import Charts
import SwiftUI

/// Extended stats (Plus): hours watched, genre breakdown, rating distribution and the yearly recap.
struct StatsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = model.stats
        ScrollView {
            VStack(spacing: 18) {
                hero(s)
                Group {
                    recap(s)
                    genres(s)
                    ratings(s)
                    statusBreakdown(s)
                }
                .blur(radius: model.isPlus ? 0 : 7)
                .allowsHitTesting(model.isPlus)
                .overlay { if !model.isPlus { lockOverlay } }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Your Stats")
        .accessibilityIdentifier("statsScreen")
    }

    private func hero(_ s: WatchStats) -> some View {
        HStack(spacing: 0) {
            heroStat(String(format: "%.0f", s.hoursWatched), "hours watched")
            heroStat("\(s.episodesWatched)", "episodes")
            heroStat(s.averageRating.map { String(format: "%.1f", $0) } ?? "–", "avg rating")
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Rule() }
        .overlay(alignment: .bottom) { Rule() }
    }

    private func heroStat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(Theme.display(34, relativeTo: .title)).monospacedDigit().foregroundStyle(Theme.text)
            Text(l).font(.system(size: 12)).foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func recap(_ s: WatchStats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(String(s.year)) Recap").font(Theme.display(22, relativeTo: .title3)).foregroundStyle(Theme.text)
                Spacer()
                PlusTag()
            }
            Chart(s.months) { m in
                BarMark(x: .value("Month", m.label), y: .value("Episodes", m.episodes))
                    .foregroundStyle(Theme.accent)
                    .cornerRadius(1)
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine().foregroundStyle(Theme.border); AxisValueLabel().foregroundStyle(Theme.textDim) } }
            .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.textDim) } }
            .frame(height: 170)
            HStack(spacing: 10) {
                recapFact("film.stack", "\(s.yearEpisodes)", "episodes this year")
                recapFact("clock", String(format: "%.0f h", Double(s.yearMinutes) / 60), "watched this year")
            }
            if let top = s.topShowThisYear {
                Text("Most watched: \(top)").font(Theme.readingItalic(16)).foregroundStyle(Theme.accent)
            }
            if let g = s.topGenre {
                Text("Your top genre: \(g)").font(Theme.readingItalic(16)).foregroundStyle(Theme.accent)
            }
        }
        .padding(16).card()
    }

    private func recapFact(_ symbol: String, _ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(Theme.display(22, relativeTo: .title3)).monospacedDigit().foregroundStyle(Theme.text)
            Text(l).font(.system(size: 12)).foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static let genreColors: [Color] = [Theme.accent, Theme.signal, Theme.text, Color(hex: "8FB5A3"), Color(hex: "7F9CC9"), Theme.textMuted, Theme.border]

    private func genres(_ s: WatchStats) -> some View {
        let top = Array(s.genres.prefix(6))
        let total = max(top.reduce(0) { $0 + $1.minutes }, 1)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Genre Breakdown").font(Theme.display(22, relativeTo: .title3)).foregroundStyle(Theme.text)
            HStack(spacing: 16) {
                Chart(Array(top.enumerated()), id: \.element.genre) { i, g in
                    SectorMark(angle: .value("Minutes", g.minutes), innerRadius: .ratio(0.58), angularInset: 2)
                        .foregroundStyle(Self.genreColors[i % Self.genreColors.count])
                        .cornerRadius(4)
                }
                .frame(width: 140, height: 140)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(top.enumerated()), id: \.element.genre) { i, g in
                        HStack(spacing: 6) {
                            Circle().fill(Self.genreColors[i % Self.genreColors.count]).frame(width: 9, height: 9)
                            Text(g.genre).font(.caption).foregroundStyle(Theme.text).lineLimit(1)
                            Spacer(minLength: 2)
                            Text("\(Int((Double(g.minutes) / Double(total) * 100).rounded()))%").font(.caption.monospacedDigit()).foregroundStyle(Theme.textDim)
                        }
                    }
                }
            }
        }
        .padding(16).card()
    }

    private func ratings(_ s: WatchStats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Rating Distribution").font(Theme.title(21)).foregroundStyle(Theme.text)
            Chart(s.ratings) { r in
                BarMark(x: .value("Stars", String(format: "%g", Double(r.rating) / 2)), y: .value("Dramas", r.count))
                    .foregroundStyle(Theme.gold.gradient)
                    .cornerRadius(4)
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine().foregroundStyle(Theme.border); AxisValueLabel().foregroundStyle(Theme.textDim) } }
            .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.textDim) } }
            .frame(height: 150)
        }
        .padding(16).card()
    }

    private func statusBreakdown(_ s: WatchStats) -> some View {
        HStack(spacing: 8) {
            ForEach([(WatchStatus.watching, s.watching), (.completed, s.completed), (.planToWatch, s.planned), (.dropped, s.dropped)], id: \.0) { st, n in
                VStack(spacing: 4) {
                    Image(systemName: st.symbol).foregroundStyle(Theme.roseSoft)
                    Text("\(n)").font(.headline).foregroundStyle(Theme.text)
                    Text(st.title).font(.caption2).foregroundStyle(Theme.textDim).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12).card(14)
            }
        }
    }

    private var lockOverlay: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock").font(.title).foregroundStyle(Theme.accent)
            Text("Extended stats are a Plus feature").font(Theme.title(20)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            Text("See your yearly recap, genre breakdown and rating charts.").font(.subheadline).foregroundStyle(Theme.textDim).multilineTextAlignment(.center)
            Button("Unlock with KDramaVerse Plus") { model.showPaywall = true }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 30)
        }
        .padding(24)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.top, 40)
    }
}
