//
//  CombineControlTargetPublisher.swift
//  CombineCocoaKit
//
//  Created by dongzb01 on 2022/7/28.
//

import Foundation
import Combine

extension Publishers {

    /// Publisher for target-action style controls (`UIGestureRecognizer`, etc.).
    /// Each subscription installs its own target via `addTargetAction` and removes it on cancel.
    /// Mirrors `ControlEventPublisher`: `PassthroughSubject` + weak control, no Subject subclass.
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
            let subject = PassthroughSubject<Output, Failure>()
            let target = CombineControlTarget(
                control: control,
                addTargetAction: addTargetAction,
                removeTargetAction: removeTargetAction
            ) { control in
                subject.send(control)
            }

            subject
                .handleEvents(receiveCancel: {
                    target.cancel()
                })
                .receive(subscriber: subscriber)
        }
    }
}
