//
//  CombineControlTarget.swift
//  CombineCocoaKit
//
//  Created by dongzb01 on 2022/7/28.
//

#if canImport(Combine)

import Combine
import Foundation

/// Target-action bridge for controls that support `addTarget` / `removeTarget`
/// (e.g. `UIGestureRecognizer`). Holds the control weakly to avoid retain cycles.
@available(iOS 13.0, *)
final class CombineControlTarget<Control: AnyObject>: NSObject, Cancellable {
    private weak var control: Control?
    private let removeTargetAction: (Control?, AnyObject, Selector) -> Void
    private let action = #selector(handleAction)
    private var callback: ((Control) -> Void)?

    init(
        control: Control,
        addTargetAction: @escaping (Control, AnyObject, Selector) -> Void,
        removeTargetAction: @escaping (Control?, AnyObject, Selector) -> Void,
        callback: @escaping (Control) -> Void
    ) {
        self.control = control
        self.removeTargetAction = removeTargetAction
        self.callback = callback
        super.init()
        addTargetAction(control, self, action)
    }

    @objc private func handleAction() {
        guard let control = control, let callback = callback else { return }
        callback(control)
    }

    func cancel() {
        removeTargetAction(control, self, action)
        callback = nil
        control = nil
    }
}

#endif
