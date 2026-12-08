import AppTrackingTransparency
import SwiftUI
import UIKit
@preconcurrency import UnityAds

enum AdConfig {
    static let bannerPlacement = "Banner_iOS"
    #if DEBUG
    static let testMode = true
    #else
    static let testMode = false
    #endif
}

/// Unity Ads (4.22.0). ATT is requested first, then the SDK initializes with the user's choice as the privacy signal.
/// Never started for Plus subscribers or when UNITY_GAME_ID isn't configured.
@MainActor
final class Ads {
    static let shared = Ads()
    private(set) var started = false
    private(set) var ready = false

    func startIfNeeded(gameID: String?) {
        guard let gameID, !started else { return }
        started = true
        ATTrackingManager.requestTrackingAuthorization { @Sendable status in
            let granted = status == .authorized
            DispatchQueue.main.async {
                MainActor.assumeIsolated { Ads.shared.initialize(gameID: gameID, consent: granted) }
            }
        }
    }

    private func initialize(gameID: String, consent: Bool) {
        let config = UADSInitializationConfigurationBuilder(gameId: gameID).with(testMode: AdConfig.testMode).build()
        UnityAds.initialize(config) { @Sendable error in
            let failed = error != nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    UnityAds.setUserConsent(consent)
                    UnityAds.setUserOptOut(!consent)
                    guard !failed else { return }
                    Ads.shared.ready = true
                    NotificationCenter.default.post(name: .adsReady, object: nil)
                }
            }
        }
    }
}

struct UncheckedBox<T>: @unchecked Sendable { let value: T }

extension Notification.Name { static let adsReady = Notification.Name("dramaverse.adsReady") }

/// Uses UADSBannerAd (the legacy UADSBannerView.load() in 4.22.0 throws on nil options and crashed Glabby Bee build 3).
@MainActor @Observable
final class BannerModel: NSObject, UADSBannerAdDelegate {
    var ad: UADSBannerAd?
    @ObservationIgnored private var loading = false

    func load() {
        guard !loading, ad == nil, Ads.shared.ready else { return }
        loading = true
        let config = UADSBannerLoadConfigurationBuilder(placementId: AdConfig.bannerPlacement,
                                                        bannerSize: CGSize(width: 320, height: 50), delegate: self).build()
        UADSBannerAd.load(config) { @Sendable loaded, _ in
            let box = UncheckedBox(value: loaded)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.loading = false
                    self.ad = box.value
                }
            }
        }
    }

    nonisolated func bannerImpression(_ banner: UADSBannerAd) {}
    nonisolated func bannerDidClick(_ banner: UADSBannerAd) {}
    nonisolated func bannerDidFailShow(_ banner: UADSBannerAd, error: any UnityAdsError) {}
}

struct BannerHost: UIViewRepresentable {
    let adView: UIView
    func makeUIView(context: Context) -> UIView {
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 50))
        adView.frame = container.bounds
        container.addSubview(adView)
        return container
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// A banner slot. Hidden for Plus. Shows a labelled placeholder when the Unity Game ID isn't set (debug/demo builds).
struct BannerSlot: View {
    @Environment(AppModel.self) private var model
    @State private var ready = Ads.shared.ready
    @State private var banner = BannerModel()

    var body: some View {
        Group {
            if model.isPlus {
                EmptyView()
            } else if model.config.hasAds {
                if ready, let ad = banner.ad { BannerHost(adView: ad.view).frame(width: 320, height: 50) }
            } else if model.showsAdPlaceholder {
                HStack(spacing: 6) {
                    Text("AD").font(.caption2.weight(.heavy)).padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Theme.textDim.opacity(0.3), in: RoundedRectangle(cornerRadius: 4))
                    Text("Banner ad space · removed with Plus").font(.caption)
                }
                .foregroundStyle(Theme.textDim)
                .frame(width: 320, height: 50)
                .background(Theme.plumDeep, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.stroke))
                .accessibilityIdentifier("adPlaceholder")
            }
        }
        .onAppear { if !model.isPlus { banner.load() } }
        .onReceive(NotificationCenter.default.publisher(for: .adsReady)) { _ in
            ready = true
            if !model.isPlus { banner.load() }
        }
    }
}
