//
//  UIView+Combine.swift
//  Pods
//
//  Created by dzb0409 on 2024/12/25.
//


import UIKit
import Combine

@available(iOS 13.0, *)
extension UIView: LCombineXCompatible {}

@available(iOS 13.0, *)
extension LCombineXWrapper where Base: UIView {
    /// 将 Publisher 弱引用绑定到视图的 KeyPath。
    ///
    /// 这是单向绑定：模型的值写入视图，视图属性变化不会写回普通 Publisher。
    /// 与 `@Published` 绑定时，`UIControl` 会额外监听控件事件并写回模型。
    @_disfavoredOverload
    public func twoBind<P: Publisher>(keyPath: ReferenceWritableKeyPath<Base, P.Output>, to published: P) -> AnyCancellable where P.Failure == Never {
        bindPublisher(published, to: keyPath)
    }

    func bindPublisher<P: Publisher>(_ published: P, to keyPath: ReferenceWritableKeyPath<Base, P.Output>) -> AnyCancellable where P.Failure == Never {
        let binder = UIBinder(target: self.base) { view, value in
            view[keyPath: keyPath] = value
        }
        return published
            .receive(on: DispatchQueue.main)
            .sink { value in
                binder.onNext(value)
            }
    }
}

@available(iOS 14.0, *)
extension LCombineXWrapper where Base: UIControl {
    /// 与 `@Published` 双向绑定。
    ///
    /// 模型写入控件时弱引用控件，避免订阅把视图留在内存里。
    /// 控件的 `.valueChanged` / `.editingChanged` 会把当前 KeyPath 的值写回模型。
    public func twoBind<Output>(keyPath: ReferenceWritableKeyPath<Base, Output>, to published: Published<Output>.Publisher) -> AnyCancellable {
        let modelToView = bindPublisher(published, to: keyPath)
        let bridge = ControlKeyPathBridge(control: self.base, keyPath: keyPath)
        let published = published
        let viewToModel = bridge.publisher.sink { value in
            assignPublished(value, to: published)
        }
        return AnyCancellable {
            modelToView.cancel()
            viewToModel.cancel()
            bridge.stop()
        }
    }
}

@available(iOS 14.0, *)
private final class ControlKeyPathBridge<Control: UIControl, Value>: NSObject {
    private weak var control: Control?
    private let keyPath: ReferenceWritableKeyPath<Control, Value>
    private let subject = PassthroughSubject<Value, Never>()
    private let events: UIControl.Event = [.valueChanged, .editingChanged]

    var publisher: AnyPublisher<Value, Never> {
        subject.eraseToAnyPublisher()
    }

    init(control: Control, keyPath: ReferenceWritableKeyPath<Control, Value>) {
        self.control = control
        self.keyPath = keyPath
        super.init()
        control.addTarget(self, action: #selector(handleEvent), for: events)
    }

    @objc private func handleEvent() {
        guard let control else { return }
        subject.send(control[keyPath: keyPath])
    }

    func stop() {
        control?.removeTarget(self, action: #selector(handleEvent), for: events)
        control = nil
        subject.send(completion: .finished)
    }
}
