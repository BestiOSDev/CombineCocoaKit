//
//  UITextView+Combine.swift
//  CombineCocoa
//
//  Created by dongzb01 on 2022/7/28.
//

import UIKit
import Combine

@available(iOS 13.0, *)
extension LCombineXWrapper where Base: UITextView {
    
    @available(*, deprecated, message: "Typo. Use `value` instead", renamed: "value")
    public var textPublisher: AnyPublisher<String, Never> {
        return value
    }
    
    /// A Combine publisher for the `UITextView's` value.
    ///
    /// - note: This uses the underlying `NSTextStorage` to make sure
    ///         autocorrect changes are reflected as well.
    ///
    /// - seealso: https://git.io/JJM5Q
    public var value: AnyPublisher<String, Never> {
        Deferred { [weak textView = self.base] in
            textView?.textStorage
                .didProcessEditingRangeChangeInLengthPublisher
                .map { _ in textView?.text ?? "" }
                .prepend(textView?.text ?? "")
                .eraseToAnyPublisher() ?? Empty().eraseToAnyPublisher()
        }
        .eraseToAnyPublisher()
    }
    
    /// Reactive wrapper for `delegate` message.
    public var didBeginEditing: AnyPublisher<UITextView, Never> {
        let selector = #selector(UITextViewDelegate.textViewDidBeginEditing(_:))
        return self.proxy.intercept(selector).map { values in
            return values[0] as? UITextView ?? UITextView()
        }.eraseToAnyPublisher()
    }

    /// Reactive wrapper for `delegate` message.
    public var didEndEditing: AnyPublisher<UITextView, Never> {
        let selector = #selector(UITextViewDelegate.textViewDidEndEditing(_:))
        return self.proxy.intercept(selector).map { values in
            return values[0] as? UITextView ?? UITextView()
        }.eraseToAnyPublisher()
    }

    /// Reactive wrapper for `delegate` message.
    public var didChange: AnyPublisher<UITextView, Never> {
        let selector = #selector(UITextViewDelegate.textViewDidChange(_:))
        return self.proxy.intercept(selector).map { values in
            return values[0] as? UITextView ?? UITextView()
        }.eraseToAnyPublisher()
    }

    /// Reactive wrapper for `delegate` message.
    public var didChangeSelection: AnyPublisher<UITextView, Never> {
        let selector = #selector(UITextViewDelegate.textViewDidChangeSelection(_:))
        return self.proxy.intercept(selector).map { values in
            return values[0] as? UITextView ?? UITextView()
        }.eraseToAnyPublisher()
    }
    
    private var proxy: TextViewDelegateProxy {
        return .proxy(for: base,
                      setter: #selector(setter: base.delegate),
                      getter: #selector(getter: base.delegate))
    }
}

private class TextViewDelegateProxy: DelegateProxy<UITextViewDelegate>, UITextViewDelegate {

    @objc func textViewDidBeginEditing(_ textView: UITextView) {
        notifyIntercepted(#selector(UITextViewDelegate.textViewDidBeginEditing(_:)), arguments: [textView])
        forwardee?.textViewDidBeginEditing?(textView)
    }

    @objc func textViewDidEndEditing(_ textView: UITextView) {
        notifyIntercepted(#selector(UITextViewDelegate.textViewDidEndEditing(_:)), arguments: [textView])
        forwardee?.textViewDidEndEditing?(textView)
    }

    @objc func textViewDidChange(_ textView: UITextView) {
        notifyIntercepted(#selector(UITextViewDelegate.textViewDidChange(_:)), arguments: [textView])
        forwardee?.textViewDidChange?(textView)
    }

    @objc func textViewDidChangeSelection(_ textView: UITextView) {
        notifyIntercepted(#selector(UITextViewDelegate.textViewDidChangeSelection(_:)), arguments: [textView])
        forwardee?.textViewDidChangeSelection?(textView)
    }

    // MARK: UIScrollViewDelegate（与 UIScrollView 的 publisher 共用此 Proxy）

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

@available(iOS 13.0, *)
extension LCombineXWrapper where Base: UITextView {
    /// UITextView 同时是 UIScrollView，UIScrollView 的 publisher 复用此 Proxy。
    func interceptScrollDelegate(_ selector: Selector) -> AnyPublisher<[Any?], Never> {
        return self.proxy.intercept(selector)
    }
}
