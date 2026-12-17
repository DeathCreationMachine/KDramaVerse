import AppTrackingTransparency
@preconcurrency import Appodeal
import SwiftUI
import UIKit

enum AdConfig {
    #if DEBUG
    static let testMode = true
    #else
    static let testMode = false
    #endif
}

/// Appodeal (official Swift package 4.4.3 + network adapters). ATT is requested first, then the SDK initializes
/// for banners. Never started for Plus subscribers, in demo / UI-test launches, or when APPODEAL_APP_KEY isn't configured.
@MainActor
final class Ads: NSObject, AppodealInitializationDelegate {
    static let shared = Ads()
    private(set) var started = false
    private(set) var ready = false

    func startIfNeeded(appKey: String?) {
        guard let appKey, !appKey.isEmpty, !started else { return }
        started = true
        ATTrackingManager.requestTrackingAuthorization { @Sendable _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { Ads.shared.initializeSDK(appKey: appKey) }
            }
        }
    }

    private func initializeSDK(appKey: String) {
        Appodeal.setTestingEnabled(AdConfig.testMode)
        Appodeal.setInitializationDelegate(self)
        Appodeal.initialize(withApiKey: appKey, types: .banner)
    }

    private func didInitialize() {
        guard !ready else { return }
        ready = true
        NotificationCenter.default.post(name: .adsReady, object: nil)
    }

    nonisolated func appodealSDKDidInitialize() {
        Task { @MainActor in Ads.shared.didInitialize() }
    }

    /// Top-most presented view controller of the active window scene (main thread only).
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var vc = scene?.keyWindow?.rootViewController ?? scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let presented = vc?.presentedViewController, !presented.isBeingDismissed { vc = presented }
        return vc
    }
}

extension Notification.Name { static let adsReady = Notification.Name("dramaverse.adsReady") }

/// A 320x50 Appodeal banner (APDBannerView). Only shown once an ad has actually loaded, so no-fill leaves no empty box.
@MainActor @Observable
final class BannerModel: NSObject, APDBannerViewDelegate {
    var loaded = false
    @ObservationIgnored private(set) var view: APDBannerView?

    func load() {
        guard view == nil, Ads.shared.ready, let root = Ads.topViewController() else { return }
        let banner = APDBannerView(size: kAppodealUnitSize_320x50, rootViewController: root)
        banner.usesSmartSizing = false
        banner.frame = CGRect(x: 0, y: 0, width: 320, height: 50)
        banner.delegate = self
        view = banner
        banner.loadAd()
    }

    nonisolated func bannerViewDidLoadAd(_ bannerView: APDBannerView, isPrecache precache: Bool) {
        Task { @MainActor in self.loaded = true }
    }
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

/// A banner slot. Hidden for Plus. Shows a labelled placeholder when the Appodeal App Key isn't set (debug/demo builds).
struct BannerSlot: View {
    @Environment(AppModel.self) private var model
    @State private var banner = BannerModel()

    var body: some View {
        Group {
            if model.isPlus {
                EmptyView()
            } else if model.config.hasAds {
                if banner.loaded, let ad = banner.view { BannerHost(adView: ad).frame(width: 320, height: 50) }
            } else if model.showsAdPlaceholder {
                HStack(spacing: 6) {
                    Text("AD").font(.caption2.weight(.heavy)).padding(.horizontal, 5).padding(.vertical, 1)
                        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Theme.border, lineWidth: 1))
                    Text("Banner ad space · removed with Plus").font(.caption)
                }
                .foregroundStyle(Theme.textDim)
                .frame(maxWidth: .infinity).frame(height: 50)
                .background(Theme.canvas)
                .overlay(alignment: .top) { Rule() }
                .accessibilityIdentifier("adPlaceholder")
            }
        }
        .onAppear { if !model.isPlus { banner.load() } }
        .onReceive(NotificationCenter.default.publisher(for: .adsReady)) { _ in
            if !model.isPlus { banner.load() }
        }
    }
}
