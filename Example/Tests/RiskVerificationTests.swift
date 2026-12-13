import Testing
import UIKit
import WebKit
import Combine
@testable import CombineCocoaKit
@testable import ExampleApp

// MARK: - 辅助测试类型

private final class DummyObject {
    let id = UUID()
}

private final class StepSubscriber<Input, Failure: Error>: Subscriber {
    let initialDemand: Subscribers.Demand
    private(set) var subscription: Subscription?
    private(set) var receivedValues: [Input] = []
    private(set) var receivedCompletion: Subscribers.Completion<Failure>?

    init(initialDemand: Subscribers.Demand) {
        self.initialDemand = initialDemand
    }

    func receive(subscription: Subscription) {
        self.subscription = subscription
        if initialDemand != .none {
            subscription.request(initialDemand)
        }
    }

    func receive(_ input: Input) -> Subscribers.Demand {
        receivedValues.append(input)
        return .none
    }

    func receive(completion: Subscribers.Completion<Failure>) {
        receivedCompletion = completion
    }

    func requestMore(_ demand: Subscribers.Demand) {
        subscription?.request(demand)
    }
}

private final class LeakCheckHost {
    var cancellables = Set<AnyCancellable>()
    let subject = PassthroughSubject<String, Never>()
    var text1: String = ""
    var text2: String = ""
}

private final class TwoWayBindViewModel {
    @Published var username: String = "PresetUser"
}

@objc private protocol FirstTestDelegate: NSObjectProtocol {
    @objc optional func didTriggerFirst()
}

@objc private protocol SecondTestDelegate: NSObjectProtocol {
    @objc optional func didTriggerSecond()
}

private final class DualDelegateControl: NSObject {
    // dynamic 让赋值走 ObjC setter。final Swift 类在同模块里会直接写 ivar，
    // 那样测不到 DelegateProxy 对 setter 的 swizzle。
    @objc dynamic weak var firstDelegate: FirstTestDelegate?
    @objc dynamic weak var secondDelegate: SecondTestDelegate?
}

private final class FirstTestDelegateProxy: DelegateProxy<FirstTestDelegate>, FirstTestDelegate {
    @objc func didTriggerFirst() {
        notifyIntercepted(#selector(FirstTestDelegate.didTriggerFirst))
        forwardee?.didTriggerFirst?()
    }
}

private final class SecondTestDelegateProxy: DelegateProxy<SecondTestDelegate>, SecondTestDelegate {
    @objc func didTriggerSecond() {
        notifyIntercepted(#selector(SecondTestDelegate.didTriggerSecond))
        forwardee?.didTriggerSecond?()
    }
}

private final class ExternalSecondDelegate: NSObject, SecondTestDelegate {
    var count = 0
    func didTriggerSecond() {
        count += 1
    }
}

private final class BarButtonTargetProbe: NSObject {
    var count = 0
    @objc func onTap(_ sender: Any?) {
        count += 1
    }
}

// MARK: - 风险实证测试套件

@Suite("CombineCocoaKit 潜在风险实证测试")
struct RiskVerificationTests {

    // -------------------------------------------------------------------------
    // 1. Publishers.Create 完成时未主动调用 cancelable.cancel()
    // -------------------------------------------------------------------------
    @Test("风险1a: Publishers.Create 返回非 AnyCancellable 的自定义 Cancellable 时，完成后永远不会调用 cancel()")
    func createPublisher_customCancellableNotCancelledOnCompletion() {
        final class CustomCleanup: Cancellable {
            var isCancelled = false
            func cancel() {
                isCancelled = true
            }
        }

        let cleanup = CustomCleanup()
        var completed = false

        // Publishers.Create 的签名是 (Subscriber) -> Cancellable
        let publisher = AnyPublisher<Int, Never>.create { subscriber in
            subscriber.send(42)
            subscriber.send(completion: .finished)
            return cleanup
        }

        let cancellable = publisher.sink(
            receiveCompletion: { _ in completed = true },
            receiveValue: { _ in }
        )
        _ = cancellable

        #expect(completed == true)
        // 如果返回的是自定义 Cancellable（不在 deinit 中自调 cancel），由于 Create.Subscription 完成时未调用 cancelable?.cancel()，isCancelled 会是 false！
        // 而如果返回 AnyCancellable，仅当下游 Sink 收到 completion 后立刻释放 Subscription 触发 AnyCancellable.deinit 时才会间接调用。
        #expect(cleanup.isCancelled == true, "Publishers.Create 完成时未调用 cancelable?.cancel()，非 AnyCancellable 实现的清理逻辑完全不会执行")
    }

    @Test("风险1b: Publishers.Create 若下游操作符持有 Subscription 未释放，AnyCancellable 在完成后也不会执行")
    func createPublisher_anyCancellableNotCalledWhenSubscriptionRetainedByDownstream() {
        var cleanupCalled = false
        // StepSubscriber 会持有 self.subscription 引用（许多自定义 Subscriber 的常见做法）
        let subscriber = StepSubscriber<Int, Never>(initialDemand: .unlimited)

        let publisher = AnyPublisher<Int, Never>.create { sub in
            sub.send(1)
            sub.send(completion: .finished)
            return AnyCancellable {
                cleanupCalled = true
            }
        }

        publisher.subscribe(subscriber)

        #expect(subscriber.receivedCompletion != nil)
        #expect(cleanupCalled == true, "当下游 Subscriber 仍持有 Subscription 引用时，即使 Create 已发送 .finished，AnyCancellable 也不会执行清理")
    }

    // -------------------------------------------------------------------------
    // 2. DemandBuffer 背压下收到 completion 会提前清空剩余未消费的 buffer
    // -------------------------------------------------------------------------
    @Test("风险2: DemandBuffer 在分批请求 (.max(1)) 且上游已完成时，丢弃缓冲区剩余元素")
    func demandBuffer_backpressureDropsRemainingBufferOnCompletion() {
        let subscriber = StepSubscriber<Int, Never>(initialDemand: .max(1))

        let publisher = AnyPublisher<Int, Never>.create { sub in
            sub.send(1)
            sub.send(2)
            sub.send(3)
            sub.send(completion: .finished)
            return AnyCancellable {}
        }

        publisher.subscribe(subscriber)
        // 此时由于 initialDemand 是 .max(1)，如果存在该 Bug，在消费了 1 之后就会把 [2, 3] 清空并立即发送 .finished
        subscriber.requestMore(.max(1))
        subscriber.requestMore(.max(1))

        #expect(subscriber.receivedValues == [1, 2, 3], "DemandBuffer 在收到 completion 时未检查 buffer.isEmpty，直接清空了尚未按需消费的元素 \(subscriber.receivedValues)")
    }

    // -------------------------------------------------------------------------
    // 3. CurrentValueRelay 取消订阅后 subscriptions 数组泄漏 & 错误向已取消下游发 .finished
    // -------------------------------------------------------------------------
    @Test("风险3a: CurrentValueRelay 取消订阅后未从 subscriptions 数组移除导致内存泄漏")
    func currentValueRelay_cancelLeaksSubscriptionInArray() {
        let relay = CurrentValueRelay<Int>(value: 0)

        for _ in 0..<5 {
            let c = relay.sink { _ in }
            c.cancel()
        }

        let mirror = Mirror(reflecting: relay)
        let subscriptionsCount = mirror.children
            .first { $0.label == "subscriptions" }
            .flatMap { Mirror(reflecting: $0.value).children.count } ?? -1

        #expect(subscriptionsCount == 0, "CurrentValueRelay 取消 5 次订阅后，内部 subscriptions 数组仍残留 \(subscriptionsCount) 个 Subscription 实例")
    }

    @Test("风险3b: CurrentValueRelay 在下游调用 cancel() 时违反 Combine 规范向已取消订阅者发送 .finished")
    func currentValueRelay_cancelSendsUnexpectedFinishedToSubscriber() {
        let relay = CurrentValueRelay<Int>(value: 10)
        let subscriber = StepSubscriber<Int, Never>(initialDemand: .unlimited)

        relay.subscribe(subscriber)
        subscriber.subscription?.cancel()

        // Combine 规范：调用 Subscription.cancel() 后绝不能再向 Subscriber 发送 receive(completion:)
        #expect(subscriber.receivedCompletion == nil, "CurrentValueRelay.Subscription.cancel() 内部调用了 forceFinish()，导致向已取消的下游发送了 \(String(describing: subscriber.receivedCompletion))")
    }

    // -------------------------------------------------------------------------
    // 4. PassthroughRelay 取消订阅后 subscriptions 数组泄漏 & deinit 未释放 sink
    // -------------------------------------------------------------------------
    @Test("风险4: PassthroughRelay 取消订阅后未从 subscriptions 数组移除导致内存泄漏")
    func passthroughRelay_cancelLeaksSubscriptionInArray() {
        let relay = PassthroughRelay<Int>()

        for _ in 0..<5 {
            let c = relay.sink { _ in }
            c.cancel()
        }

        let mirror = Mirror(reflecting: relay)
        let subscriptionsCount = mirror.children
            .first { $0.label == "subscriptions" }
            .flatMap { Mirror(reflecting: $0.value).children.count } ?? -1

        #expect(subscriptionsCount == 0, "PassthroughRelay 取消 5 次订阅后，内部 subscriptions 数组仍残留 \(subscriptionsCount) 个 Subscription 实例")
    }

    // -------------------------------------------------------------------------
    // 5. ReplaySubject 在完成后新订阅仍被加入 subscriptions 数组且无法移除
    // -------------------------------------------------------------------------
    @Test("风险5: ReplaySubject 完成后新订阅者的 Subscription 仍被追加到 subscriptions 数组中泄漏")
    func replaySubject_subscribeAfterCompletionLeaksSubscription() {
        let subject = ReplaySubject<Int, Never>(bufferSize: 2)
        subject.send(1)
        subject.send(completion: .finished)

        #expect(subject.subscriptions.isEmpty)

        var received: [Int] = []
        var completed = false
        let c = subject.sink(
            receiveCompletion: { _ in completed = true },
            receiveValue: { received.append($0) }
        )
        _ = c

        #expect(received == [1])
        #expect(completed == true)
        #expect(subject.subscriptions.isEmpty, "ReplaySubject 已完成后被订阅，Subscription 仍残留在 subscriptions 中 (count = \(subject.subscriptions.count))")
    }

    // -------------------------------------------------------------------------
    // 6. RemoveAllDuplicates 多订阅者共享同一个 seen 集合导致状态污染
    // -------------------------------------------------------------------------
    @Test("风险6: RemoveAllDuplicates 多个订阅者共享同一个 seen 集合导致后续订阅者收不到数据")
    func removeAllDuplicates_multipleSubscribersShareSeenState() {
        let hashablePub = [1, 2, 1, 3].publisher.removeAllDuplicates()

        var sub1Values: [Int] = []
        var sub2Values: [Int] = []

        _ = hashablePub.sink { sub1Values.append($0) }
        _ = hashablePub.sink { sub2Values.append($0) }

        #expect(sub1Values == [1, 2, 3])
        #expect(sub2Values == [1, 2, 3], "第二个订阅者收到的值为 \(sub2Values)，因为 seen 集合在操作符构造时创建而非按订阅隔离")
    }

    // -------------------------------------------------------------------------
    // 7. AssignToMany (l_assign2 / l_assign3) 强引用目标对象导致循环引用泄漏
    // -------------------------------------------------------------------------
    @Test("风险7: l_assign2 强捕获绑定对象导致宿主持有 cancellables 时发生循环引用内存泄漏")
    func assignToMany_retainsTargetCausingMemoryLeak() {
        weak var weakHost: LeakCheckHost?

        do {
            let host = LeakCheckHost()
            weakHost = host
            host.subject
                .l_assign2(to: \.text1, on: host, and: \.text2, on: host)
                .store(in: &host.cancellables)
            host.subject.send("hello")
        }

        #expect(weakHost == nil, "LeakCheckHost 在离开作用域后未释放，l_assign2 强引用了绑定目标导致循环引用")
    }

    // -------------------------------------------------------------------------
    // 8. UIView.lx.twoBind：UIView 本身漏写 LCombineXCompatible，且 twoBind 并非双向绑定且强引用视图
    // -------------------------------------------------------------------------
    @Test("风险8a: UIView+Combine 扩展了 Base: UIView，但 UIView 本身漏写了 LCombineXCompatible 协议声明")
    @MainActor
    func uiView_missingLCombineXCompatibleConformance() {
        let plainView: Any = UIView()
        let conforms = plainView is LCombineXCompatible
        #expect(conforms == true, "UIView 本身未声明遵循 LCombineXCompatible，导致普通 UIView 无法访问 .lx.twoBind")
    }

    @Test("风险8b: twoBind 强引用视图对象，且修改视图属性无法反向同步到 Published")
    @MainActor
    func uiViewTwoBind_isOneWayAndStronglyRetainsView() {
        final class StateBox {
            @Published var value: Float = 0.2
        }
        let state = StateBox()
        weak var weakSlider: UISlider?
        var cancellable: AnyCancellable?

        do {
            let slider = UISlider()
            weakSlider = slider
            cancellable = slider.lx.twoBind(keyPath: \.value, to: state.$value)
            // 尝试从视图侧修改属性，看是否如注释所说“双向绑定”
            slider.value = 0.9
            slider.sendActions(for: .valueChanged)
        }

        _ = cancellable
        #expect(weakSlider == nil, "twoBind 内部直接调用 assign(to:on:)，强持有了视图导致无法释放")
        #expect(state.value == 0.9, "twoBind 注释声称双向绑定，但实际上只是单向 assign，修改视图属性不会更新 @Published")
    }

    // -------------------------------------------------------------------------
    // 9. <-> 双向绑定：控件默认空值覆盖 ViewModel 初始值 & cancel() 只取消单向
    // -------------------------------------------------------------------------
    @Test("风险9a: <-> 双向绑定瞬间，UITextField 的空字符串覆盖了 @Published 的非空初始值")
    @MainActor
    func twoWayBindOperator_overwritesPublishedInitialValueWithEmptyControlValue() {
        let vm = TwoWayBindViewModel()
        #expect(vm.username == "PresetUser")

        let textField = UITextField() // 默认 text 为 ""
        let c = (textField.lx.value <-> vm.$username)
        _ = c

        #expect(vm.username == "PresetUser", "<-> 绑定后 vm.username 被空 textField 同步覆盖成了 '\(vm.username)'")
    }

    @Test("风险9b: <-> 双向绑定返回的 AnyCancellable 调用 cancel() 后，控件到 @Published 的绑定仍未断开")
    @MainActor
    func twoWayBindOperator_cancelOnlyStopsOneDirection() {
        let vm = TwoWayBindViewModel()
        let textField = UITextField()
        let c = (textField.lx.value <-> vm.$username)

        // 取消双向绑定
        c.cancel()

        // 取消后在控件侧输入新内容并发送事件
        textField.text = "ModifiedAfterCancel"
        textField.sendActions(for: .editingChanged)

        #expect(vm.username != "ModifiedAfterCancel", "调用 cancel() 后，修改 textField 依然改变了 vm.username（因为 a.assign(to: &b) 无法通过返回的 AnyCancellable 取消）")
    }

    // -------------------------------------------------------------------------
    // 10. UIControl.lx.controlProperty 访问即安装 Target 且 cancel() 无法移除 Target
    // -------------------------------------------------------------------------
    @Test("风险10: UIControl.lx.controlProperty 在外部取消订阅后仍不移除控件上的 Target")
    @MainActor
    func controlProperty_doesNotRemoveTargetWhenSubscriptionCancelled() {
        let textField = UITextField()
        #expect(textField.allTargets.isEmpty)

        // 订阅并立即取消 3 次
        for _ in 0..<3 {
            let c = textField.lx.value.sink { _ in }
            c.cancel()
        }

        #expect(textField.allTargets.isEmpty, "取消全部订阅后，textField.allTargets 中仍残留了 \(textField.allTargets.count) 个未释放的 Target")
    }

    // -------------------------------------------------------------------------
    // 11. TakeWhileLifetime 初始化即无条件订阅上游，且下游 cancel() 无法取消上游
    // -------------------------------------------------------------------------
    @Test("风险11: TakeWhileLifetime 在下游 cancel() 时不会取消上游订阅")
    func takeWhileLifetime_downstreamCancelDoesNotCancelUpstream() {
        let lifetimeOwner = NSObject()
        var upstreamSubscribed = false
        var upstreamCancelled = false

        let upstream = PassthroughSubject<Int, Never>()
            .handleEvents(
                receiveSubscription: { _ in upstreamSubscribed = true },
                receiveCancel: { upstreamCancelled = true }
            )

        let tracked = upstream.take(whileLifetimeOf: lifetimeOwner)
        // 尚未订阅 tracked，检查是否已经提前订阅了 upstream
        let subscribedBeforeSink = upstreamSubscribed

        let c = tracked.sink { _ in }
        c.cancel()

        #expect(subscribedBeforeSink == false, "TakeWhileLifetime 在下游尚未 sink 时就提前订阅了上游")
        #expect(upstreamCancelled == true, "下游调用 cancel() 后，TakeWhileLifetime 未能取消上游订阅")
        _ = lifetimeOwner
    }

    // -------------------------------------------------------------------------
    // 12. DelegateProxy 同一实例两个不同 Delegate 属性共用 AssociateKeys.isSwizzled
    // -------------------------------------------------------------------------
    @Test("风险12: DelegateProxy 共用单一 isSwizzled 关联键，导致同一对象的第二个 Delegate 属性 setter 未被 swizzle")
    @MainActor
    func delegateProxy_sharedIsSwizzledKeyBreaksSecondDelegateSlot() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let control = DualDelegateControl()

        let firstProxy: FirstTestDelegateProxy = .proxy(
            for: control,
            setter: #selector(setter: control.firstDelegate),
            getter: #selector(getter: control.firstDelegate)
        )
        let secondProxy: SecondTestDelegateProxy = .proxy(
            for: control,
            setter: #selector(setter: control.secondDelegate),
            getter: #selector(getter: control.secondDelegate)
        )

        var firstPublisherCount = 0
        var secondPublisherCount = 0

        firstProxy.intercept(#selector(FirstTestDelegate.didTriggerFirst))
            .sink { firstPublisherCount += 1 }
            .store(in: &cancellables)

        secondProxy.intercept(#selector(SecondTestDelegate.didTriggerSecond))
            .sink { secondPublisherCount += 1 }
            .store(in: &cancellables)

        // 外部随后设置 secondDelegate
        let externalSecond = ExternalSecondDelegate()
        control.secondDelegate = externalSecond

        control.firstDelegate?.didTriggerFirst?()
        control.secondDelegate?.didTriggerSecond?()

        #expect(firstPublisherCount == 1)
        #expect(externalSecond.count == 1)
        #expect(secondPublisherCount == 1, "由于 firstDelegate 已将动态子类的 isSwizzled 置为 true，secondDelegate 的 setter 未被 swizzle，外部赋值直接覆盖了 secondProxy")
    }

    // -------------------------------------------------------------------------
    // 13. UIBarButtonItem.lx.tapPublisher 在订阅后设置 target/action 会覆盖内部 Target
    // -------------------------------------------------------------------------
    @Test("风险13: UIBarButtonItem 订阅 tapPublisher 后再设置 target/action 会导致 Publisher 失效")
    @MainActor
    func barButtonItem_settingTargetAfterSubscribeBreaksPublisher() throws {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let item = UIBarButtonItem(title: "Tap", style: .plain, target: nil, action: nil)
        var publisherCount = 0
        item.lx.tapPublisher.sink { _ in publisherCount += 1 }.store(in: &cancellables)

        let probe = BarButtonTargetProbe()
        item.target = probe
        item.action = #selector(BarButtonTargetProbe.onTap(_:))

        let target = try #require(item.target as? NSObject)
        let action = try #require(item.action)
        target.perform(action, with: item)

        #expect(probe.count == 1)
        #expect(publisherCount == 1, "后置设置 item.target/action 直接覆盖了 UIBarButtonItemTapTarget，导致 tapPublisher 收不到事件")
    }

    // -------------------------------------------------------------------------
    // 14. WKWebView.lx.didFailLoad 遗漏了 webView(_:didFail:withError:) 代理方法
    // -------------------------------------------------------------------------
    @Test("风险14: WKWebView.lx.didFailLoad 仅拦截了 didFailProvisionalNavigation，遗漏了 didFail:withError:")
    @MainActor
    func wkWebView_didFailLoadMissesCommittedNavigationFailure() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let webView = WKWebView(frame: .zero)
        var failCount = 0

        webView.lx.didFailLoad
            .sink { _, _ in failCount += 1 }
            .store(in: &cancellables)

        let testError = NSError(domain: "TestWebError", code: -1009, userInfo: nil)
        webView.navigationDelegate?.webView?(webView, didFail: nil, withError: testError)

        #expect(failCount == 1, "调用 webView(_:didFail:withError:) 时 didFailLoad 未发出任何事件")
    }

    // -------------------------------------------------------------------------
    // 15. UIImagePickerController 代理未遵守 UINavigationControllerDelegate
    // -------------------------------------------------------------------------
    @Test("风险15: UIImagePickerController 的 DelegateProxy 未遵守 UINavigationControllerDelegate")
    @MainActor
    func imagePickerController_delegateProxyMissingNavigationControllerDelegateConformance() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let picker = UIImagePickerController()
        picker.lx.didCancel.sink { _ in }.store(in: &cancellables)

        // UIImagePickerController.delegate 要求同时遵守 UIImagePickerControllerDelegate & UINavigationControllerDelegate
        let rawDelegate: AnyObject? = picker.perform(#selector(getter: UIImagePickerController.delegate))?.takeUnretainedValue()
        let conformsToNavDelegate = (rawDelegate as? UINavigationControllerDelegate) != nil

        #expect(conformsToNavDelegate == true, "ImagePickerControllerDelegate 未声明遵守 UINavigationControllerDelegate，导致访问 picker.delegate 时类型不匹配")
    }

    // -------------------------------------------------------------------------
    // 16. UITableView.lx.didEndEditingRowPublisher 当 indexPath 为 nil 时发出空 IndexPath()
    // -------------------------------------------------------------------------
    @Test("风险16: UITableView.lx.didEndEditingRowPublisher 在代理传入 nil 时伪造了空 IndexPath()，访问 .row 会越界崩溃")
    @MainActor
    func tableView_didEndEditingRowWithNilEmitsEmptyIndexPath() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let tableView = UITableView()
        var receivedIndexPaths: [IndexPath] = []

        tableView.lx.didEndEditingRowPublisher
            .sink { receivedIndexPaths.append($0) }
            .store(in: &cancellables)

        // UIKit 签名中 didEndEditingRowAt 的参数是 IndexPath?（可以为 nil）
        tableView.delegate?.tableView?(tableView, didEndEditingRowAt: nil)

        // 如果发出了 IndexPath()，其 count 为 0，业务代码一旦访问 indexPath.row 就会触发 NSInvalidArgumentException 崩溃
        let hasInvalidEmptyIndexPath = receivedIndexPaths.contains { $0.count < 2 }
        #expect(hasInvalidEmptyIndexPath == false, "当 didEndEditingRowAt 传入 nil 时，Publisher 发出了 count=0 的空 IndexPath()，下游访问 .row 必崩")
    }

    // -------------------------------------------------------------------------
    // 17. Objc+Const.swift 中 ObjCSelector 的 methodTypeEncoding 与真实 ObjC 运行时签名不一致
    // -------------------------------------------------------------------------
    @Test("风险17: ObjCSelector.methodSignatureForSelector 与 .class 的类型编码返回类型错误写成了 void ('v')")
    func objcSelector_methodTypeEncodingMismatch() {
        let sigEncoding = String(cString: ObjCSelector.methodSignatureForSelector.methodTypeEncoding)
        let classEncoding = String(cString: ObjCSelector.class.methodTypeEncoding)

        // methodSignatureForSelector: 返回 NSMethodSignature*（对象 '@'），而非 void ('v')
        #expect(sigEncoding.hasPrefix("@"), "methodSignatureForSelector 的类型编码写成了 '\(sigEncoding)'，返回值误写为 void ('v')")
        // class 返回 Class ('#') 且无额外参数，而非 'v@::'
        #expect(classEncoding == "#@:", "class 的类型编码写成了 '\(classEncoding)'，正确应为 '#@:'")
    }

    // -------------------------------------------------------------------------
    // 18. DelegateProxy 拦截了子类未实现显式 @objc 方法的 Selector 时转发链断裂
    // -------------------------------------------------------------------------
    @Test("风险18: DelegateProxy.intercept 拦截未显式实现的方法时，responds(to:) 返回 true 但 forwardingTarget 返回 nil")
    @MainActor
    func delegateProxy_interceptUnimplementedSelectorBreaksForwardingTarget() {
        let scrollView = UIScrollView()
        let externalDelegate = ScrollViewForwardProbe()
        scrollView.delegate = externalDelegate

        let proxy: AnyObject? = scrollView.perform(#selector(getter: UIScrollView.delegate))?.takeUnretainedValue()
        // 触发生成 ScrollViewDelegateProxy
        var cancellables = Set<AnyCancellable>()
        scrollView.lx.didScrollPublisher.sink {}.store(in: &cancellables)

        guard let delegateProxy = scrollView.delegate as? NSObject else {
            Issue.record("未能获取到 DelegateProxy")
            return
        }

        // 假设通过基类 intercept(_:) 拦截了一个 ScrollViewDelegateProxy 未手写 @objc 实现的 selector
        let unimplementedSelector = #selector(UIScrollViewDelegate.scrollViewShouldScrollToTop(_:))
        if let baseProxy = delegateProxy as? DelegateProxy<UIScrollViewDelegate> {
            _ = baseProxy.intercept(unimplementedSelector) as AnyPublisher<Void, Never>
        }

        let claimsToRespond = delegateProxy.responds(to: unimplementedSelector)
        let forwardingTarget = delegateProxy.forwardingTarget(for: unimplementedSelector)
        let actuallyImplementedByProxyClass = class_getInstanceMethod(type(of: delegateProxy), unimplementedSelector) != nil

        // 当 claimsToRespond == true，但 Proxy 自身没实现该方法且 forwardingTarget 返回 nil 时，ObjC 消息发送必崩 (unrecognized selector)
        let willCrashWithUnrecognizedSelector = claimsToRespond && !actuallyImplementedByProxyClass && (forwardingTarget == nil)
        #expect(willCrashWithUnrecognizedSelector == false, "DelegateProxy 声称响应该 Selector，但自身未实现且 forwardingTarget 返回 nil，调用时必定触发 unrecognized selector 崩溃")
        _ = proxy
    }

    // -------------------------------------------------------------------------
    // 19. NSObject+intercept.swift 第 221 行错误调用 methodSignatureForSelector
    // -------------------------------------------------------------------------
    @Test("风险19: NSObject+intercept 在父类实现为 _objc_msgForward 时，错误取了 methodSignatureForSelector 的 IMP 当作 forwardInvocation 调用")
    func nsObjectIntercept_wrongSelectorInSuperForwardInvocation() {
        // 验证 ObjCSelector 在 NSObject+intercept.swift 第 221 行使用的逻辑：
        // 代码写的是：let forwardInvocationImp = ObjCSelector.methodSignatureForSelector.getMethod(in: perceivedClass)
        let wrongImp = ObjCSelector.methodSignatureForSelector.getMethod(in: NSObject.self)
        let correctImp = ObjCSelector.forwardInvocation.getMethod(in: NSObject.self)

        #expect(wrongImp != nil && correctImp != nil)
        #expect(wrongImp != correctImp, "methodSignatureForSelector 与 forwardInvocation 的 IMP 完全不同，将其强转为 SuperForwardInvocation 并传入 NSInvocation 会导致错误调用")
    }

    // -------------------------------------------------------------------------
    // 20. DemandBuffer 完成后再次发送值或重复完成会触发 precondition 崩溃
    // -------------------------------------------------------------------------
    @Test("风险20: Publishers.Create 同步完成时，ReplaySubject 在订阅前 replay completion 的时序缺陷")
    func replaySubject_completedBeforeSubscribe_demandZeroLeavesPendingCompletion() {
        let subject = ReplaySubject<Int, Never>(bufferSize: 2)
        subject.send(10)
        subject.send(20)
        subject.send(completion: .finished)

        // 使用初始 demand 为 .max(1) 的订阅者订阅已完成的 ReplaySubject
        let stepSub = StepSubscriber<Int, Never>(initialDemand: .max(1))
        subject.subscribe(stepSub)

        // 原本缓存中有 [10, 20]，由于 DemandBuffer 在收到 completion 后首次 flush 只处理了 1 个元素 (10) 就把 buffer 清空并发送了 .finished
        stepSub.requestMore(.max(1))
        #expect(stepSub.receivedValues == [10, 20], "已完成的 ReplaySubject 在下游按 .max(1) 请求时，丢失了第 2 个缓存元素，实际只收到 \(stepSub.receivedValues)")
    }

    // -------------------------------------------------------------------------
    // 21. 验证 UIImagePickerController.lx.didFinishPickingMediaWithInfo 与 createWithParent 的真实行为
    // -------------------------------------------------------------------------
    @Test("验证21: UIImagePickerController.lx.didFinishPickingMediaWithInfo 字典桥接与 createWithParent 完成后释放情况")
    @MainActor
    func imagePickerController_didFinishAndCreateWithParentBehavior() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let picker = UIImagePickerController()
        var receivedInfo: [UIImagePickerController.InfoKey: AnyObject]?
        picker.lx.didFinishPickingMediaWithInfo
            .sink { receivedInfo = $0 }
            .store(in: &cancellables)

        let dummyImage = UIImage()
        // Objective-C NSDictionary 桥接回 Swift 时，value 都会被桥接为 AnyObject (_SwiftValue / NSObject)
        picker.delegate?.imagePickerController?(
            picker,
            didFinishPickingMediaWithInfo: [.originalImage: dummyImage, .mediaMetadata: ["k": 123]]
        )

        #expect(receivedInfo?[.originalImage] === dummyImage)
        #expect(receivedInfo?[.mediaMetadata] != nil)
    }

    // -------------------------------------------------------------------------
    // 22. 验证 UIScrollView.lx.willEndDraggingPublisher 同步修改 targetContentOffset 是否有效
    // -------------------------------------------------------------------------
    @Test("验证22: UIScrollView.lx.willEndDraggingPublisher 同步回调内读写 targetContentOffset 指针")
    @MainActor
    func scrollView_willEndDraggingPointerAccess() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let scrollView = UIScrollView()
        var capturedVelocity: CGPoint = .zero

        scrollView.lx.willEndDraggingPublisher
            .sink { velocity, targetContentOffset in
                capturedVelocity = velocity
                targetContentOffset.pointee = CGPoint(x: 0, y: 200)
            }
            .store(in: &cancellables)

        var offset = CGPoint(x: 0, y: 50)
        withUnsafeMutablePointer(to: &offset) { ptr in
            scrollView.delegate?.scrollViewWillEndDragging?(
                scrollView,
                withVelocity: CGPoint(x: 1.5, y: 2.5),
                targetContentOffset: ptr
            )
        }

        #expect(capturedVelocity == CGPoint(x: 1.5, y: 2.5))
        #expect(offset == CGPoint(x: 0, y: 200))
    }

    // -------------------------------------------------------------------------
    // 23. 验证 NSObject.cx.publish 拦截方法与解包参数
    // -------------------------------------------------------------------------
    @Test("验证23: NSObject.cx.publish 拦截普通 ObjC 方法与结构体参数解包")
    func nsObjectIntercept_publishMethodArguments() {
        final class SampleTarget: NSObject {
            @objc dynamic func doWork(count: Int, rect: CGRect, name: String) {}
        }

        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let target = SampleTarget()
        var unpackedArgs: [Any?] = []

        target.cx.publish(#selector(SampleTarget.doWork(count:rect:name:)))
            .sink { unpackedArgs = $0 }
            .store(in: &cancellables)

        let expectedRect = CGRect(x: 1, y: 2, width: 30, height: 40)
        target.doWork(count: 7, rect: expectedRect, name: "test")

        #expect(unpackedArgs.count == 3)
        #expect((unpackedArgs[0] as? NSNumber)?.intValue == 7)
        #expect((unpackedArgs[1] as? NSValue)?.cgRectValue == expectedRect)
        #expect((unpackedArgs[2] as? String) == "test")
    }
}

private final class ScrollViewForwardProbe: NSObject, UIScrollViewDelegate {
    func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool {
        return true
    }
}
