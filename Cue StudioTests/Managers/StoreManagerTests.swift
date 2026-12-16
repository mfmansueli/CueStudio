//
//  StoreManagerTests.swift
//  Cue StudioTests
//

import Foundation
import StoreKit
import StoreKitTest
import Testing
@testable import Cue_Studio

/// Cue Pro against StoreKit's own test store, with the products of `CueStudio.storekit`: what the creator bought, let lapse or
/// got back is what the tier says. One session at a time (StoreKit's test store is the whole process's).
@MainActor
@Suite("Cue Pro purchases", .serialized)
struct StoreManagerTests {
    /// A clean test store: nothing bought, no dialogs. The configuration is the one the scheme uses (`Fixtures/CueStudio.storekit`,
    /// in this bundle: the Simulator can't read the project's folder).
    private func session() throws -> SKTestSession {
        let url = try TestBundle.url("CueStudio", "storekit")
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        return session
    }

    /// The test store settles a clean start on its own time too: what an earlier test bought must be gone before this one buys.
    private func nothingOwned() async {
        for _ in 0..<50 {
            var owned = false
            for await _ in Transaction.currentEntitlements { owned = true }
            if !owned { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// StoreKit's test store settles a purchase, an expiry or a renewal on its own time: `refreshEntitlements` until the tier is
    /// `tier` (at most 15 s: in a Full on a loaded Mac an expiry took more than 5, 30/10/2026), the way the app hears of it through
    /// `Transaction.updates`.
    private func refresh(_ store: StoreManager, until tier: MembershipTier) async {
        for _ in 0..<150 {
            await store.refreshEntitlements()
            if store.tier == tier { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// The latest monthly transaction's renewal state, once it is `state` (at most 5 s).
    private func renewalState(becomes state: Product.SubscriptionInfo.RenewalState) async -> Product.SubscriptionInfo.RenewalState? {
        var last: Product.SubscriptionInfo.RenewalState?
        for _ in 0..<50 {
            if case .verified(let transaction)? = await Transaction.latest(for: ProPlan.monthly.productID) {
                last = await transaction.subscriptionStatus?.state
                if last == state { return last }
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return last
    }

    @Test func aBoughtPlanIsPro() async throws {
        let session = try session()
        let store = StoreManager()
        await store.refreshEntitlements()
        #expect(store.tier == .free)

        try await session.buyProduct(identifier: ProPlan.annual.productID)
        await refresh(store, until: .subscriber)
        #expect(store.tier == .subscriber)
        #expect(store.activePlan == .annual)
        #expect(store.renewalDate != nil)
    }

    /// Pro first (the test store has settled the purchase), then the expiry takes it away: a tier read before the purchase
    /// settled would say free too.
    @Test func anExpiredSubscriptionIsFreeAgain() async throws {
        let session = try session()
        await nothingOwned()
        try await session.buyProduct(identifier: ProPlan.monthly.productID)
        let store = StoreManager()
        await refresh(store, until: .subscriber)
        #expect(store.tier == .subscriber, "Pro before the expiry")
        try session.expireSubscription(productIdentifier: ProPlan.monthly.productID)
        await refresh(store, until: .free)
        #expect(store.tier == .free)
        #expect(store.activePlan == nil)
    }

    @Test func aRefundedSubscriptionIsFreeAgain() async throws {
        let session = try session()
        await nothingOwned()
        let bought = try await session.buyProduct(identifier: ProPlan.annual.productID)
        let store = StoreManager()
        await refresh(store, until: .subscriber)
        #expect(store.tier == .subscriber, "Pro before the refund")
        try session.refundTransaction(identifier: UInt(bought.id))
        await refresh(store, until: .free)
        #expect(store.tier == .free)
        #expect(store.activePlan == nil)
    }

    /// The renewal's payment failed and Apple retries it: the creator keeps Pro meanwhile.
    @Test func aSubscriptionInTheBillingGracePeriodStaysPro() async throws {
        let session = try session()
        session.billingGracePeriodIsEnabled = true
        session.shouldEnterBillingRetryOnRenewal = true
        try await session.buyProduct(identifier: ProPlan.monthly.productID)
        try session.forceRenewalOfSubscription(productIdentifier: ProPlan.monthly.productID)
        #expect(await renewalState(becomes: .inGracePeriod) == .inGracePeriod, "the test store is in the grace period")
        let store = StoreManager()
        await refresh(store, until: .subscriber)
        #expect(store.tier == .subscriber)
        #expect(store.activePlan == .monthly)
        await store.refreshEnding()
        #expect(store.endDate == nil, "never until a day already past")
    }

    // MARK: - Until when Pro lasts

    /// Waits for the store to hear of the renewal by itself (at most 15 s): nothing here reads it.
    private func hears(_ store: StoreManager, ending: Bool) async -> Bool {
        for _ in 0..<150 {
            if (store.endDate != nil) == ending { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }

    /// While it renews nothing is said; renewal turned off with Cue open says the day it ends, and turned on again takes it back.
    @Test func proThatWontRenewSaysItsLastDayAndForgetsItWhenItRenewsAgain() async throws {
        let session = try session()
        await nothingOwned()
        let bought = try await session.buyProduct(identifier: ProPlan.monthly.productID)
        let store = StoreManager()
        store.hearRenewalChanges()
        await refresh(store, until: .subscriber)
        #expect(await renewalState(becomes: .subscribed) == .subscribed)
        await store.refreshEnding()
        #expect(store.endDate == nil, "it renews")

        try session.disableAutoRenewForTransaction(identifier: UInt(bought.id))
        #expect(await hears(store, ending: true), "renewal turned off")
        #expect(store.endDate == store.renewalDate)
        #expect(store.tier == .subscriber, "Pro lasts until then")

        try session.enableAutoRenewForTransaction(identifier: UInt(bought.id))
        #expect(await hears(store, ending: false), "renewal turned on again")
    }

    /// Renewal turned off before Cue opened, or in the App Store with Cue in the background: the read of a launch or a return says it.
    @Test func aCancelledSubscriptionIsReadOnTheWayIn() async throws {
        let session = try session()
        await nothingOwned()
        let bought = try await session.buyProduct(identifier: ProPlan.annual.productID)
        try session.disableAutoRenewForTransaction(identifier: UInt(bought.id))
        _ = try #require(await settled(.annual))
        let store = StoreManager()
        for _ in 0..<150 where store.endDate == nil {
            await store.refreshEntitlements()
            try? await Task.sleep(for: .milliseconds(100))
        }
        #expect(store.endDate != nil)
        #expect(store.endDate == store.renewalDate)
    }

    /// Another plan chosen while one runs: the subscription still renews, so nothing is said.
    @Test func aPlanChangeStillRenews() async throws {
        let session = try session()
        await nothingOwned()
        try await session.buyProduct(identifier: ProPlan.annual.productID)
        _ = try #require(await settled(.annual))
        try await session.buyProduct(identifier: ProPlan.monthly.productID)
        let store = StoreManager()
        await refresh(store, until: .subscriber)
        await store.refreshEnding()
        #expect(store.tier == .subscriber)
        #expect(store.endDate == nil)
    }

    // MARK: - Offer codes

    /// The test store has the transaction (as when Apple's redeem sheet closes), with nothing yet told to the store: `Transaction.latest`
    /// and the current entitlements both list it (at most 15 s).
    private func settled(_ plan: ProPlan) async -> VerificationResult<Transaction>? {
        for _ in 0..<150 {
            var listed = false
            for await entitlement in Transaction.currentEntitlements {
                if case .verified(let transaction) = entitlement, transaction.productID == plan.productID { listed = true }
            }
            if listed, let latest = await Transaction.latest(for: plan.productID) { return latest }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return nil
    }

    /// iOS 27's redeem sheet hands the redeemed transaction back, as `purchase()` does: Pro shows as the sheet closes, and the
    /// transaction is finished, without waiting for `Transaction.updates` or for Cue to come back to the front.
    @Test func aRedeemedCodeIsProAsTheSheetCloses() async throws {
        let session = try session()
        await nothingOwned()
        let store = StoreManager()
        await store.refreshEntitlements()
        #expect(store.tier == .free)
        try await session.buyProduct(identifier: ProPlan.annual.productID)
        let redeemed = try #require(await settled(.annual), "the test store has the code's transaction")

        await store.redeemed(.success(redeemed))
        #expect(store.tier == .subscriber)
        #expect(store.activePlan == .annual)
        var unfinished = false
        for await pending in Transaction.unfinished {
            if case .verified(let transaction) = pending, transaction.id == redeemed.unsafePayloadValue.id { unfinished = true }
        }
        #expect(!unfinished, "the redeemed transaction is finished")
    }

    /// A sheet that ended in an error (or was closed) still reads what the App Store has: a code that went through before it is Pro.
    @Test func aRedeemSheetThatFailedStillReadsTheTier() async throws {
        let session = try session()
        await nothingOwned()
        let store = StoreManager()
        await store.refreshEntitlements()
        try await session.buyProduct(identifier: ProPlan.monthly.productID)
        _ = try #require(await settled(.monthly), "the test store has the code's transaction")

        await store.redeemed(.failure(StoreKitError.userCancelled))
        #expect(store.tier == .subscriber)
    }

    // MARK: - Pro arriving outside the paywall

    /// A store with its first read done and a count of the welcomes it asked for.
    private final class Welcomes {
        var count = 0
    }

    private func watchedStore() -> (StoreManager, Welcomes) {
        let store = StoreManager()
        let welcomes = Welcomes()
        store.proArrived = { welcomes.count += 1 }
        return (store, welcomes)
    }

    /// A subscriber opening Cue: Pro is read, never welcomed.
    @Test func aSubscriptionAlreadyHereAtLaunchIsNotWelcomed() async throws {
        let session = try session()
        await nothingOwned()
        try await session.buyProduct(identifier: ProPlan.annual.productID)
        _ = try #require(await settled(.annual))
        let (store, welcomes) = watchedStore()
        await refresh(store, until: .subscriber)
        await store.refreshEntitlements()
        #expect(store.tier == .subscriber)
        #expect(welcomes.count == 0)
    }

    /// Pro that starts while Cue runs, outside the paywall (a code redeemed in Settings, Family Sharing, a purchase finishing in the
    /// background): welcomed once, however many reads follow.
    @Test func proArrivingAfterLaunchIsWelcomedOnce() async throws {
        let session = try session()
        await nothingOwned()
        let (store, welcomes) = watchedStore()
        await store.refreshEntitlements()
        #expect(store.tier == .free)
        try await session.buyProduct(identifier: ProPlan.monthly.productID)
        await refresh(store, until: .subscriber)
        await store.refreshEntitlements()
        await store.refreshEntitlements()
        #expect(store.tier == .subscriber)
        #expect(welcomes.count == 1)
    }

    /// With the paywall open it says its own welcome (and a video waiting behind it carries on): nothing a second time.
    @Test func proArrivingWithThePaywallOpenIsThePaywallsToWelcome() async throws {
        let session = try session()
        await nothingOwned()
        let (store, welcomes) = watchedStore()
        await store.refreshEntitlements()
        store.paywallAppeared()
        try await session.buyProduct(identifier: ProPlan.annual.productID)
        await refresh(store, until: .subscriber)
        store.paywallDisappeared()
        await store.refreshEntitlements()
        #expect(store.tier == .subscriber)
        #expect(welcomes.count == 0)
    }

    /// Restore says "Purchases restored" itself: Pro it brings back is not welcomed too.
    @Test func proBroughtBackByRestoreSaysOnlyRestored() async throws {
        let session = try session()
        await nothingOwned()
        let (store, welcomes) = watchedStore()
        await store.refreshEntitlements()
        try await session.buyProduct(identifier: ProPlan.annual.productID)
        _ = try #require(await settled(.annual))
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .appStoreSync)
        let outcome = await store.restore()
        try await session.setSimulatedError(nil, forAPI: .appStoreSync)
        await store.refreshEntitlements()
        #expect(outcome == .restored)
        #expect(welcomes.count == 0)
    }

    // MARK: - What the paywall calls

    // `Product.purchase()` itself isn't run here: in the unit tests' empty host it waits for a window to confirm in and never
    // returns (tried 22/11/2026: a plain purchase and Ask to Buy each ran past two minutes). The store's own `buyProduct` stands in
    // for the creator's purchase above. The paywall's Buy, end to end, has no automated test yet (the UI tests open the paywall and
    // Restore, but don't buy).

    /// Buy before the prices came (a launch offline): it says the App Store can't be reached and buys nothing.
    @Test func buyingBeforeThePricesCameSaysTheStoreIsOutOfReach() async throws {
        let session = try session()
        await nothingOwned()
        let store = StoreManager()
        let unlocked = await store.purchase(.monthly)
        #expect(!unlocked)
        #expect(store.errorMessage == "Can't reach the App Store")
        #expect(store.tier == .free)
        #expect(session.allTransactions().isEmpty, "nothing was bought")
    }

    /// Restore when the App Store can't be asked: with nothing bought it says it failed (never "No purchases"); with Pro already on
    /// the iPhone, Pro is back all the same. The test store reports a simulated network error as `systemError`, not the network
    /// error a real one is, so which words are said is `StoreErrorMessageTests`' to check.
    @Test func restoringOfflineSaysWhyUnlessProIsAlreadyHere() async throws {
        let session = try session()
        await nothingOwned()
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .appStoreSync)
        let store = StoreManager()
        let withNothing = await store.restore()
        try await session.buyProduct(identifier: ProPlan.annual.productID)
        await refresh(store, until: .subscriber)
        let withPro = await store.restore()
        try await session.setSimulatedError(nil, forAPI: .appStoreSync)
        if case .failed = withNothing {} else { Issue.record("With nothing bought and no App Store, restore said \(withNothing)") }
        #expect(withPro == .restored)
        #expect(store.tier == .subscriber)
    }
}
