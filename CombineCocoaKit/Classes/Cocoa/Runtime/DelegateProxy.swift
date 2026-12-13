import Combine
import Foundation

class DelegateProxy<Delegate: NSObjectProtocol>: NSObject {
    weak var forwardee: Delegate? {
        didSet {
            originalSetter(self)
        }
    }

    var interceptedSelectors: Set<Selector> = []

    /// 每个被拦截 selector 对应一个 Subject。
    ///
    /// 旧实现依赖对 Proxy 实例做 ISA Swizzle + 消息转发（_objc_msgForward）
    /// 来截获回调，再由 Proxy 的具体方法转发给 `forwardee`。这条链路要求
    /// UIKit 的每一次回调都经过 `forwardInvocation:`，且 `responds(to:)`
    /// 会因为 Proxy 类自身实现了方法而误报，最终表现为外部 delegate 与
    /// Publisher 只有一个能收到回调，甚至在同一控件需要两个 Proxy 时崩溃。
    ///
    /// 现在改为显式分发：Proxy 的具体 delegate 方法被 UIKit 直接调用后，
    /// 先向 Subject 发送事件（Publisher 收到），再转发给 `forwardee`
    /// （外部 delegate 收到），两者天然同存。
    private var subjects: [Selector: PassthroughSubject<[Any?], Never>] = [:]

    private let lifetime: Lifetime
    private let originalSetter: (AnyObject) -> Void

    required init(lifetime: Lifetime, _ originalSetter: @escaping (AnyObject) -> Void) {
        self.lifetime = lifetime
        self.originalSetter = originalSetter
    }

    deinit {
        subjects.values.forEach { $0.send(completion: .finished) }
    }

    override func forwardingTarget(for selector: Selector!) -> Any? {
        // Proxy 自己实现了该方法时由自己处理；否则即使在拦截列表里也转发给外部 delegate，
        // 避免 responds(to:) 为 true 但没有实现、也没有转发目标时崩溃。
        if interceptedSelectors.contains(selector), super.responds(to: selector) {
            return nil
        }
        return forwardee
    }

    func intercept(_ selector: Selector) -> AnyPublisher<(), Never> {
        return subject(for: selector).map { _ in () }
            .take(while: self.lifetime).eraseToAnyPublisher()
    }

    func intercept(_ selector: Selector) -> AnyPublisher<[Any?], Never> {
        return subject(for: selector)
            .take(while: self.lifetime).eraseToAnyPublisher()
    }

    private func subject(for selector: Selector) -> PassthroughSubject<[Any?], Never> {
        interceptedSelectors.insert(selector)
        // 重新设置一次真实 delegate，刷新 UIKit 在设置 delegate 时
        // 缓存的 respondsToSelector 结果。
        originalSetter(self)
        if let subject = subjects[selector] {
            return subject
        }
        let subject = PassthroughSubject<[Any?], Never>()
        subjects[selector] = subject
        return subject
    }

    /// 由 Proxy 的具体 delegate 方法调用：先把事件发给 Publisher 订阅者。
    /// 调用方随后应把同一回调转发给 `forwardee`。
    func notifyIntercepted(_ selector: Selector, arguments: [Any?] = []) {
        subjects[selector]?.send(arguments)
    }

    override func responds(to selector: Selector!) -> Bool {
        if interceptedSelectors.contains(selector) {
            return super.responds(to: selector) || (forwardee?.responds(to: selector) ?? false)
        }

        // 有外部 delegate 时，只声称外部 delegate 真正实现的方法。
        // 否则 UIKit 会以为 Proxy 实现了诸如 heightForRowAt 之类有返回值
        // 的方法，即使外部 delegate 并没有实现，从而改变控件默认行为。
        if let forwardee = forwardee {
            return forwardee.responds(to: selector)
        }

        return super.responds(to: selector)
    }
}

/// 按 setter 选择器缓存 swizzle 标记，避免不同 setter 共用同一个关联键。
private enum DelegateSetterSwizzleKeys {
    private static var storage: [String: AssociateKey<Bool>] = [:]
    private static let lock = NSRecursiveLock()

    static func key(for setter: Selector) -> AssociateKey<Bool> {
        let name = NSStringFromSelector(setter)
        lock.lock()
        defer { lock.unlock() }
        if let existing = storage[name] {
            return existing
        }
        let created = AssociateKey<Bool>()
        storage[name] = created
        return created
    }
}

extension DelegateProxy {
    // FIXME: This is a workaround to a compiler issue, where any use of `Self`
    //        through a protocol would result in the following error messages:
    //        1. PHI node operands are not the same type as the result!
    //        2. LLVM ERROR: Broken function found, compilation aborted!
    static func proxy<P: DelegateProxy<Delegate>>(
        for instance: NSObject,
        setter: Selector,
        getter: Selector
    ) -> P {
        return _proxy(for: instance, setter: setter, getter: getter) as! P
    }

    private static func _proxy(
        for instance: NSObject,
        setter: Selector,
        getter: Selector
    ) -> AnyObject {
        return Global.sync(instance) {
            let key = AssociateKey<AnyObject>(setter.delegateProxyAlias)

            if let proxy = instance.cx.getAssociated(for: key) {
                return proxy
            }

            let superclass: AnyClass = class_getSuperclass(swizzleClass(instance))!

            let invokeSuperSetter: @convention(c) (NSObject, AnyClass, Selector, AnyObject?) -> Void = { object, superclass, selector, delegate in
                typealias Setter = @convention(c) (NSObject, Selector, AnyObject?) -> Void
                let impl = class_getMethodImplementation(superclass, selector)
                unsafeBitCast(impl, to: Setter.self)(object, selector, delegate)
            }

            let newSetterImpl: @convention(block) (NSObject, AnyObject?) -> Void = { object, delegate in
                if let proxy = object.cx.getAssociated(for: key) as! DelegateProxy<Delegate>? {
                    proxy.forwardee = (delegate as! Delegate?)
                } else {
                    invokeSuperSetter(object, superclass, setter, delegate)
                }
            }

            // 每个 setter 使用独立关联键。同一个对象上的第二个 delegate 槽位
            // 不能因为第一个 setter 已经 swizzle 过就被跳过。
            instance.swizzle((setter, newSetterImpl), key: DelegateSetterSwizzleKeys.key(for: setter))

            // As Objective-C classes may cache the information of their delegate at
            // the time the delegates are set, the information has to be "flushed"
            // whenever the proxy forwardee is replaced or a selector is intercepted.
            let proxy = self.init(lifetime: Lifetime.of(instance)) { [weak instance] proxy in
                guard let instance = instance else { return }
                invokeSuperSetter(instance, superclass, setter, proxy)
            }

            typealias Getter = @convention(c) (NSObject, Selector) -> AnyObject?
            let getterImpl: IMP = class_getMethodImplementation(object_getClass(instance), getter)!
            let original = unsafeBitCast(getterImpl, to: Getter.self)(instance, getter) as! Delegate?

            // `proxy.forwardee` would invoke the original setter regardless of
            // `original` being `nil` or not.
            proxy.forwardee = original

            // The proxy must be associated after it is set as the target, since
            // `base` may be an isa-swizzled instance that is using the injected
            // setters above.
            instance.cx.setAssociated(proxy, for: key)

            return proxy
        }
    }
}
