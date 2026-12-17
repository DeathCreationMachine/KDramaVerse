import StoreKit
import SwiftUI

enum PlusProducts {
    static let monthly = "com.khalidsaif.dramaverse.plus.monthly"
    static let yearly = "com.khalidsaif.dramaverse.plus.yearly"
    static let all = [yearly, monthly]
    static let groupName = "KDramaVerse Plus"
    /// Shown only if StoreKit can't load products (e.g. before the App Store Connect products exist).
    static let fallbackPrice = [monthly: "$2.99", yearly: "$19.99"]
}

/// StoreKit 2 auto-renewable subscription ("KDramaVerse Plus", one group, monthly + yearly).
@MainActor @Observable
final class SubscriptionStore {
    private(set) var products: [Product] = []
    private(set) var isPlus = false
    private(set) var activeProductID: String?
    private(set) var originalTransactionID: UInt64?
    var busy = false
    var lastError: String?
    /// Called whenever the entitlement changes (AppModel forwards it to the server).
    @ObservationIgnored var onChange: (@MainActor (Bool, UInt64?) -> Void)?
    @ObservationIgnored private var updates: Task<Void, Never>?

    init(start: Bool = true) {
        guard start else { return }
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refreshEntitlements()
            }
        }
        Task { await load(); await refreshEntitlements() }
    }

    func product(_ id: String) -> Product? { products.first { $0.id == id } }

    func load() async {
        guard let loaded = try? await Product.products(for: PlusProducts.all) else { return }
        products = loaded.sorted { $0.price > $1.price }
    }

    func refreshEntitlements() async {
        var active: StoreKit.Transaction?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let t) = result, PlusProducts.all.contains(t.productID), t.revocationDate == nil else { continue }
            if let exp = t.expirationDate, exp < Date() { continue }
            active = t
        }
        let changed = (active != nil) != isPlus || active?.originalID != originalTransactionID
        isPlus = active != nil
        activeProductID = active?.productID
        originalTransactionID = active?.originalID
        if changed { onChange?(isPlus, originalTransactionID) }
    }

    @discardableResult
    func purchase(_ product: Product, appAccountToken: UUID?) async -> Bool {
        guard !busy else { return false }
        busy = true; defer { busy = false }
        lastError = nil
        do {
            var options: Set<Product.PurchaseOption> = []
            if let appAccountToken { options.insert(.appAccountToken(appAccountToken)) }
            switch try await product.purchase(options: options) {
            case .success(let result):
                guard case .verified(let t) = result else { lastError = "The purchase couldn't be verified."; return false }
                await t.finish()
                await refreshEntitlements()
                return true
            case .pending:
                lastError = "Your purchase is pending approval."
                return false
            default:
                return false
            }
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    func restore() async {
        busy = true; defer { busy = false }
        lastError = nil
        do { try await AppStore.sync() } catch { lastError = error.localizedDescription }
        await refreshEntitlements()
        if !isPlus && lastError == nil { lastError = "No active KDramaVerse Plus subscription was found for this Apple Account." }
    }
}
