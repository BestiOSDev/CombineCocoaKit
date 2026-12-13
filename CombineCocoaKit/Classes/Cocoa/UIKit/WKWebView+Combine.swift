//
//  WKWebView+Combine.swift
//  Pods
//
//  Created by dzb0409 on 2024/12/18.
//
import WebKit
import Combine

@available(iOS 13.0, *)
public extension LCombineXWrapper where Base: WKWebView {
    private var proxy: WKWebViewNavigationDelegate {
        return .proxy(for: base,
                      setter: #selector(setter: base.navigationDelegate),
                      getter: #selector(getter: base.navigationDelegate))
    }
    
    /// Reactive wrapper for `navigationDelegate` message.
    var didCommit: AnyPublisher<WKNavigation, Never> {
        let selector = #selector(WKNavigationDelegate.webView(_:didCommit:))
        return self.proxy.intercept(selector).compactMap { values in
            values[1] as? WKNavigation
        }.eraseToAnyPublisher()
    }
    
    /// Reactive wrapper for `navigationDelegate` message.
    var didStartLoad: AnyPublisher<WKNavigation, Never> {
        let selector = #selector(WKNavigationDelegate.webView(_:didStartProvisionalNavigation:))
        return self.proxy.intercept(selector).compactMap { values in
            values[1] as? WKNavigation
        }.eraseToAnyPublisher()
    }

    /// Reactive wrapper for `navigationDelegate` message.
    var didFinishLoad: AnyPublisher<WKNavigation, Never> {
        let selector = #selector(WKNavigationDelegate.webView(_:didFinish:))
        return self.proxy.intercept(selector).compactMap { values in
            values[1] as? WKNavigation
        }.eraseToAnyPublisher()
    }

    /// Reactive wrapper for `navigationDelegate` message.
    /// 同时覆盖 provisional 失败和已提交导航的 `didFail:withError:`。
    var didFailLoad: AnyPublisher<(WKNavigation?, Error), Never> {
        let provisional = #selector(WKNavigationDelegate.webView(_:didFailProvisionalNavigation:withError:))
        let committed = #selector(WKNavigationDelegate.webView(_:didFail:withError:))
        let provisionalFailures: AnyPublisher<[Any?], Never> = self.proxy.intercept(provisional)
        let committedFailures: AnyPublisher<[Any?], Never> = self.proxy.intercept(committed)
        let failures = provisionalFailures.merge(with: committedFailures)
        return failures.compactMap { values -> (WKNavigation?, Error)? in
            guard values.count > 2, let error = values[2] as? Error else { return nil }
            // 不要用 WKNavigation() 填空：它不是可公开构造的对象，释放时会在 dealloc 里崩溃。
            return (values[1] as? WKNavigation, error)
        }.eraseToAnyPublisher()
    }
}

@available(iOS 13.0, *)
private class WKWebViewNavigationDelegate: DelegateProxy<WKNavigationDelegate>, WKNavigationDelegate {
    @objc func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        notifyIntercepted(#selector(WKNavigationDelegate.webView(_:didCommit:)), arguments: [webView, navigation as Any])
        forwardee?.webView?(webView, didCommit: navigation)
    }

    @objc func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        notifyIntercepted(#selector(WKNavigationDelegate.webView(_:didStartProvisionalNavigation:)), arguments: [webView, navigation as Any])
        forwardee?.webView?(webView, didStartProvisionalNavigation: navigation)
    }

    @objc func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        notifyIntercepted(#selector(WKNavigationDelegate.webView(_:didFinish:)), arguments: [webView, navigation as Any])
        forwardee?.webView?(webView, didFinish: navigation)
    }

    @objc func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        notifyIntercepted(#selector(WKNavigationDelegate.webView(_:didFailProvisionalNavigation:withError:)), arguments: [webView, navigation as Any, error])
        forwardee?.webView?(webView, didFailProvisionalNavigation: navigation, withError: error)
    }

    @objc func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) {
        // navigation 在 UIKit 里是可空的。隐式解包后再 `as Any` 会在 nil 时崩溃。
        notifyIntercepted(#selector(WKNavigationDelegate.webView(_:didFail:withError:)), arguments: [webView, navigation, error])
        forwardee?.webView?(webView, didFail: navigation, withError: error)
    }
}
