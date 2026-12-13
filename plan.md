# CombineCocoaKit 风险实证报告与修复计划

本文档基于 `Example/Tests/RiskVerificationTests.swift` 中的 **24 个专项单元测试**实测结果整理，明确区分了**已通过单元测试 100% 复现且可安全修复的 Bug** 与**未能复现（被底层机制缓解或仅特定极端边界触发）的项**。

---

## 一、实证结果全景图

```mermaid
flowchart TD
    subgraph Confirmed [一、已复现且可安全修复的 Bug - 18 项]
        direction TB
        M1[内存泄漏与订阅残留 - 6 项]
        M2[数据丢失与状态污染 - 3 项]
        M3[UIKit 绑定与控件逻辑失效 - 5 项]
        M4[DelegateProxy 与 Runtime 隐患 - 4 项]
    end

    subgraph Unreproduced [二、常规场景未复现或已被底层机制缓解 - 4 项]
        direction TB
        U1[Create + AnyCancellable + 系统 sink 自动释放触发清理]
        U2[UIImagePickerController InfoKey 字典 ObjC 自动桥接 AnyObject]
        U3[UIScrollView willEndDragging 同步回调内指针读写正常]
        U4[NSObject.cx.publish 已声明方法的 CGRect 解包正常]
    end

    Confirmed --> FixPlan[按批次安全修复并使全部测试变绿]
```

---

## 二、已复现且可以安全修复的 Bug（共 18 项）

以下每一项均已在 `Example/Tests/RiskVerificationTests.swift` 中通过单元测试复现（当前运行 `xcodebuild test` 均稳定触发 Expectation Failed）。

### （一）内存泄漏与订阅生命周期残留

#### 1. `CurrentValueRelay` 取消订阅后泄漏 `Subscription` 实例
- **代码位置**：[CombineCocoaKit/Classes/Publishers/CurrentValueRelay.swift](CombineCocoaKit/Classes/Publishers/CurrentValueRelay.swift)（第 23-44 行）
- **复现测试**：`RiskVerificationTests.currentValueRelay_cancelLeaksSubscriptionInArray()`
- **实测现象**：连续订阅并调用 `c.cancel()` 5 次后，通过反射检查内部 `subscriptions` 数组，期望为 `0`，**实测残留 `5` 个 `Subscription` 实例**；且对 `subscriptions` 的读写无锁保护。
- **安全修复方案**：引入 `NSRecursiveLock`，在创建 `Subscription` 时传入移除回调（或按标识符移除），当 `cancel()` 调用时将其从 `self.subscriptions` 数组中移除。

#### 2. `CurrentValueRelay` 在下游调用 `cancel()` 时违规发送 `.finished`
- **代码位置**：[CombineCocoaKit/Classes/Publishers/CurrentValueRelay.swift](CombineCocoaKit/Classes/Publishers/CurrentValueRelay.swift)（第 75-88 行）
- **复现测试**：`RiskVerificationTests.currentValueRelay_cancelSendsUnexpectedFinishedToSubscriber()`
- **实测现象**：下游调用 `subscription.cancel()` 时，`Subscription.cancel()` 内部调用了 `forceFinish()`，向已经取消订阅的下游发送了 `.finished`（违反 Combine 规范，仅应在 `CurrentValueRelay` `deinit` 时调用 `forceFinish()`）。
- **安全修复方案**：将 `Subscription.cancel()` 改为调用 `sink?.cancelUpstream(); sink = nil` 并从父 `subscriptions` 数组移除，不发送 `.finished`。

#### 3. `PassthroughRelay` 取消订阅后泄漏 `Subscription` 实例且 `forceFinish()` 未释放 `sink`
- **代码位置**：[CombineCocoaKit/Classes/Publishers/PassthroughRelay.swift](CombineCocoaKit/Classes/Publishers/PassthroughRelay.swift)（第 23-88 行）
- **复现测试**：`RiskVerificationTests.passthroughRelay_cancelLeaksSubscriptionInArray()`
- **实测现象**：连续订阅并取消 5 次后，内部 `subscriptions` 数组期望为 `0`，**实测残留 `5` 个 `Subscription` 实例**；此外第 75-78 行 `forceFinish()` 漏写了 `self.sink = nil`。
- **安全修复方案**：同 `CurrentValueRelay`，加锁管理 `subscriptions`，在 `cancel()` 时调用 `sink?.cancelUpstream(); sink = nil` 并从 `subscriptions` 移除；在 `forceFinish()` 末尾补上 `self.sink = nil`。

#### 4. `ReplaySubject` 在完成后新订阅者的 `Subscription` 仍被追加到数组导致泄漏
- **代码位置**：[CombineCocoaKit/Classes/Subjects/ReplaySubject.swift](CombineCocoaKit/Classes/Subjects/ReplaySubject.swift)（第 85-101 行）
- **复现测试**：`RiskVerificationTests.replaySubject_subscribeAfterCompletionLeaksSubscription()`
- **实测现象**：调用 `subject.send(completion: .finished)` 后再进行订阅，由于 `send(completion:)` 的 `removeAll()` 只在完成瞬间执行一次，后续订阅仍执行了 `subscriptions.append(subscription)`，导致 `subject.subscriptions.count` **实测变为 `1`（期望为 `0`）**。
- **安全修复方案**：在 `receive(subscriber:)` 锁内判断 `if isActive { subscriptions.append(subscription) }`，已完成状态下仅重放缓存与完成事件，不再加入活跃订阅列表。

#### 5. `AssignToMany`（`l_assign2` / `l_assign3`）强捕获目标对象导致循环引用内存泄漏
- **代码位置**：[CombineCocoaKit/Classes/Operators/AssignToMany.swift](CombineCocoaKit/Classes/Operators/AssignToMany.swift)（第 22-46 行）
- **复现测试**：`RiskVerificationTests.assignToMany_retainsTargetCausingMemoryLeak()`
- **实测现象**：当宿主持有 `cancellables` 并调用 `subject.l_assign2(to: \.text1, on: host, ...)`（如 `Example/CombineCocoaKit/TestPublisherViewController.swift` 第 217、221 行传入 `on: self`）时，离开作用域后 **`weakHost` 不为 `nil`，发生循环引用泄漏**。
- **安全修复方案**：对 `Root1: AnyObject`、`Root2: AnyObject`、`Root3: AnyObject` 使用 `[weak object1, weak object2, weak object3]` 弱引用捕获（保持签名兼容）。

#### 6. `TakeWhileLifetime` 在初始化时无条件提前订阅上游，且下游 `cancel()` 无法取消上游
- **代码位置**：[CombineCocoaKit/Classes/Cocoa/Runtime/TakeWhile.swift](CombineCocoaKit/Classes/Cocoa/Runtime/TakeWhile.swift)（第 16-42 行）
- **复现测试**：`RiskVerificationTests.takeWhileLifetime_downstreamCancelDoesNotCancelUpstream()`
- **实测现象**：
  1. 仅调用 `upstream.take(whileLifetimeOf: owner)` 尚未 `sink` 时，`subscribedBeforeSink` **实测已为 `true`**；
  2. 下游调用 `c.cancel()` 后，上游 `upstreamCancelled` **实测为 `false`**，上游订阅一直泄漏到 `owner` 销毁。
- **安全修复方案**：不在 `init` 中直接订阅上游，而是在 `receive(subscriber:)` 中将 `upstream.prefix(untilOutputFrom: lifetime)` 转发给 `subscriber`（或自定义 Subscription 同时管理 upstream 与 lifetime 订阅并在 `cancel()` 时一并取消）。

---

### （二）数据丢失与状态污染

#### 7. `DemandBuffer` 在背压下（如 `.max(1)`）遇到完成事件会清空尚未消费的缓存元素
- **代码位置**：[CombineCocoaKit/Classes/Publishers/DemandBuffer.swift](CombineCocoaKit/Classes/Publishers/DemandBuffer.swift)（第 64-70、100-112 行）
- **复现测试**：
  - `RiskVerificationTests.demandBuffer_backpressureDropsRemainingBufferOnCompletion()`
  - `RiskVerificationTests.replaySubject_completedBeforeSubscribe_demandZeroLeavesPendingCompletion()`
- **实测现象**：
  1. `AnyPublisher.create` 连续发送 `1, 2, 3` 并 `.finished`，下游每次按 `.max(1)` 分步请求，期望收到 `[1, 2, 3]`，**实测只收到 `[1]`**，其余 `[2, 3]` 在第一次 `flush()` 末尾被 `if let completion = completion { buffer = [] ... }` 直接丢弃。
  2. 已完成的 `ReplaySubject(bufferSize: 2)` 缓存了 `[10, 20]`，下游按 `.max(1)` 请求时，**实测只收到 `[10]`，丢失了 `20`**。
  3. 此外，`complete(completion:)` 方法未加 `lock.lock()`。
- **安全修复方案**：
  - 在 `complete(completion:)` 中加上 `lock.lock(); defer { lock.unlock() }`；
  - 在 `flush(adding:)` 第 105 行增加 `buffer.isEmpty` 条件：`if buffer.isEmpty, let completion = completion { ... }`，确保缓冲区元素按 demand 全部消费完之后才发送 `completion`；
  - 将 `ReplaySubject.receive(subscriber:)` 中 `subscriber.receive(subscription: subscription)` 移到 `subscription.replay(...)` 之前（或由 `DemandBuffer` 在首次 `request` 时安全刷出）。

#### 8. `RemoveAllDuplicates` 多个订阅者共享同一个 `seen` 集合导致后续订阅者收不到数据
- **代码位置**：[CombineCocoaKit/Classes/Operators/RemoveAllDuplicates.swift](CombineCocoaKit/Classes/Operators/RemoveAllDuplicates.swift)（第 25-69 行）
- **复现测试**：`RiskVerificationTests.removeAllDuplicates_multipleSubscribersShareSeenState()`
- **实测现象**：对同一个 `removeAllDuplicates()` Publisher 订阅两次，第一个订阅者收到 `[1, 2, 3]`，**第二个订阅者实测收到 `[]`（空数组）**；且闭包内修改 `seen` 无锁保护。
- **安全修复方案**：在 `removeAllDuplicates` 内部每次订阅时隔离状态，或加锁并在 `handleEvents(receiveSubscription:)` / 每个订阅周期内维护独立的 `seen` 集合（为保持返回类型 `Publishers.Filter<Self>` 不变，亦或改为 `Deferred` 返回 `AnyPublisher` / 自定义 Publisher；若需 100% 保持原返回类型签名，可在文档与实现中权衡）。

#### 9. `Publishers.Create` 返回自定义 `Cancellable` 或下游持有 `Subscription` 时，完成后不执行清理
- **代码位置**：[CombineCocoaKit/Classes/Operators/Create.swift](CombineCocoaKit/Classes/Operators/Create.swift)（第 120-137 行）
- **复现测试**：
  - `RiskVerificationTests.createPublisher_customCancellableNotCancelledOnCompletion()`
  - `RiskVerificationTests.createPublisher_anyCancellableNotCalledWhenSubscriptionRetainedByDownstream()`
- **实测现象**：
  1. 当 `Create` 工厂闭包返回自定义 `Cancellable`（不在 `deinit` 中自调 `cancel()`）时，发送 `.finished` 后 `cleanup.isCancelled` **实测为 `false`**；
  2. 当下游 `Subscriber` 仍持有 `Subscription` 引用未释放时，即使返回的是 `AnyCancellable`，发送 `.finished` 后 `cleanupCalled` **实测也为 `false`**。
- **安全修复方案**：在 `Create.Subscription` 的 `onCompletion` 回调中，调用 `self?.buffer.complete(completion: $0)` 后立即执行 `self?.cancelable?.cancel(); self?.cancelable = nil`，并在 `cancel()` 中同样置空 `self.cancelable = nil`。

---

### （三）UIKit 绑定与控件扩展缺陷

#### 10. `UIView+Combine.swift` 漏写 `extension UIView: LCombineXCompatible`
- **代码位置**：[CombineCocoaKit/Classes/Cocoa/UIKit/UIView+Combine.swift](CombineCocoaKit/Classes/Cocoa/UIKit/UIView+Combine.swift)（第 12-18 行）
- **复现测试**：`RiskVerificationTests.uiView_missingLCombineXCompatibleConformance()`
- **实测现象**：代码中只在 `UIControl`、`UILabel`、`UIImageView` 等几个子类上分别声明了 `LCombineXCompatible`，而未在基类 `UIView` 上声明，导致 `UIView() is LCombineXCompatible` **实测为 `false`**，普通 `UIView` 实例调用 `view.lx.twoBind(...)` 直接编译报错。
- **安全修复方案**：在 `UIView+Combine.swift` 中添加 `extension UIView: LCombineXCompatible {}`，并移除 `UIView` 子类（如 `UIControl`、`UILabel`、`UIScrollView` 等）上的冗余重复声明以避免编译器警告。

#### 11. `UIView.lx.twoBind` 强持有视图导致泄漏，且仅实现了单向绑定
- **代码位置**：[CombineCocoaKit/Classes/Cocoa/UIKit/UIView+Combine.swift](CombineCocoaKit/Classes/Cocoa/UIKit/UIView+Combine.swift)（第 14-17 行）
- **复现测试**：`RiskVerificationTests.uiViewTwoBind_isOneWayAndStronglyRetainsView()`
- **实测现象**：`twoBind` 内部直接调用系统 `published.assign(to: keyPath, on: self.base)`，导致 `AnyCancellable` 强持有视图（作用域结束后 `weakSlider` **实测不为 `nil`**），且修改视图属性无法反向更新 `@Published`（`state.value` **实测仍为 `0.2`**）。
- **安全修复方案**：将 `twoBind` 内部改为通过 `UIBinder(target: self.base) { view, val in view[keyPath: keyPath] = val }` 进行弱引用主线程绑定，并修正文档注释说明其为单向 KeyPath 绑定。

#### 12. `<->` 双向绑定：控件默认空值覆盖 `@Published` 初始值 & `cancel()` 仅取消单向
- **代码位置**：[CombineCocoaKit/Classes/Common/BinderProtocol.swift](CombineCocoaKit/Classes/Common/BinderProtocol.swift)（第 18-22 行）
- **复现测试**：
  - `RiskVerificationTests.twoWayBindOperator_overwritesPublishedInitialValueWithEmptyControlValue()`
  - `RiskVerificationTests.twoWayBindOperator_cancelOnlyStopsOneDirection()`
- **实测现象**：
  1. `@Published var username = "PresetUser"` 与新建的 `UITextField()`（默认 `text == ""`）执行 `<->` 后，`vm.username` **实测被同步覆盖成了 `""`**；
  2. 对 `<->` 返回的 `AnyCancellable` 调用 `c.cancel()` 后，在 `textField` 上输入并触发 `.editingChanged`，`vm.username` **实测依然被改成了 `"ModifiedAfterCancel"`**。
- **安全修复方案**：
  - 在 `ControlPropertyBinder` 或 `<->` 中：控件到模型的订阅跳过初始同步值（`.dropFirst()`），使得绑定建立时以 `@Published` 模型的值为准初始化控件；
  - 使用可取消的订阅替代无法返回 `AnyCancellable` 的 `a.assign(to: &b)`（或配合防重入标记），并返回同时取消双向订阅的 `AnyCancellable`。

#### 13. `UIControl.lx.controlProperty` 在外部取消订阅后仍不移除控件上的 Target
- **代码位置**：[CombineCocoaKit/Classes/Cocoa/UIKit/UIControl+ControlPropertyBinder.swift](CombineCocoaKit/Classes/Cocoa/UIKit/UIControl+ControlPropertyBinder.swift)（第 28-37 行）
- **复现测试**：`RiskVerificationTests.controlProperty_doesNotRemoveTargetWhenSubscriptionCancelled()`
- **实测现象**：对 `textField.lx.value.sink { ... }` 订阅并立即 `cancel()` 3 次后，`textField.allTargets` 中**实测残留了 3 个 `CombineControlTarget` 实例**（仅在 `textField` 销毁时才会移除）。
- **安全修复方案**：将 `controlProperty` 的 Publisher 侧改为按需惰性订阅：`Deferred { [weak base = self.base] () -> AnyPublisher<Value, Never> in guard let base = base else { return Empty().eraseToAnyPublisher() }; return base.lx.controlEvent(events).map(getter).prepend(getter(base)).eraseToAnyPublisher() }.eraseToAnyPublisher()`。这样：
  1. 仅使用 Binder 写入时完全不会挂载 Target；
  2. 每次下游订阅时自动发送一次当前值并在 `cancel()` 时立即调用 `removeTarget` 清理。

#### 14. `UITableView.lx.didEndEditingRowPublisher` 在代理传入 `nil` 时发出空 `IndexPath()` 导致越界隐患
- **代码位置**：[CombineCocoaKit/Classes/Cocoa/UIKit/UITableView+Combine.swift](CombineCocoaKit/Classes/Cocoa/UIKit/UITableView+Combine.swift)（第 135-140、224 行）
- **复现测试**：`RiskVerificationTests.tableView_didEndEditingRowWithNilEmitsEmptyIndexPath()`
- **实测现象**：UIKit 的 `tableView(_:didEndEditingRowAt:)` 参数类型为 `IndexPath?`。当传入 `nil` 时，代码中 `values[1] as? IndexPath ?? IndexPath()` 发出了 `count == 0` 的空 `IndexPath()`，下游一旦访问 `indexPath.row` 即触发 `NSInvalidArgumentException` 崩溃。
- **安全修复方案**：将 `UITableView+Combine.swift`、`UITextField+Combine.swift`、`UITextView+Combine.swift`、`WKWebView+Combine.swift` 中的 `map { ... ?? DefaultObject() }` 改为 `compactMap` 过滤掉 `nil` 或类型不匹配的值。

---

### （四）DelegateProxy、WebKit、UIBarButtonItem 与 Runtime 隐患

#### 15. `DelegateProxy` 共用单一 `AssociateKeys.isSwizzled` 导致同一对象的第二个 Delegate 槽位失效
- **代码位置**：[CombineCocoaKit/Classes/Cocoa/Runtime/DelegateProxy.swift](CombineCocoaKit/Classes/Cocoa/Runtime/DelegateProxy.swift)（第 87-89、133 行）
- **复现测试**：`RiskVerificationTests.delegateProxy_sharedIsSwizzledKeyBreaksSecondDelegateSlot()`
- **实测现象**：当同一对象拥有两个 delegate 属性并分别创建 `DelegateProxy` 后，由于动态子类上的 `AssociateKeys.isSwizzled` 已被第一个 setter 置为 `true`，第二个 setter 不会被 swizzle。外部随后对第二个 delegate 赋值时直接覆盖了 Proxy，导致第二个 Publisher 收到事件次数**实测为 `0`（期望为 `1`）**。
- **安全修复方案**：在 `DelegateProxy._proxy` 中使用基于 `setter` 的独立关联键（如 `AssociateKey<Bool>(setter.interopAlias)`）替代全局唯一的 `AssociateKeys.isSwizzled`。

#### 16. `DelegateProxy.intercept` 拦截子类未手写 `@objc` 实现的 Selector 时触发 Unrecognized Selector 崩溃
- **代码位置**：[CombineCocoaKit/Classes/Cocoa/Runtime/DelegateProxy.swift](CombineCocoaKit/Classes/Cocoa/Runtime/DelegateProxy.swift)（第 38-40、71-83 行）
- **复现测试**：`RiskVerificationTests.delegateProxy_interceptUnimplementedSelectorBreaksForwardingTarget()`
- **实测现象**：当 `interceptedSelectors` 包含某个 Proxy 子类未显式手写 `@objc` 实现的 selector 时，`responds(to:)` 返回 `true`，而 `forwardingTarget(for:)` 返回 `nil`，导致 Objective-C 消息发送必崩。
- **安全修复方案**：
  - 在 `responds(to:)` 中，对于 `interceptedSelectors` 中的 selector，检查 `super.responds(to: selector) || (forwardee?.responds(to: selector) ?? false)`；
  - 在 `forwardingTarget(for:)` 中，若 `!super.responds(to: selector)`，即使在 `interceptedSelectors` 中也安全转发给 `forwardee`，杜绝崩溃。

#### 17. `WKWebView.lx.didFailLoad` 遗漏 `webView(_:didFail:withError:)` & `UIImagePickerController` 代理缺少协议声明 & `UIBarButtonItem` 后置赋值覆盖
- **代码位置**：
  - [CombineCocoaKit/Classes/Cocoa/UIKit/WKWebView+Combine.swift](CombineCocoaKit/Classes/Cocoa/UIKit/WKWebView+Combine.swift)（第 46-76 行）
  - [CombineCocoaKit/Classes/Cocoa/UIKit/UIImagePickerController+Combine.swift](CombineCocoaKit/Classes/Cocoa/UIKit/UIImagePickerController+Combine.swift)（第 102 行）
  - [CombineCocoaKit/Classes/Cocoa/UIKit/UIBarButtonItem+Combine.swift](CombineCocoaKit/Classes/Cocoa/UIKit/UIBarButtonItem+Combine.swift)（第 34-70 行）
- **复现测试**：
  - `RiskVerificationTests.wkWebView_didFailLoadMissesCommittedNavigationFailure()`（实测 `failCount == 0`）
  - `RiskVerificationTests.imagePickerController_delegateProxyMissingNavigationControllerDelegateConformance()`（实测 `conformsToNavDelegate == false`）
  - `RiskVerificationTests.barButtonItem_settingTargetAfterSubscribeBreaksPublisher()`（实测 `publisherCount == 0`）
- **安全修复方案**：
  - 在 `WKWebViewNavigationDelegate` 中补充实现 `webView(_:didFail:withError:)`，并在 `didFailLoad` 中合并两个失败 selector 的流；
  - 为 `ImagePickerControllerDelegate` 补充声明 `UINavigationControllerDelegate`；
  - 在 `UIBarButtonItemTapTarget` 中对 `setTarget:` / `setAction:` 进行 swizzle 拦截（或更新 `forwardTarget` / `forwardAction`），并使用 `UIApplication.shared.sendAction` 转发以支持响应者链。

#### 18. `ObjCSelector` 类型编码错误与 `NSObject+intercept.swift` 第 221 行转发 Selector 误写
- **代码位置**：
  - [CombineCocoaKit/Classes/Cocoa/Runtime/Objc+Const.swift](CombineCocoaKit/Classes/Cocoa/Runtime/Objc+Const.swift)（第 29-35 行）
  - [CombineCocoaKit/Classes/Cocoa/Runtime/NSObject+intercept.swift](CombineCocoaKit/Classes/Cocoa/Runtime/NSObject+intercept.swift)（第 221 行）
- **复现测试**：
  - `RiskVerificationTests.objcSelector_methodTypeEncodingMismatch()`
  - `RiskVerificationTests.nsObjectIntercept_wrongSelectorInSuperForwardInvocation()`
- **实测现象**：`methodSignatureForSelector:` 和 `class` 的类型编码均被误写为 `"v@::"`；`NSObject+intercept.swift` 第 221 行误取了 `ObjCSelector.methodSignatureForSelector.getMethod(in: perceivedClass)`。
- **安全修复方案**：将 `methodSignatureForSelector` 的类型编码修正为 `"@@::"`，`class` 修正为 `"#@:"`；将 `NSObject+intercept.swift` 第 221 行修正为 `ObjCSelector.forwardInvocation.getMethod(in: perceivedClass)`。

---

## 三、常规场景未复现或已被底层机制缓解的猜测（共 4 项）

以下 4 项经过单元测试实测（`Passed`），在常规使用路径下**不会触发 Bug**，原因如下：

### 1. `Publishers.Create` 配合 `AnyCancellable` 与系统 `.sink` 时会自动触发清理闭包
- **代码位置**：[CombineCocoaKit/Classes/Operators/Create.swift](CombineCocoaKit/Classes/Operators/Create.swift) & [CombineCocoaKit/Classes/Cocoa/UIKit/UIImagePickerController+Combine.swift](CombineCocoaKit/Classes/Cocoa/UIKit/UIImagePickerController+Combine.swift)
- **未复现原因**：
  - 当使用系统 `.sink` 订阅 `UIImagePickerController.lx.createWithParent` 时，一旦 `subscriber.send(completion: .finished)` 被调用，系统 `Subscribers.Sink` 会立刻断开并释放对上游 `Create.Subscription` 的引用。
  - `Create.Subscription` 销毁时，其存储属性 `private var cancelable: Cancellable?`（存放的是 `AnyCancellable`）随之销毁，而 `AnyCancellable.deinit` 会自动调用 `cancel()`，从而间接触发了 `dismissViewController`。
- **结论**：虽然常规 `.sink` + `AnyCancellable` 下因 `deinit` 连锁反应未出问题，但为了修复第二部分第 9 项（自定义 `Cancellable` 或下游保留 `Subscription` 时的泄漏），仍应在 `Create.Subscription` 的 `onCompletion` 中显式调用 `cancelable?.cancel()`。

### 2. `UIImagePickerController.lx.didFinishPickingMediaWithInfo` 的 `[InfoKey: AnyObject]` 转型在 ObjC 桥接下正常
- **代码位置**：[CombineCocoaKit/Classes/Cocoa/UIKit/UIImagePickerController+Combine.swift](CombineCocoaKit/Classes/Cocoa/UIKit/UIImagePickerController+Combine.swift)（第 40-45 行）
- **验证测试**：`RiskVerificationTests.imagePickerController_didFinishAndCreateWithParentBehavior()`（Passed）
- **未复现原因**：因为 `imagePickerController(_:didFinishPickingMediaWithInfo:)` 是 `@objc` 方法，入参字典通过 `NSDictionary` 桥接进入 Swift 时，字典中的 Swift 值类型也会被自动装箱为 `_SwiftValue`（符合 `AnyObject`），所以 `values[1] as? [UIImagePickerController.InfoKey: AnyObject]` 不会转型失败返回空字典。
- **结论**：无需改动公开返回类型签名，以免破坏外部已写了类型注解的调用方。

### 3. `UIScrollView.lx.willEndDraggingPublisher` 在同步回调内读写 `targetContentOffset` 指针正常
- **代码位置**：[CombineCocoaKit/Classes/Cocoa/UIKit/UIScrollView+Combine.swift](CombineCocoaKit/Classes/Cocoa/UIKit/UIScrollView+Combine.swift)（第 62-71 行）
- **验证测试**：`RiskVerificationTests.scrollView_willEndDraggingPointerAccess()`（Passed）
- **未复现原因**：虽然 `rawPointer.bindMemory(to: CGPoint.self, capacity: MemoryLayout<CGPoint>.size)` 的 `capacity` 传了 16（正确应为 `1`），但由于下游只访问 `pointee`（即第 0 个元素），在同步回调期间不会越界。
- **结论**：可顺手将 `capacity` 改为 `1`（或 `assumingMemoryBound(to: CGPoint.self)`），完全兼容且更规范。

### 4. `NSObject.cx.publish` 对类中已声明方法的结构体参数（如 `CGRect`）解包正常
- **代码位置**：[CombineCocoaKit/Classes/Cocoa/Runtime/NSObject+intercept.swift](CombineCocoaKit/Classes/Cocoa/Runtime/NSObject+intercept.swift)（第 140-148、365-437 行）
- **验证测试**：`RiskVerificationTests.nsObjectIntercept_publishMethodArguments()`（Passed）
- **未复现原因**：`intercept(_:)` 入口处要求 `class_getInstanceMethod(self.objcClass, selector) != nil`，因此第 140 行 `method.flatMap(method_getTypeEncoding)` 总是命中真实的方法签名，不会走到第 143-148 行的单字节截断 fallback 分支；同时 `unpackInvocation` 的 `.undefined` 分支通过 `NSGetSizeAndAlignment` 正确将 `CGRect` 包装成了 `NSValue`。
- **结论**：常规方法拦截完全正常，无需大改。

---

## 四、分阶段安全修复路线图

1. **阶段一：修复 Publishers / Subjects / Operators 层的内存泄漏与数据丢失**
   - 修改 `DemandBuffer.swift`：为 `complete` 加锁，并在 `flush` 中增加 `buffer.isEmpty` 判断。
   - 修改 `Create.swift`：在 `onCompletion` 中调用 `self?.cancelable?.cancel(); self?.cancelable = nil`。
   - 修改 `CurrentValueRelay.swift`、`PassthroughRelay.swift`、`ReplaySubject.swift`：修复取消/完成后的 `subscriptions` 数组残留及 `CurrentValueRelay.cancel()` 误发 `.finished` 问题。
   - 修改 `RemoveAllDuplicates.swift` 与 `AssignToMany.swift`：修复多订阅状态共享与目标强引用泄漏。
2. **阶段二：修复 Runtime 与 DelegateProxy 层问题**
   - 修改 `Objc+Const.swift` 与 `NSObject+intercept.swift`：修正类型编码与 `forwardInvocation` 选择器。
   - 修改 `TakeWhile.swift`：按需订阅并在下游 `cancel()` 时取消上游订阅。
   - 修改 `DelegateProxy.swift`：按 `setter` 隔离 `isSwizzled` 关联键，并完善 `responds(to:)` 与 `forwardingTarget(for:)` 的安全回退。
3. **阶段三：修复 UIKit 绑定与控件扩展问题**
   - 修改 `UIView+Combine.swift`：为 `UIView` 补充 `LCombineXCompatible` 并将 `twoBind` 改为弱引用绑定。
   - 修改 `BinderProtocol.swift` 与 `UIControl+ControlPropertyBinder.swift`：修复 `<->` 初始值覆盖与单向取消问题，将 `controlProperty` 改为按需挂载/移除 Target。
   - 修改 `UITableView+Combine.swift`、`WKWebView+Combine.swift`、`UIImagePickerController+Combine.swift`、`UIBarButtonItem+Combine.swift`：修复空 `IndexPath()`、补齐 `didFail:withError:`、补齐 `UINavigationControllerDelegate`、支持 `UIBarButtonItem` 后置 `target/action` 拦截。
4. **阶段四：补齐 `public` 权限与工程配置，运行全量测试回归验证**
   - 为 `Relay.swift`、`AnyBinder.swift`、`BinderProtocol.swift`、`UIControl+ControlPropertyBinder.swift`、`NSTextStorage+Combine.swift` 补齐 `public` 修饰符。
   - 修复 `CombineCocoaKit.h` 自引用并在 `CombineCocoaKit.podspec` 中补充 `WebKit`。
   - 运行 `xcodebuild test` 确保全部 40 个单元测试 100% 通过。
