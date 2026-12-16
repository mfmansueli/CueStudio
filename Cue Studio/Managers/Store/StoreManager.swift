//
//  StoreManager.swift
//  Cue Studio
//

import StoreKit

/// Cue Pro purchases (StoreKit 2): monthly and annual subscriptions, with no free trial (trying Cue is its free exports, `UsagePolicy`).
/// Pro changes one thing, unlimited exports; every feature is open on the free plan too.
///
/// What Pro unlocks on this iPhone relies on StoreKit's own JWS verification (`.verified`). What Cue's server grants for Pro (Ultra AI's
/// monthly scripts, invites credited as scripts) is checked there with Apple first (`proProof()`).
@MainActor
@Observable
final class StoreManager {
    private(set) var products: [ProPlan: Product] = [:]
    private(set) var tier: MembershipTier = .free
    private(set) var activePlan: ProPlan?
    /// Renewal (or expiry) date of the active subscription.
    private(set) var renewalDate: Date?
    private(set) var isLoadingProducts = false
    /// The prices couldn't be loaded (offline), or not every plan's came: the paywall offers to try again. Never an alert by itself, so a
    /// launch without internet doesn't leave one waiting for the next paywall.
    private(set) var productsFailed = false
    private(set) var purchasingPlan: ProPlan?
    var errorMessage: String?

    /// Pro that started while Cue runs, outside the paywall and Restore (they say their own word): `AppServices` shows the welcome.
    @ObservationIgnored var proArrived: () -> Void = {}
    private var arrivals = ProArrivalWatch()
    /// Paywalls on screen: Pro arriving there is welcomed by the paywall (and a video waiting behind it carries on).
    private var paywallsOpen = 0
    private var isRestoring = false

    private var updatesTask: Task<Void, Never>?
    private var forcedTier: MembershipTier?
    #if DEBUG
    /// UI tests can't load the StoreKit products: they show the prices of the design (`CueStudio.storekit`) instead, so the paywall can be looked at.
    private let showsSamplePrices = ProcessInfo.processInfo.arguments.contains("-uiTestInMemory")
    #endif

    init() {
        #if DEBUG
        // UI tests start the app already on Pro.
        if ProcessInfo.processInfo.arguments.contains("-uiTestPro") {
            forcedTier = .subscriber
            tier = .subscriber
            activePlan = .annual
        }
        #endif
    }

    /// Loads products, reads current entitlements and starts listening for transaction updates.
    func start() async {
        if updatesTask == nil {
            updatesTask = Task { [weak self] in
                for await update in Transaction.updates {
                    if case .verified(let transaction) = update {
                        await transaction.finish()
                    }
                    await self?.refreshEntitlements()
                }
            }
        }
        // The purchase first: StoreKit has it on the iPhone, while the prices need the network (offline, a subscriber would be
        // free until the prices failed to load).
        await refreshEntitlements()
        await loadProducts()
    }

    // MARK: - Products

    /// Asks the App Store for the plans until every one has come: a load that brought only one (the paywall picks Annual, and without its
    /// price it can't be bought) is asked again by the next paywall or its retry, keeping the plan it brought.
    func loadProducts() async {
        guard Self.missesAPlan(Set(products.keys)), !isLoadingProducts else { return }
        isLoadingProducts = true
        productsFailed = false
        defer { isLoadingProducts = false }
        do {
            let loaded = try await Product.products(for: ProPlan.allCases.map(\.productID))
            var byPlan: [ProPlan: Product] = [:]
            for product in loaded {
                if let plan = ProPlan(productID: product.id) { byPlan[plan] = product }
            }
            products.merge(byPlan) { _, fresh in fresh }
            productsFailed = Self.missesAPlan(Set(products.keys))
        } catch {
            productsFailed = true
        }
    }

    /// Whether a plan is still without its product, so the prices failed and are asked for again.
    nonisolated static func missesAPlan(_ loaded: Set<ProPlan>) -> Bool {
        !Set(ProPlan.allCases).isSubset(of: loaded)
    }

    func displayPrice(for plan: ProPlan) -> String? {
        #if DEBUG
        if showsSamplePrices, products[plan] == nil { return plan == .annual ? "$69.99" : "$9.99" }
        #endif
        return products[plan]?.displayPrice
    }

    /// "$5.83" for the annual plan, so it can be compared with monthly.
    func monthlyEquivalentText(for plan: ProPlan) -> String? {
        #if DEBUG
        if showsSamplePrices, products[plan] == nil { return plan == .annual ? "$5.83" : nil }
        #endif
        guard plan == .annual, let product = products[plan] else { return nil }
        return PricingMath.monthlyEquivalent(ofYearly: product.price).formatted(product.priceFormatStyle)
    }

    var annualSavingsPercent: Int? {
        #if DEBUG
        if showsSamplePrices, products.isEmpty { return 58 }
        #endif
        guard let monthly = products[.monthly]?.price, let yearly = products[.annual]?.price else { return nil }
        return PricingMath.savingsPercent(monthlyPrice: monthly, yearlyPrice: yearly)
    }

    // MARK: - Purchasing

    /// Returns true when the purchase unlocked Pro.
    func purchase(_ plan: ProPlan) async -> Bool {
        errorMessage = nil
        guard let product = products[plan] else {
            errorMessage = String(localized: "Can't reach the App Store")
            return false
        }
        purchasingPlan = plan
        defer { purchasingPlan = nil }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else {
                    errorMessage = String(localized: "The App Store couldn't verify this purchase.")
                    return false
                }
                await transaction.finish()
                await refreshEntitlements()
                return tier.isPro
            case .pending:
                errorMessage = String(localized: "Your purchase is waiting for approval.")
                return false
            case .userCancelled:
                return false
            @unknown default:
                return false
            }
        } catch {
            errorMessage = Self.message(for: error)
            return false
        }
    }

    /// 04 · F7: no internet is "Can't reach the App Store"; anything else is "Purchase didn't go through".
    nonisolated static func message(for error: Error) -> String {
        if let store = error as? StoreKitError, case .networkError = store { return String(localized: "Can't reach the App Store") }
        if let url = error as? URLError, [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost].contains(url.code) {
            return String(localized: "Can't reach the App Store")
        }
        return String(localized: "Purchase didn't go through")
    }

    /// Syncs with the App Store and says what came of it, as one message: Pro back, nothing to restore, or why it couldn't ask.
    func restore() async -> RestoreOutcome {
        isRestoring = true
        defer { isRestoring = false }
        var failure: String?
        do {
            try await AppStore.sync()
        } catch {
            // Cancelling the Apple Account sign-in is no failure: what StoreKit already has is still read below.
            if (error as? StoreKitError).map({ if case .userCancelled = $0 { true } else { false } }) != true {
                failure = Self.message(for: error)
            }
        }
        await refreshEntitlements()
        if tier.isPro { return .restored }
        return failure.map(RestoreOutcome.failed) ?? .nothing
    }

    // MARK: - Pro arriving

    func paywallAppeared() {
        paywallsOpen += 1
    }

    func paywallDisappeared() {
        paywallsOpen = max(0, paywallsOpen - 1)
    }

    /// An offer code redeemed in Apple's sheet (`offerCodeRedemption`: the Pro screen and Settings › Pro). iOS 27's sheet hands the
    /// transaction back the way `purchase()` does, so it is finished and the tier read here, as a purchase is, rather than left to
    /// `Transaction.updates` or to Cue coming back to the front. A sheet that ended in an error or was closed reads the tier too.
    func redeemed(_ result: Result<VerificationResult<Transaction>, any Error>) async {
        if case .success(.verified(let transaction)) = result { await transaction.finish() }
        await refreshEntitlements()
    }

    func refreshEntitlements() async {
        if let forcedTier {
            tier = forcedTier
            return
        }
        var newTier = MembershipTier.free
        var plan: ProPlan?
        var renewal: Date?
        var subscription: UInt64?
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement,
                  transaction.revocationDate == nil,
                  let owned = ProPlan(productID: transaction.productID)
            else { continue }
            if (transaction.expirationDate ?? .distantFuture) > .now {
                newTier = .subscriber
                plan = owned
                renewal = transaction.expirationDate
                subscription = transaction.originalID
            }
        }
        if newTier == .free, let grace = await gracePeriodPlan() {
            newTier = .subscriber
            plan = grace.plan
            renewal = grace.until
        }
        tier = newTier
        activePlan = plan
        renewalDate = renewal
        if arrivals.read(isPro: newTier.isPro, subscription: subscription), paywallsOpen == 0, !isRestoring { proArrived() }
    }

    /// The App Store's signed transaction for the current Pro subscription (StoreKit 2's JWS), which Cue's server checks with Apple before it
    /// counts Pro's Ultra AI scripts or credits invites as scripts (`storeProof` on the server). Nil off Pro, in a forced tier (UI tests), or
    /// when StoreKit can't verify it. Xcode's local StoreKit testing signs with its own certificate, which the server reads as no Pro.
    func proProof() async -> String? {
        guard forcedTier == nil else { return nil }
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement, transaction.revocationDate == nil,
                  ProPlan(productID: transaction.productID) != nil, (transaction.expirationDate ?? .distantFuture) > .now
            else { continue }
            return entitlement.jwsRepresentation
        }
        return nil
    }

    /// Apple's billing grace period: the renewal failed and is being retried, and the creator keeps Pro meanwhile. The current
    /// entitlements don't always list such a subscription (its own expiry has passed), so its renewal state is asked too.
    private func gracePeriodPlan() async -> (plan: ProPlan, until: Date?)? {
        for owned in ProPlan.allCases {
            guard case .verified(let transaction)? = await Transaction.latest(for: owned.productID), transaction.revocationDate == nil,
                  let status = await transaction.subscriptionStatus, status.state == .inGracePeriod
            else { continue }
            return (owned, (try? status.renewalInfo.payloadValue)?.gracePeriodExpirationDate)
        }
        return nil
    }
}
