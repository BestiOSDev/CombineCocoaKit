//
//  UITableView+Combine.swift
//  CombineCocoaKit
//
//  Created by dongzb01 on 2022/11/16.
//

import UIKit
import Combine

// swiftlint:disable force_cast
@available(iOS 13.0, *)
public extension LCombineXWrapper where Base: UITableView {
    private var proxy: TableViewDelegateProxy {
        return .proxy(for: base,
                      setter: #selector(setter: base.delegate),
                      getter: #selector(getter: base.delegate))
    }
    
    /// Combine wrapper for `tableView(_:willDisplay:forRowAt:)`
    var willDisplayCellPublisher: AnyPublisher<(cell: UITableViewCell, indexPath: IndexPath), Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:willDisplay:forRowAt:))
        return self.proxy.intercept(selector).map { values in
            let cell = values[1] as? UITableViewCell ?? UITableViewCell()
            let indexPath = values[2] as? IndexPath ?? IndexPath()
            return (cell, indexPath)
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:willDisplayHeaderView:forSection:)`
    var willDisplayHeaderViewPublisher: AnyPublisher<(headerView: UIView, section: Int), Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:willDisplayHeaderView:forSection:))
        return self.proxy.intercept(selector).map { values in
            let view = values[1] as? UIView ?? UIView()
            let section = values[2] as? Int ?? 0
            return (view, section)
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:willDisplayFooterView:forSection:)`
    var willDisplayFooterViewPublisher: AnyPublisher<(footerView: UIView, section: Int), Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:willDisplayFooterView:forSection:))
        return self.proxy.intercept(selector).map { values in
            let view = values[1] as? UIView ?? UIView()
            let section = values[2] as? Int ?? 0
            return (view, section)
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:didEndDisplaying:forRowAt:)`
    var didEndDisplayingCellPublisher: AnyPublisher<(cell: UITableViewCell, indexPath: IndexPath), Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:didEndDisplaying:forRowAt:))
        return self.proxy.intercept(selector).map { values in
            let cell = values[1] as? UITableViewCell ?? UITableViewCell()
            let indexPath = values[2] as? IndexPath ?? IndexPath()
            return (cell, indexPath)
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:didEndDisplayingHeaderView:forSection:)`
    var didEndDisplayingHeaderViewPublisher: AnyPublisher<(headerView: UIView, section: Int), Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:didEndDisplayingHeaderView:forSection:))
        return self.proxy.intercept(selector).map { values in
            let view = values[1] as? UIView ?? UIView()
            let section = values[2] as? Int ?? 0
            return (view, section)
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:didEndDisplayingFooterView:forSection:)`
    var didEndDisplayingFooterViewPublisher: AnyPublisher<(footerView: UIView, section: Int), Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:didEndDisplayingFooterView:forSection:))
        return self.proxy.intercept(selector).map { values in
            let view = values[1] as? UIView ?? UIView()
            let section = values[2] as? Int ?? 0
            return (view, section)
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:accessoryButtonTappedForRowWith:)`
    var itemAccessoryButtonTappedPublisher: AnyPublisher<IndexPath, Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:accessoryButtonTappedForRowWith:))
        return self.proxy.intercept(selector).map { values in
            let indexPath = values[1] as? IndexPath ?? IndexPath()
            return indexPath
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:didHighlightRowAt:)`
    var didHighlightRowPublisher: AnyPublisher<IndexPath, Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:didHighlightRowAt:))
        return self.proxy.intercept(selector).map { values in
            let indexPath = values[1] as? IndexPath ?? IndexPath()
            return indexPath
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:didUnHighlightRowAt:)`
    var didUnhighlightRowPublisher: AnyPublisher<IndexPath, Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:didUnhighlightRowAt:))
        return self.proxy.intercept(selector).map { values in
            let indexPath = values[1] as? IndexPath ?? IndexPath()
            return indexPath
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:didSelectRowAt:)`
    var didSelectRowPublisher: AnyPublisher<IndexPath, Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:didSelectRowAt:))
        return self.proxy.intercept(selector).map { values in
            let indexPath = values[1] as? IndexPath ?? IndexPath()
            return indexPath
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:didDeselectRowAt:)`
    var didDeselectRowPublisher: AnyPublisher<IndexPath, Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:didDeselectRowAt:))
        return self.proxy.intercept(selector).map { values in
            let indexPath = values[1] as? IndexPath ?? IndexPath()
            return indexPath
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:willBeginEditingRowAt:)`
    var willBeginEditingRowPublisher: AnyPublisher<IndexPath, Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:willBeginEditingRowAt:))
        return self.proxy.intercept(selector).map { values in
            let indexPath = values[1] as? IndexPath ?? IndexPath()
            return indexPath
        }.eraseToAnyPublisher()
    }
    
    /// Combine wrapper for `tableView(_:didEndEditingRowAt:)`
    var didEndEditingRowPublisher: AnyPublisher<IndexPath, Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:didEndEditingRowAt:))
        return self.proxy.intercept(selector).map { values in
            let indexPath = values[1] as? IndexPath ?? IndexPath()
            return indexPath
        }.eraseToAnyPublisher()
    }
    
    var heightForRowAtPublisher: AnyPublisher<IndexPath, Never> {
        let selector = #selector(UITableViewDelegate.tableView(_:heightForRowAt:))
        return self.proxy.intercept(selector).map { values in
            let indexPath = values[1] as? IndexPath ?? IndexPath()
            return indexPath
        }.eraseToAnyPublisher()
    }
}

@available(iOS 13.0, *)
extension LCombineXWrapper where Base: UITableView {
    /// `UITableView` 只有一个 `delegate` 槽位，且 `UITableViewDelegate`
    /// 本身继承自 `UIScrollViewDelegate`。因此 UIScrollView 的 publisher
    /// 在 UITableView 上必须复用同一个 `TableViewDelegateProxy`，不能再
    /// 创建第二个 Proxy 去抢占同一个 `setDelegate:`。
    func interceptScrollDelegate(_ selector: Selector) -> AnyPublisher<[Any?], Never> {
        return self.proxy.intercept(selector)
    }
}

private class TableViewDelegateProxy: DelegateProxy<UITableViewDelegate>, UITableViewDelegate {
    @objc func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:willDisplay:forRowAt:)), arguments: [tableView, cell, indexPath])
        forwardee?.tableView?(tableView, willDisplay: cell, forRowAt: indexPath)
    }

    @objc func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:willDisplayHeaderView:forSection:)), arguments: [tableView, view, section])
        forwardee?.tableView?(tableView, willDisplayHeaderView: view, forSection: section)
    }

    @objc func tableView(_ tableView: UITableView, willDisplayFooterView view: UIView, forSection section: Int) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:willDisplayFooterView:forSection:)), arguments: [tableView, view, section])
        forwardee?.tableView?(tableView, willDisplayFooterView: view, forSection: section)
    }

    @objc func tableView(_ tableView: UITableView, didEndDisplaying cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:didEndDisplaying:forRowAt:)), arguments: [tableView, cell, indexPath])
        forwardee?.tableView?(tableView, didEndDisplaying: cell, forRowAt: indexPath)
    }

    @objc func tableView(_ tableView: UITableView, didEndDisplayingHeaderView view: UIView, forSection section: Int) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:didEndDisplayingHeaderView:forSection:)), arguments: [tableView, view, section])
        forwardee?.tableView?(tableView, didEndDisplayingHeaderView: view, forSection: section)
    }

    @objc func tableView(_ tableView: UITableView, didEndDisplayingFooterView view: UIView, forSection section: Int) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:didEndDisplayingFooterView:forSection:)), arguments: [tableView, view, section])
        forwardee?.tableView?(tableView, didEndDisplayingFooterView: view, forSection: section)
    }

    @objc func tableView(_ tableView: UITableView, didHighlightRowAt indexPath: IndexPath) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:didHighlightRowAt:)), arguments: [tableView, indexPath])
        forwardee?.tableView?(tableView, didHighlightRowAt: indexPath)
    }

    @objc func tableView(_ tableView: UITableView, accessoryButtonTappedForRowWith indexPath: IndexPath) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:accessoryButtonTappedForRowWith:)), arguments: [tableView, indexPath])
        forwardee?.tableView?(tableView, accessoryButtonTappedForRowWith: indexPath)
    }

    @objc func tableView(_ tableView: UITableView, didUnhighlightRowAt indexPath: IndexPath) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:didUnhighlightRowAt:)), arguments: [tableView, indexPath])
        forwardee?.tableView?(tableView, didUnhighlightRowAt: indexPath)
    }

    @objc func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:didSelectRowAt:)), arguments: [tableView, indexPath])
        forwardee?.tableView?(tableView, didSelectRowAt: indexPath)
    }

    @objc func tableView(_ tableView: UITableView, didDeselectRowAt indexPath: IndexPath) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:didDeselectRowAt:)), arguments: [tableView, indexPath])
        forwardee?.tableView?(tableView, didDeselectRowAt: indexPath)
    }

    @objc func tableView(_ tableView: UITableView, willBeginEditingRowAt indexPath: IndexPath) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:willBeginEditingRowAt:)), arguments: [tableView, indexPath])
        forwardee?.tableView?(tableView, willBeginEditingRowAt: indexPath)
    }

    @objc func tableView(_ tableView: UITableView, didEndEditingRowAt indexPath: IndexPath?) {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:didEndEditingRowAt:)), arguments: [tableView, indexPath as Any])
        forwardee?.tableView?(tableView, didEndEditingRowAt: indexPath)
    }

    @objc func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        notifyIntercepted(#selector(UITableViewDelegate.tableView(_:heightForRowAt:)), arguments: [tableView, indexPath])
        // Publisher 只是观察者，不能改变返回值：优先用外部 delegate 的
        // 返回值，没有外部实现时回退到 UITableView 自己的默认行高。
        return forwardee?.tableView?(tableView, heightForRowAt: indexPath) ?? tableView.rowHeight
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

// swiftlint:enable force_cast
