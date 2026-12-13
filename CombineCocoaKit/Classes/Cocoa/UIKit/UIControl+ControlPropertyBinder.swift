import UIKit
import Combine

extension UIControl.Event {
    static var defaultValueEvents: UIControl.Event {
        return [.allEditingEvents, .valueChanged]
    }
}

extension Cancellable where Self: AnyObject {
    func cancel(by object: AnyObject) {
        Lifetime.of(object).subscribe(AnySubscriber(receiveCompletion: { _ in
            self.cancel()
        }))
    }
}

extension LCombineXWrapper where Base: UIControl {
    /// 双向控件属性：订阅侧发出控件当前值，绑定侧写回控件。
    ///
    /// - Note: 通过 binder 写入若触发同一组 `events`（例如 `.valueChanged`），
    ///   会再次经 `controlEvent` 回写到内部 `CurrentValueSubject`（与 RxCocoa `ControlProperty` 类似）。
    ///   每次调用都会新建一条订阅链，不会跨调用共享。
    /// - Parameters:
    ///   - events: 驱动读侧更新的控件事件
    ///   - getter: 从控件读取当前值
    ///   - setter: 将值写回控件
    func controlProperty<Value>(
        events: UIControl.Event,
        getter: @escaping (Base) -> Value,
        setter: @escaping (Base, Value) -> Void)
        -> ControlPropertyBinder<Value> {
        // 只在真正订阅时挂上 Target，取消订阅时由 controlEvent 立刻 removeTarget。
        // 仅作为 Binder 写入时不会给控件添加 Target。
        let publisher = Deferred { [weak base = self.base] () -> AnyPublisher<Value, Never> in
            guard let base else {
                return Empty().eraseToAnyPublisher()
            }
            return base.lx.controlEvent(events)
                .map(getter)
                .prepend(getter(base))
                .eraseToAnyPublisher()
        }
        .eraseToAnyPublisher()
        let binder = UIBinder<Value>(target: self.base, action: setter)
        return .init(publisher: publisher, binder: binder.eraseToAnyBinder())
    }
}

public struct ControlPropertyBinder<Value>: Publisher, Binder {
    public typealias Output = Value
    public typealias Failure = Never

    private let publisher: AnyPublisher<Value, Never>
    private let binder: AnyBinder<Value>

    init(publisher: AnyPublisher<Value, Never>, binder: AnyBinder<Value>) {
        self.publisher = publisher
        self.binder = binder
    }

    public func onNext(_ value: Value) {
        self.binder.onNext(value)
    }

    public func receive<S>(subscriber: S) where S: Subscriber, Failure == S.Failure, Output == S.Input {
        self.publisher.receive(subscriber: subscriber)
    }
    
    public func asObservable() -> AnyPublisher<Value, Never> {
        eraseToAnyPublisher()
    }
    
}
