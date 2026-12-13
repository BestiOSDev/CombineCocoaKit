import Testing
import UIKit
import Combine
@testable import ExampleApp

private final class BarButtonForwardProbe: NSObject {
    var hit = 0
    @objc func handle(_ sender: Any?) { hit += 1 }
}

@Suite("ControlTarget publishers")
struct ControlTargetPublisherTests {

    @Test("UIBarButtonItem.tapPublisher — multiple subscribers all receive")
    @MainActor
    func barButtonItem_multipleSubscribers_allReceive() throws {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let item = UIBarButtonItem(title: "Add", style: .plain, target: nil, action: nil)
        var count1 = 0
        var count2 = 0

        item.lx.tapPublisher.sink { _ in count1 += 1 }.store(in: &cancellables)
        item.lx.tapPublisher.sink { _ in count2 += 1 }.store(in: &cancellables)

        let target = try #require(item.target as? NSObject)
        let action = try #require(item.action)
        target.perform(action, with: item)

        #expect(count1 == 1)
        #expect(count2 == 1)
    }

    @Test("UIBarButtonItem.tapPublisher — forwards existing target/action")
    @MainActor
    func barButtonItem_forwardsExistingTargetAction() throws {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let probe = BarButtonForwardProbe()
        let item = UIBarButtonItem(
            title: "Add",
            style: .plain,
            target: probe,
            action: #selector(BarButtonForwardProbe.handle(_:))
        )
        var publisherHits = 0

        item.lx.tapPublisher.sink { _ in publisherHits += 1 }.store(in: &cancellables)

        let target = try #require(item.target as? NSObject)
        let action = try #require(item.action)
        target.perform(action, with: item)

        #expect(publisherHits == 1)
        #expect(probe.hit == 1)
    }

    @Test("UIControl.controlEvent / tapPublisher — multiple subscribers all receive")
    @MainActor
    func controlEvent_multipleSubscribers_allReceive() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let button = UIButton(type: .system)
        var count1 = 0
        var count2 = 0

        button.lx.controlEvent(.touchUpInside).sink { _ in count1 += 1 }.store(in: &cancellables)
        button.lx.tapPublisher.sink { _ in count2 += 1 }.store(in: &cancellables)

        button.sendActions(for: .touchUpInside)

        #expect(count1 == 1)
        #expect(count2 == 1)
    }

    @Test("UIGestureRecognizer.tapPublisher — independent subscribe/cancel does not crash")
    @MainActor
    func gestureRecognizer_multipleSubscriptions_canCancelWithoutCrash() {
        let tap = UITapGestureRecognizer()
        let c1 = tap.lx.tapPublisher.sink { _ in }
        let c2 = tap.lx.tapPublisher.sink { _ in }
        c1.cancel()
        c2.cancel()
    }
}
