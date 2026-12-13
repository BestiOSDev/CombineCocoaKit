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
    static let barButtonItemSettersSwizzled = AssociateKey<Bool>()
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
        guard let forwardAction else { return }
        if let forwardTarget, forwardTarget !== self {
            if forwardTarget.responds(to: forwardAction) {
                _ = forwardTarget.perform(forwardAction, with: item)
            }
        } else if forwardTarget == nil {
            // target 为空时走响应者链。
            UIApplication.shared.sendAction(forwardAction, to: nil, from: item, for: nil)
        }
    }

    deinit {
        subject.send(completion: .finished)
    }

    /// 拦截后续的 `setTarget:` / `setAction:`，把外部赋值记到 forward 上，
    /// 避免覆盖内部的 tap target。
    func beginInterceptingAssignments() {
        guard let item else { return }
        let setTarget = #selector(setter: UIBarButtonItem.target)
        let setAction = #selector(setter: UIBarButtonItem.action)

        let setTargetBlock: @convention(block) (UIBarButtonItem, AnyObject?) -> Void = { object, target in
            if let tap = object.cx.getAssociated(for: AssociateKeys.barButtonItemTapTarget) {
                tap.forwardTarget = target
                return
            }
            Self.invokeSuperSetter(of: object, selector: setTarget, value: target)
        }
        let setActionBlock: @convention(block) (UIBarButtonItem, Selector) -> Void = { object, action in
            if let tap = object.cx.getAssociated(for: AssociateKeys.barButtonItemTapTarget) {
                tap.forwardAction = action
                return
            }
            Self.invokeSuperActionSetter(of: object, selector: setAction, action: action)
        }

        item.swizzle(
            (setTarget, setTargetBlock as Any),
            (setAction, setActionBlock as Any),
            key: AssociateKeys.barButtonItemSettersSwizzled
        )
    }

    private static func invokeSuperSetter(of object: UIBarButtonItem, selector: Selector, value: AnyObject?) {
        guard let superclass = class_getSuperclass(object_getClass(object)!) else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
        let imp = unsafeBitCast(class_getMethodImplementation(superclass, selector), to: Setter.self)
        imp(object, selector, value)
    }

    private static func invokeSuperActionSetter(of object: UIBarButtonItem, selector: Selector, action: Selector) {
        guard let superclass = class_getSuperclass(object_getClass(object)!) else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, Selector) -> Void
        let imp = unsafeBitCast(class_getMethodImplementation(superclass, selector), to: Setter.self)
        imp(object, selector, action)
    }

    static func shared(for item: UIBarButtonItem) -> UIBarButtonItemTapTarget {
        if let existing = item.cx.getAssociated(for: AssociateKeys.barButtonItemTapTarget) {
            return existing
        }
        let target = UIBarButtonItemTapTarget(item: item)
        item.cx.setAssociated(target, for: AssociateKeys.barButtonItemTapTarget)
        target.beginInterceptingAssignments()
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
