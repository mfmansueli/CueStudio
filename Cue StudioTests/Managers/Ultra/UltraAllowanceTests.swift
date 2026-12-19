//
//  UltraAllowanceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Ultra AI's scripts (owner, 29/10 and 30/10/2026): three free ones for everyone; thirty a month more with Pro; the
/// free ones are spent first; a script is counted only once written; the preview's counts and the invitation to try it.
@MainActor
@Suite("Ultra AI allowance")
struct UltraAllowanceTests {
    /// The creator's plan and the date, changed as a test goes on.
    private final class Plan {
        var membership = UltraAllowance.Membership.free
        var now = TestData.now
    }

    @Test func everyoneGetsThreeFreeAndProAddsThirtyAMonth() {
        #expect(UltraAllowance(membership: .free, freeUsed: 0, monthUsed: 0).left == 3)
        #expect(UltraAllowance(membership: .paid, freeUsed: 0, monthUsed: 0).left == 33)
        #expect(UltraAllowance(membership: .paid, freeUsed: 3, monthUsed: 30).left == 0)
        #expect(UltraAllowance(membership: .free, freeUsed: 9, monthUsed: 0).left == 0)
    }

    @Test func theFreeOnesAreSpentFirst() {
        var allowance = UltraAllowance(membership: .paid, freeUsed: 2, monthUsed: 0)
        allowance = allowance.spending()
        #expect(allowance.freeUsed == 3 && allowance.monthUsed == 0)
        allowance = allowance.spending()
        #expect(allowance.freeUsed == 3 && allowance.monthUsed == 1 && allowance.left == 29)
    }

    @Test func nothingLeftStaysNothingLeft() {
        let used = UltraAllowance(membership: .free, freeUsed: 3, monthUsed: 0)
        #expect(used.spending() == used)
    }

    /// The server counted a free plan with none left; the creator buys Pro: Pro's scripts show at once, not the free plan's "none left",
    /// and the server is asked again before the next script.
    @Test func aServerCountForTheFreePlanGivesWayOnceTheCreatorBuysPro() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let plan = Plan()
        let service = UltraAllowanceService(defaults: defaults.defaults, membership: { plan.membership }, now: { plan.now })
        service.server = UltraAllowance(membership: .free, freeUsed: 3, monthUsed: 0)
        #expect(service.left == 0 && !service.serverIsStale)
        plan.membership = .paid
        #expect(service.serverIsStale)
        #expect(service.left == 33, "this iPhone's count for Pro until the server answers again")
        service.server = UltraAllowance(membership: .paid, freeUsed: 3, monthUsed: 0)
        #expect(service.left == 30 && !service.serverIsStale)
    }

    /// Pro's month turned while Cue stayed open: the server's count from last month (none left) no longer says none, and the server is
    /// asked again before the next script (QA 15/12/2026: Ultra AI stayed "used up" into the new month until iOS closed Cue).
    @Test func lastMonthsServerCountGivesWayInANewMonth() throws {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let plan = Plan()
        plan.membership = .paid
        plan.now = try #require(Self.utc.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 12)))
        let service = UltraAllowanceService(defaults: defaults.defaults, membership: { plan.membership }, now: { plan.now })
        service.server = UltraAllowance(membership: .paid, freeUsed: 3, monthUsed: 30)
        #expect(service.left == 0 && !service.serverIsStale)
        plan.now = try #require(Self.utc.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12)))
        #expect(service.serverIsStale)
        #expect(service.left > 0)
    }

    /// Pro's month is the server's (`ultraMetering`): the Gregorian calendar month in UTC, whatever the iPhone's calendar or time zone (QA
    /// 15/12/2026: an iPhone on the Islamic calendar, or hours away from UTC, started this iPhone's month on another day). Half an hour before
    /// the UTC month turns, an iPhone east of UTC is already in the next month on its own clock (one on UTC can't tell the two apart).
    @Test func theMonthIsTheServersGregorianMonthInUTC() throws {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let plan = Plan()
        plan.membership = .paid
        plan.now = try #require(Self.utc.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 12)))
        let service = UltraAllowanceService(defaults: defaults.defaults, membership: { plan.membership }, now: { plan.now })
        for _ in 0..<4 { service.spend() }
        #expect(service.left == 29, "the three free ones, then one of the month")
        let monthStart = try #require(Self.utc.date(from: DateComponents(year: 2026, month: 12, day: 1)))
        let eastOfUTC = TimeZone.current.secondsFromGMT(for: monthStart) >= 0
        plan.now = monthStart.addingTimeInterval(eastOfUTC ? -1_800 : 1_800)
        let stillNovemberInUTC = Self.utc.component(.month, from: plan.now) == 11
        #expect(service.left == (stillNovemberInUTC ? 29 : 30))
    }

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test func theMembershipFollowsTheStore() {
        #expect(UltraAllowance.Membership(tier: .free) == .free)
        #expect(UltraAllowance.Membership(tier: .subscriber) == .paid)
    }

    @Test func thePreviewCountsWhatWasWrittenAndANewMonthBringsProsBack() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let plan = Plan()
        let service = UltraAllowanceService(defaults: defaults.defaults, membership: { plan.membership }, now: { plan.now })
        for _ in 0..<3 { service.spend() }
        #expect(service.left == 0)
        plan.membership = .paid
        #expect(service.left == 30)
        service.spend()
        #expect(service.left == 29)
        // Read again from the defaults: the count is kept.
        #expect(UltraAllowanceService(defaults: defaults.defaults, membership: { plan.membership }, now: { plan.now }).left == 29)
        plan.now = Calendar.current.date(byAdding: .month, value: 1, to: plan.now) ?? plan.now
        #expect(service.left == 30)
    }

    @Test func theLabGivesTheFreeOnesBack() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = UltraAllowanceService(defaults: defaults.defaults, membership: { .free })
        service.spend()
        service.spend()
        #expect(service.left == 1)
        service.resetPreview()
        #expect(service.left == 3)
        service.setFreeLeft(1)
        #expect(service.left == 1)
    }

    @Test func eachPlaceSaysWhatIsLeft() {
        let fresh = UltraAllowance(membership: .free, freeUsed: 0, monthUsed: 0)
        let used = UltraAllowance(membership: .free, freeUsed: 1, monthUsed: 0)
        let pro = UltraAllowance(membership: .paid, freeUsed: 3, monthUsed: 2)
        #expect(UltraAllowanceLabels.consent(fresh) == "Your first 3 scripts are free.")
        #expect(UltraAllowanceLabels.consent(used) == "2 of 3 free scripts left.")
        #expect(UltraAllowanceLabels.consent(pro) == "28 scripts left this month.")
        #expect(UltraAllowanceLabels.menu(used) == "Ultra AI · 2 of 3 free left")
        #expect(UltraAllowanceLabels.menu(pro) == "Ultra AI · 28 left this month")
        #expect(UltraAllowanceLabels.plan(used) == "ULTRA AI · 2 OF 3 FREE LEFT")
        #expect(UltraAllowanceLabels.plan(pro) == "ULTRA AI · 28 LEFT THIS MONTH")
    }

    /// Owner, 17/12/2026: two scripts on a new Pro and the count still said the month's 30. The free ones go first and never run out with the
    /// month, so they are said apart, and the bar follows the month's alone.
    @Test func proSaysTheMonthAndTheFreeOnesApart() {
        var pro = UltraAllowance(membership: .paid, freeUsed: 0, monthUsed: 0)
        #expect(UltraAllowanceLabels.menu(pro) == "Ultra AI · 30 left this month · 3 free")
        #expect(UltraAllowanceLabels.plan(pro) == "ULTRA AI · 30 LEFT THIS MONTH · 3 FREE")
        #expect(UltraAllowanceLabels.consent(pro) == "30 scripts left this month. Plus 3 free scripts.")
        pro = pro.spending().spending()
        #expect(UltraAllowanceLabels.menu(pro) == "Ultra AI · 30 left this month · 1 free")
        #expect(UltraAllowanceLabels.consent(pro) == "30 scripts left this month. Plus 1 free script.")
        #expect(UltraAllowanceLabels.fraction(pro) == 1)
        pro = pro.spending().spending()
        #expect(UltraAllowanceLabels.menu(pro) == "Ultra AI · 29 left this month")
        #expect(UltraAllowanceLabels.fraction(pro) == 29.0 / 30.0)
        let free = UltraAllowance(membership: .free, freeUsed: 1, monthUsed: 0)
        #expect(UltraAllowanceLabels.fraction(free) == 2.0 / 3.0)
    }

    // MARK: - Invitation

    @Test func theInvitationIsDueFromTheSecondUseUntilClosed() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let invite = UltraInviteService(defaults: defaults.defaults)
        #expect(!invite.isDue)
        invite.noteAIUse()
        #expect(invite.isDue)
        invite.close()
        #expect(!invite.isDue)
        // Closed in one place, closed in all: another screen reads the same.
        #expect(!UltraInviteService(defaults: defaults.defaults).isDue)
        invite.reopen()
        #expect(invite.isDue)
    }

    /// A device that can't run Apple Intelligence never uses it: Ultra AI, the only AI Cue can offer there, is invited from the first visit,
    /// and closing it still closes it.
    @Test func theInvitationIsDueFromTheStartWhereAppleIntelligenceCantRun() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let invite = UltraInviteService(defaults: defaults.defaults)
        invite.appleCantRunHere = { true }
        #expect(invite.isDue)
        invite.close()
        #expect(!invite.isDue)
        let other = TestDefaults()
        defer { other.tearDown() }
        let capable = UltraInviteService(defaults: other.defaults)
        capable.appleCantRunHere = { false }
        #expect(!capable.isDue)
    }

    @Test func theInvitationShowsOnlyWhereUltraIsOfferedNotAllowedAndWithScriptsLeft() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let consent = UltraConsentService(defaults: defaults.defaults)
        let invite = UltraInviteService(defaults: defaults.defaults)
        let allowance = UltraAllowanceService(defaults: defaults.defaults, membership: { .free })
        let budget = UltraCallBudget(defaults: defaults.defaults)
        let make = { (available: Bool) in
            UltraScriptService(isAvailable: available, consent: consent, budget: budget, allowance: allowance, invite: invite) { nil }
        }
        #expect(!make(true).showsInvite)
        make(true).noteAIUse()
        #expect(make(true).showsInvite)
        #expect(!make(false).showsInvite)
        allowance.setFreeLeft(0)
        #expect(!make(true).showsInvite)
        allowance.resetPreview()
        consent.grant()
        #expect(!make(true).showsInvite)
    }

    /// Invites on Pro (§60): five scripts per friend, kept with the free ones (they don't end with the month).
    @Test func scriptsInvitesEarnedAreFreeOnesThatOutliveTheMonth() {
        let allowance = UltraAllowance(membership: .paid, freeUsed: 3, monthUsed: 30, bonus: 5)
        #expect(allowance.freeTotal == 8)
        #expect(allowance.left == 5)
        #expect(UltraAllowanceLabels.plan(UltraAllowance(membership: .free, freeUsed: 1, monthUsed: 0, bonus: 5)) == "ULTRA AI · 7 OF 8 FREE LEFT")
    }
}
