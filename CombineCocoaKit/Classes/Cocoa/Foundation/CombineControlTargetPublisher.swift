//
//  CombineControlTargetPublisher.swift
//  CombineCocoaKit
//
//  Created by dongzb01 on 2022/7/28.
//

import Foundation
import Combine

extension Publishers {

    /// Publisher for target-action controls (`UIControl`, `UIGestureRecognizer`, …).
    /// Each subscription installs its own target and removes it on cancel.
    @available(iOS 13.0, *)
    struct CombineControlTargetPublisher<Control: AnyObject>: Publisher {
        typealias Output = Control
        typealias Failure = Never

        private let control: Control
        private let addTargetAction: (Control, AnyObject, Selector) -> Void
        private let removeTargetAction: (Control?, AnyObject, Selector) -> Void

        init(
            control: Control,
            addTargetAction: @escaping (Control, AnyObject, Selector) -> Void,
            removeTargetAction: @escaping (Control?, AnyObject, Selector) -> Void
        ) {
            self.control = control
            self.addTargetAction = addTargetAction
            self.removeTargetAction = removeTargetAction
        }

        func receive<S>(subscriber: S) where S: Subscriber, Failure == S.Failure, Output == S.Input {
            let subscription = TargetActionSubscription(
                subscriber: subscriber,
                control: control,
                addTargetAction: addTargetAction,
                removeTargetAction: removeTargetAction
            )
            subscriber.receive(subscription: subscription)
        }
    }
}

@available(iOS 13.0, *)
private final class TargetActionSubscription<S: Subscriber, Control: AnyObject>: Subscription where S.Input == Control, S.Failure == Never {
    private var subscriber: S?
    private weak var control: Control?
    private var demand = Subscribers.Demand.none
    private let target = CombineControlTarget()
    private let removeTargetAction: (Control?, AnyObject, Selector) -> Void
    private var cancelled = false

    init(
        subscriber: S,
        control: Control,
        addTargetAction: (Control, AnyObject, Selector) -> Void,
        removeTargetAction: @escaping (Control?, AnyObject, Selector) -> Void
    ) {
        self.subscriber = subscriber
        self.control = control
        self.removeTargetAction = removeTargetAction
        target.callback = { [weak self] in
            self?.emit()
        }
        addTargetAction(control, target, target.action)
    }

    func request(_ demand: Subscribers.Demand) {
        self.demand += demand
    }

    func cancel() {
        guard !cancelled else { return }
        cancelled = true
        removeTargetAction(control, target, target.action)
        target.callback = nil
        subscriber = nil
        control = nil
    }

    deinit {
        cancel()
    }

    private func emit() {
        guard demand > 0, let control, let subscriber else { return }
        demand -= 1
        demand += subscriber.receive(control)
    }
}
