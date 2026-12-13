//
//  CombineControlTarget.swift
//  CombineCocoaKit
//
//  Created by dongzb01 on 2022/7/28.
//

import Foundation

/// ObjC target-action trampoline.
///
/// Non-generic: a generic `NSObject` subclass's `@objc` method is not reliably
/// visible to UIKit. `UIControl` / `UIGestureRecognizer` do not retain targets,
/// so the subscription must keep this object alive.
@available(iOS 13.0, *)
final class CombineControlTarget: NSObject {
    let action = #selector(handleAction)
    var callback: (() -> Void)?

    @objc private func handleAction() {
        callback?()
    }
}
