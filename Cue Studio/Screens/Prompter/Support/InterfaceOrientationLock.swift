//
//  InterfaceOrientationLock.swift
//  Cue Studio
//

import ObjectiveC
import SwiftUI
import UIKit

/// Holds the interface's orientation while a take counts down and records: the file keeps the orientation the take started in, so the
/// recorder must too (turned mid-take, the text would reflow and the line land on other words). UIKit's way since iPadOS 26 is a view
/// controller's `prefersInterfaceOrientationLocked` (TN3192: "camera apps may need to lock orientation during photo or video capture"),
/// honored while the scene fills the screen. SwiftUI's hosting controllers don't expose it, so the controllers on screen (the window's root
/// and what it presents) answer from `isLocked`; unlocked they answer `false`, UIKit's default. The iPhone's recorder is upright only, so
/// there it changes nothing.
@MainActor
enum InterfaceOrientationLock {
    /// What every controller that answers for the scene says now.
    private(set) static var isLocked = false
    /// The controller classes already answering from `isLocked`.
    private static var answering: Set<ObjectIdentifier> = []

    /// Locks (or releases) the orientation of `window`'s scene.
    static func set(_ locked: Bool, in window: UIWindow?) {
        guard locked != isLocked else { return }
        isLocked = locked
        var controller = window?.rootViewController
        while let current = controller {
            answer(for: type(of: current))
            current.setNeedsUpdateOfPrefersInterfaceOrientationLocked()
            controller = current.presentedViewController
        }
    }

    /// Makes `controllerClass` answer `prefersInterfaceOrientationLocked` from `isLocked`.
    private static func answer(for controllerClass: UIViewController.Type) {
        let key = ObjectIdentifier(controllerClass)
        guard !answering.contains(key) else { return }
        answering.insert(key)
        let selector = #selector(getter: UIViewController.prefersInterfaceOrientationLocked)
        let block: @convention(block) (UIViewController) -> Bool = { _ in
            MainActor.assumeIsolated { InterfaceOrientationLock.isLocked }
        }
        class_replaceMethod(controllerClass, selector, imp_implementationWithBlock(block), "B@:")
        // A container (SwiftUI's hosting controllers) may hand the question to a child that doesn't know: the controller answers itself.
        let child = #selector(getter: UIViewController.childForInterfaceOrientationLock)
        let selfAnswers: @convention(block) (UIViewController) -> UIViewController? = { _ in nil }
        class_replaceMethod(controllerClass, child, imp_implementationWithBlock(selfAnswers), "@@:")
    }
}
