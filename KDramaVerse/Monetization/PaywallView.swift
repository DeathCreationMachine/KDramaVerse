import StoreKit
import SwiftUI

struct PaywallView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selected = PlusProducts.yearly
    @State private var legalDoc: LegalDoc?

    private let perks: [(String, String, String)] = [
        ("nosign", "No ads", "Browse, track and discuss without banners."),
        ("sparkles.rectangle.stack.fill", "Year in Review", "Your highest rated dramas, streaks, top tags and month-by-month diary."),
        ("chart.pie.fill", "Extended stats", "Hours watched, genre breakdown and rating charts."),
        ("sparkles", "Exclusive badges", "Golden Hanbok, Moonlit Heart and the Plus crown."),
        ("paintpalette.fill", "Username colors", "Stand out in the community with 7 name colors."),
        ("person.crop.circle.badge.plus", "GIF & animated avatars", "Upload a GIF or pick an animated aura."),
    ]

    var body: some View {
        let store = model.store
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Plus").eyebrow().foregroundStyle(Theme.accent)
                    Text("KDramaVerse Plus").font(Theme.display(38, relativeTo: .largeTitle)).foregroundStyle(Theme.text)
                    Text("Support the app and unlock the full K-drama experience.")
                        .font(Theme.reading(17)).foregroundStyle(Theme.textMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 36)

                VStack(spacing: 0) {
                    ForEach(perks, id: \.1) { perk in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(perk.1).font(Theme.display(19, relativeTo: .headline)).foregroundStyle(Theme.text)
                            Text(perk.2).font(.system(size: 14)).foregroundStyle(Theme.textMuted).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 12)
                        .overlay(alignment: .bottom) { Rule() }
                    }
                }
                .overlay(alignment: .top) { Rule() }

                VStack(spacing: 10) {
                    plan(PlusProducts.yearly, title: "Yearly", period: "per year", note: "Best value · save 44%")
                    plan(PlusProducts.monthly, title: "Monthly", period: "per month", note: nil)
                }

                if model.isPlus {
                    Text("You're a Plus member")
                        .font(Theme.display(20, relativeTo: .headline)).foregroundStyle(Theme.accent)
                    Button("Manage Subscription") {
                        Task {
                            if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                                try? await AppStore.showManageSubscriptions(in: scene)
                            }
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(fill: AnyShapeStyle(Theme.elevated)))
                } else {
                    Button {
                        Task {
                            guard let product = store.product(selected) else {
                                store.lastError = "Subscriptions aren't available yet. Please try again later."
                                return
                            }
                            if await store.purchase(product, appAccountToken: model.userID) { dismiss() }
                        }
                    } label: {
                        if store.busy { ProgressView().tint(Theme.sealInk) } else { Text("Subscribe for \(price(selected)) \(selected == PlusProducts.yearly ? "/ year" : "/ month")") }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("subscribeButton")
                }

                if let error = store.lastError { ErrorBanner(message: error) }

                Button("Restore Purchases") { Task { await store.restore() } }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.roseSoft)
                    .accessibilityIdentifier("restoreButton")

                Text("""
                KDramaVerse Plus is an auto-renewable subscription: \(price(PlusProducts.monthly)) per month or \(price(PlusProducts.yearly)) per year. \
                Payment is charged to your Apple Account at confirmation of purchase. The subscription renews automatically unless it is \
                canceled at least 24 hours before the end of the current period, and your account is charged for renewal within 24 hours \
                before the end of the current period. You can manage or cancel your subscription in your App Store account settings at any time.
                """)
                .font(.caption2).foregroundStyle(Theme.textDim).multilineTextAlignment(.center)

                HStack(spacing: 18) {
                    Button("Terms of Use (EULA)") { legalDoc = .terms }
                    Button("Privacy Policy") { legalDoc = .privacy }
                    Link("Apple EULA", destination: AppConfig.appleEULA)
                }
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.roseSoft)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 20)
        }
        .screenBackground()
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline).foregroundStyle(Theme.text)
                    .frame(width: 34, height: 34).background(Theme.elevated, in: Circle())
            }
            .padding(16)
            .accessibilityLabel("Close")
        }
        .sheet(item: $legalDoc) { doc in NavigationStack { LegalDocView(doc: doc) } }
        .accessibilityIdentifier("paywallScreen")
    }

    private func price(_ id: String) -> String {
        model.store.product(id)?.displayPrice ?? PlusProducts.fallbackPrice[id] ?? ""
    }

    private func plan(_ id: String, title: String, period: String, note: String?) -> some View {
        let isSelected = selected == id
        return Button { selected = id } label: {
            HStack {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.title3).foregroundStyle(isSelected ? Theme.accent : Theme.textMuted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Theme.display(20, relativeTo: .headline)).foregroundStyle(Theme.text)
                    if let note { Text(note).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent) }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(price(id)).font(Theme.display(24, relativeTo: .title3)).monospacedDigit().foregroundStyle(Theme.text)
                    Text(period).font(.caption).foregroundStyle(Theme.textMuted)
                }
            }
            .padding(16)
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isSelected ? Theme.accent : Theme.border, lineWidth: isSelected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("plan_\(title.lowercased())")
    }
}
