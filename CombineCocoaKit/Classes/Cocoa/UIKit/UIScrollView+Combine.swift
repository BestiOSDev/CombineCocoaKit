//
//  UIScrollView+Combine.swift
//  CombineCocoa
//
//  Created by dongzb01 on 2022/7/28.
//

import UIKit
import Combine

@available(iOS 13.0, *)
extension UIScrollView: LCombineXCompatible { }

// swiftlint:disable force_cast
@available(iOS 13.0, *)
public extension LCombineXWrapper where Base: UIScrollView {
    
    /// 单向绑定isScrollEnabled属性
    var isScrollEnabled: UIBinder<Bool> {
        return UIBinder(target: self.base) { scrollView, enabled in
            scrollView.isScrollEnabled = enabled
        }
    }
    
    /// A publisher emitting content offset changes from this UIScrollView.
    var contentOffset: AnyPublisher<CGPoint, Never> {
        self.base.publisher(for: \.contentOffset)
            .eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `scrollViewDidScroll(_:)`
    var didScrollPublisher: AnyPublisher<Void, Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewDidScroll(_:))
        return self.delegatePublisher(for: selector).map { _ in () }.eraseToAnyPublisher()
    }

    /// Combine wrapper for `scrollViewWillBeginDecelerating(_:)`
    var willBeginDeceleratingPublisher: AnyPublisher<Void, Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewWillBeginDecelerating(_:))
        return self.delegatePublisher(for: selector)
            .map { _ in () }
            .eraseToAnyPublisher()
    }

    /// Combine wrapper for `scrollViewDidEndDecelerating(_:)`
    var didEndDeceleratingPublisher: AnyPublisher<Void, Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewDidEndDecelerating(_:))
        return self.delegatePublisher(for: selector)
            .map { _ in () }
            .eraseToAnyPublisher()
    }

    /// Combine wrapper for `scrollViewWillBeginDragging(_:)`
    var willBeginDraggingPublisher: AnyPublisher<Void, Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewWillBeginDragging(_:))
        return self.delegatePublisher(for: selector)
            .map { _ in () }
            .eraseToAnyPublisher()
    }

    /// Combine wrapper for `scrollViewWillEndDragging(_:withVelocity:targetContentOffset:)`
    var willEndDraggingPublisher: AnyPublisher<(velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>), Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewWillEndDragging(_:withVelocity:targetContentOffset:))
        return self.delegatePublisher(for: selector)
            .map { values in
                let targetContentOffsetValue = values[2] as! NSValue
                let rawPointer = targetContentOffsetValue.pointerValue!

                return ((values[1] as! NSValue).cgPointValue, rawPointer.bindMemory(to: CGPoint.self, capacity: MemoryLayout<CGPoint>.size))
            }
            .eraseToAnyPublisher()
    }

    /// Combine wrapper for `scrollViewDidEndDragging(_:willDecelerate:)`
    var didEndDraggingPublisher: AnyPublisher<Bool, Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewDidEndDragging(_:willDecelerate:))
        return self.delegatePublisher(for: selector).map { values in
            values[1] as? Bool ?? false
        }.eraseToAnyPublisher()
    }

    /// Combine wrapper for `scrollViewDidZoom(_:)`
    var didZoomPublisher: AnyPublisher<Void, Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewDidZoom(_:))
        return self.delegatePublisher(for: selector)
            .map { _ in () }
            .eraseToAnyPublisher()
    }

    /// Combine wrapper for `scrollViewDidScrollToTop(_:)`
    var didScrollToTopPublisher: AnyPublisher<Void, Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewDidScrollToTop(_:))
        return self.delegatePublisher(for: selector)
            .map { _ in () }
            .eraseToAnyPublisher()
    }

    /// Combine wrapper for `scrollViewDidEndScrollingAnimation(_:)`
    var didEndScrollingAnimationPublisher: AnyPublisher<Void, Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewDidEndScrollingAnimation(_:))
        return self.delegatePublisher(for: selector)
            .map { _ in () }
            .eraseToAnyPublisher()
    }

    /// Combine wrapper for `scrollViewWillBeginZooming(_:with:)`
    var willBeginZoomingPublisher: AnyPublisher<UIView?, Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewWillBeginZooming(_:with:))
        return self.delegatePublisher(for: selector).map { values in
            values[1] as? UIView
        }.eraseToAnyPublisher()
    }

    /// Combine wrapper for `scrollViewDidEndZooming(_:with:atScale:)`
    var didEndZooming: AnyPublisher<(view: UIView?, scale: CGFloat), Never> {
        let selector = #selector(UIScrollViewDelegate.scrollViewDidEndZooming(_:with:atScale:))
        return self.delegatePublisher(for: selector).map { values in
            (values[1] as? UIView, values[2] as? CGFloat ?? 0.0)
        }.eraseToAnyPublisher()
    }

    /// 同一个控件只能有一个真实 delegate。`UITableView`、`UITextView`
    /// 都继承自 `UIScrollView` 且各自有自己的 DelegateProxy，若在这里
    /// 再创建一个 `ScrollViewDelegateProxy`，两个 Proxy 会抢占同一个
    /// `setDelegate:`（旧实现甚至会因关联对象强转而崩溃）。因此转发到
    /// 它们自己的 Proxy 上复用同一个拦截通道。
    private func delegatePublisher(for selector: Selector) -> AnyPublisher<[Any?], Never> {
        if let tableView = base as? UITableView {
            return tableView.lx.interceptScrollDelegate(selector)
        }
        if let textView = base as? UITextView {
            return textView.lx.interceptScrollDelegate(selector)
        }
        return self.proxy.intercept(selector)
    }

    private var proxy: ScrollViewDelegateProxy {
        return .proxy(for: base,
                      setter: #selector(setter: base.delegate),
                      getter: #selector(getter: base.delegate))
    }
}

private class ScrollViewDelegateProxy: DelegateProxy<UIScrollViewDelegate>, UIScrollViewDelegate {
    @objc func scrollViewDidScroll(_ scrollView: UIScrollView) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewDidScroll(_:)), arguments: [scrollView])
        forwardee?.scrollViewDidScroll?(scrollView)
    }

    @objc func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewWillBeginDragging(_:)), arguments: [scrollView])
        forwardee?.scrollViewWillBeginDragging?(scrollView)
    }

    @objc func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewWillEndDragging(_:withVelocity:targetContentOffset:)), arguments: [scrollView, NSValue(cgPoint: velocity), NSValue(pointer: UnsafeRawPointer(targetContentOffset))])
        forwardee?.scrollViewWillEndDragging?(scrollView, withVelocity: velocity, targetContentOffset: targetContentOffset)
    }

    @objc func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewDidEndDragging(_:willDecelerate:)), arguments: [scrollView, decelerate])
        forwardee?.scrollViewDidEndDragging?(scrollView, willDecelerate: decelerate)
    }

    @objc func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewWillBeginDecelerating(_:)), arguments: [scrollView])
        forwardee?.scrollViewWillBeginDecelerating?(scrollView)
    }

    @objc func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewDidEndDecelerating(_:)), arguments: [scrollView])
        forwardee?.scrollViewDidEndDecelerating?(scrollView)
    }

    @objc func scrollViewDidZoom(_ scrollView: UIScrollView) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewDidZoom(_:)), arguments: [scrollView])
        forwardee?.scrollViewDidZoom?(scrollView)
    }

    @objc func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewDidScrollToTop(_:)), arguments: [scrollView])
        forwardee?.scrollViewDidScrollToTop?(scrollView)
    }

    @objc func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewDidEndScrollingAnimation(_:)), arguments: [scrollView])
        forwardee?.scrollViewDidEndScrollingAnimation?(scrollView)
    }

    @objc func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewWillBeginZooming(_:with:)), arguments: [scrollView, view as Any])
        forwardee?.scrollViewWillBeginZooming?(scrollView, with: view)
    }

    @objc func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        notifyIntercepted(#selector(UIScrollViewDelegate.scrollViewDidEndZooming(_:with:atScale:)), arguments: [scrollView, view as Any, scale])
        forwardee?.scrollViewDidEndZooming?(scrollView, with: view, atScale: scale)
    }
}

// swiftlint:enable force_cast
