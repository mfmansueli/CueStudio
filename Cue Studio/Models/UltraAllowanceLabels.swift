//
//  UltraAllowanceLabels.swift
//  Cue Studio
//

import Foundation

/// Ultra AI's scripts left (`UltraAllowance`), as each place says it: the writer chip's menu, the permission sheet and the Profile's plan card. The
/// free scripts are counted "2 of 3". On Pro, the month's and the free ones still unused are said apart ("28 left this month · 3 free"; owner,
/// 17/12/2026): the free ones are spent first and never run out with the month, so one number for both read as the month's 30 not moving.
nonisolated enum UltraAllowanceLabels {
    /// The writer chip's menu: "Ultra AI · 2 of 3 free left", "Ultra AI · 28 left this month · 3 free".
    static func menu(_ allowance: UltraAllowance) -> String {
        guard allowance.membership == .paid else {
            return String(localized: "Ultra AI · \(allowance.freeLeft) of \(allowance.freeTotal) free left")
        }
        let month = String(localized: "Ultra AI · \(allowance.monthLeft) left this month")
        return allowance.freeLeft > 0 ? month + " · " + String(localized: "\(allowance.freeLeft) free") : month
    }

    /// Under the permission sheet's title.
    static func consent(_ allowance: UltraAllowance) -> String {
        if allowance.membership == .paid {
            let month = String(localized: "\(allowance.monthLeft) scripts left this month.")
            return allowance.freeLeft > 0 ? month + " " + String(localized: "Plus \(allowance.freeLeft) free scripts.") : month
        }
        if allowance.freeLeft == UsagePolicy.freeUltraScripts, allowance.bonus == 0 {
            return String(localized: "Your first \(UsagePolicy.freeUltraScripts) scripts are free.")
        }
        return String(localized: "\(allowance.freeLeft) of \(allowance.freeTotal) free scripts left.")
    }

    /// The Profile's plan card, in its mono line.
    static func plan(_ allowance: UltraAllowance) -> String {
        guard allowance.membership == .paid else {
            return String(localized: "ULTRA AI · \(allowance.freeLeft) OF \(allowance.freeTotal) FREE LEFT")
        }
        let month = String(localized: "ULTRA AI · \(allowance.monthLeft) LEFT THIS MONTH")
        return allowance.freeLeft > 0 ? month + " · " + String(localized: "\(allowance.freeLeft) FREE") : month
    }

    /// How full the plan card's bar is: of the free ones, or on Pro of the month's alone, so it moves with each script of the month.
    static func fraction(_ allowance: UltraAllowance) -> Double {
        guard allowance.membership == .paid else { return Double(allowance.freeLeft) / Double(max(1, allowance.freeTotal)) }
        return Double(allowance.monthLeft) / Double(UsagePolicy.proUltraScriptsPerMonth)
    }
}
