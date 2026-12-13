//
//  UIBarButtonItem+Combine.swift
//  CombineCocoaKit
//
//  Created by dongzb01 on 2022/7/28.
//

import UIKit
import Combine

@available(iOS 13.0, *)
extension UIBarButtonItem: LCombineXCompatible { }

@available(iOS 13.0, *)
extension LCombineXWrapper where Base: UIBarButtonItem {

    /// 点击事件发布者。
    ///
    /// `UIBarButtonItem` 只有一对 `target` / `action`，因此通过关联对象挂载共享 Target，
    /// 支持多次订阅，并在触发时转发安装前已有的 `target` / `action`。
    @available(iOS 13.0, *)
    public var tapPublisher: AnyPublisher<UIBarButtonItem, Never> {
        UIBarButtonItemTapPublisher(item: self.base).eraseToAnyPublisher()
    }
}

// MARK: - Shared tap target (multi-subscribe safe)

private extension AssociateKeys {
    static let barButtonItemTapTarget = AssociateKey<UIBarButtonItemTapTarget>()
}

@available(iOS 13.0, *)
private final class UIBarButtonItemTapTarget: NSObject {
    private weak var item: UIBarButtonItem?
    private weak var forwardTarget: AnyObject?
    private var forwardAction: Selector?
    let subject = PassthroughSubject<UIBarButtonItem, Never>()

    init(item: UIBarButtonItem) {
        self.item = item
        self.forwardTarget = item.target as AnyObject?
        self.forwardAction = item.action
        super.init()
        item.target = self
        item.action = #selector(handleTap(_:))
    }

    @objc private func handleTap(_ sender: Any?) {
        guard let item = item else { return }
        subject.send(item)
        if let forwardTarget = forwardTarget,
           let forwardAction = forwardAction,
           forwardTarget.responds(to: forwardAction) {
            _ = forwardTarget.perform(forwardAction, with: item)
        }
    }

    deinit {
        subject.send(completion: .finished)
    }

    static func shared(for item: UIBarButtonItem) -> UIBarButtonItemTapTarget {
        if let existing = item.cx.getAssociated(for: AssociateKeys.barButtonItemTapTarget) {
            return existing
        }
        let target = UIBarButtonItemTapTarget(item: item)
        item.cx.setAssociated(target, for: AssociateKeys.barButtonItemTapTarget)
        return target
    }
}

@available(iOS 13.0, *)
private struct UIBarButtonItemTapPublisher: Publisher {
    typealias Output = UIBarButtonItem
    typealias Failure = Never

    let item: UIBarButtonItem

    func receive<S>(subscriber: S) where S: Subscriber, Failure == S.Failure, Output == S.Input {
        let target = UIBarButtonItemTapTarget.shared(for: item)
        target.subject.receive(subscriber: subscriber)
    }
}
