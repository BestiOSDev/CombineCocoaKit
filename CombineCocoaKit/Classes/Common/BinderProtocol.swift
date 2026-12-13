import Combine
import Foundation

public protocol Binder {
    associatedtype Value

    func onNext(_ value: Value)
}

extension Binder {
    func eraseToAnyBinder() -> AnyBinder<Value> {
        return .init(self.onNext)
    }
}

infix operator <->: DefaultPrecedence
/// 双向绑定。建立时以 `@Published` 的当前值为准，忽略控件的初始值；
/// 返回的 `AnyCancellable` 会同时取消两个方向。
@available(iOS 14.0, *)
public func <-> <Value>(a: ControlPropertyBinder<Value>, b: inout Published<Value>.Publisher) -> AnyCancellable {
    let published = b
    let controlToModel = a.dropFirst().sink { value in
        assignPublished(value, to: published)
    }
    let modelToControl = b.bind(to: a)
    return AnyCancellable {
        controlToModel.cancel()
        modelToControl.cancel()
    }
}

/// 把单个值写进 `Published` 的存储。`Published.Publisher` 是持有 class 存储的值类型，拷贝后仍然写回同一个属性。
@available(iOS 14.0, *)
func assignPublished<Value>(_ value: Value, to published: Published<Value>.Publisher) {
    var published = published
    Just(value).assign(to: &published)
}

public extension Publisher where Failure == Never {
    /// 单向绑定一个Binder类型
    func bind<B: Binder>(to binder: B) -> AnyCancellable where B.Value == Output {
        return self
            .receive(on: DispatchQueue.main)
            .sink(receiveValue: { v in
                binder.onNext(v)
            })
    }

    /// 单向绑定2个Binder类型
    func bindTo<B1: Binder, B2: Binder>(_ b1: B1, _ b2: B2) -> AnyCancellable where Output == (B1.Value, B2.Value) {
        return self
            .receive(on: DispatchQueue.main)
            .sink(receiveValue: {
                b1.onNext($0.0)
                b2.onNext($0.1)
            })
    }

    /// 单向绑定3个Binder类型
    func bindTo<B1: Binder, B2: Binder, B3: Binder>(_ b1: B1, _ b2: B2, _ b3: B3) -> AnyCancellable where Output == (B1.Value, B2.Value, B3.Value) {
        return self
            .receive(on: DispatchQueue.main)
            .sink(receiveValue: {
                b1.onNext($0.0)
                b2.onNext($0.1)
                b3.onNext($0.2)
            })
    }
}
