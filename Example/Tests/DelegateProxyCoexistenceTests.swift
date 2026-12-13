import Testing
import UIKit
import Combine
@testable import ExampleApp

private final class TableDelegateRecorder: NSObject, UITableViewDelegate, UITableViewDataSource, UIScrollViewDelegate {
    var willDisplayCount = 0
    var didSelectCount = 0
    var didScrollCount = 0
    var heightForRow: CGFloat = 44

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 30 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell") ?? UITableViewCell(style: .default, reuseIdentifier: "cell")
        cell.textLabel?.text = "\(indexPath.row)"
        return cell
    }
    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        willDisplayCount += 1
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        didSelectCount += 1
    }
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        heightForRow
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        didScrollCount += 1
    }
}

private final class ScrollDelegateRecorder: NSObject, UIScrollViewDelegate {
    var didScrollCount = 0
    func scrollViewDidScroll(_ scrollView: UIScrollView) { didScrollCount += 1 }
}

@Suite("DelegateProxy coexistence")
struct DelegateProxyCoexistenceTests {

    @Test("willDisplay — delegate set before publisher, both receive")
    @MainActor
    func willDisplay_delegateSetBeforePublisher_bothReceive() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let recorder = TableDelegateRecorder()
        tableView.delegate = recorder
        tableView.dataSource = recorder

        var published: [(UITableViewCell, IndexPath)] = []
        tableView.lx.willDisplayCellPublisher
            .sink { published.append(($0.cell, $0.indexPath)) }
            .store(in: &cancellables)

        let cell = UITableViewCell()
        let indexPath = IndexPath(row: 3, section: 0)
        tableView.delegate?.tableView?(tableView, willDisplay: cell, forRowAt: indexPath)

        #expect(recorder.willDisplayCount == 1)
        #expect(published.count == 1)
        #expect(published.first?.1 == indexPath)
        #expect(published.first?.0 === cell)
    }

    @Test("willDisplay — delegate set after publisher, both receive")
    @MainActor
    func willDisplay_delegateSetAfterPublisher_bothReceive() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let recorder = TableDelegateRecorder()
        tableView.dataSource = recorder

        var publishedCount = 0
        tableView.lx.willDisplayCellPublisher
            .sink { _ in publishedCount += 1 }
            .store(in: &cancellables)

        tableView.delegate = recorder
        tableView.delegate?.tableView?(tableView, willDisplay: UITableViewCell(), forRowAt: IndexPath(row: 0, section: 0))

        #expect(recorder.willDisplayCount == 1)
        #expect(publishedCount == 1)
    }

    @Test("willDisplay — replacing delegate after publisher, new delegate and publisher receive")
    @MainActor
    func willDisplay_delegateReplacedAfterPublisher_newDelegateAndPublisherReceive() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let oldRecorder = TableDelegateRecorder()
        let newRecorder = TableDelegateRecorder()
        tableView.delegate = oldRecorder
        tableView.dataSource = oldRecorder

        var publishedCount = 0
        tableView.lx.willDisplayCellPublisher
            .sink { _ in publishedCount += 1 }
            .store(in: &cancellables)

        tableView.delegate = newRecorder
        tableView.delegate?.tableView?(tableView, willDisplay: UITableViewCell(), forRowAt: IndexPath(row: 1, section: 0))

        #expect(oldRecorder.willDisplayCount == 0)
        #expect(newRecorder.willDisplayCount == 1)
        #expect(publishedCount == 1)
    }

    @Test("UITableView — scroll and table publishers coexist with delegate")
    @MainActor
    func tableView_scrollAndTablePublishersCoexistWithDelegate() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let recorder = TableDelegateRecorder()
        tableView.delegate = recorder
        tableView.dataSource = recorder

        var willDisplayCount = 0
        var didScrollCount = 0
        tableView.lx.willDisplayCellPublisher
            .sink { _ in willDisplayCount += 1 }
            .store(in: &cancellables)
        tableView.lx.didScrollPublisher
            .sink { didScrollCount += 1 }
            .store(in: &cancellables)

        tableView.delegate?.tableView?(tableView, willDisplay: UITableViewCell(), forRowAt: IndexPath(row: 0, section: 0))
        (tableView.delegate as? UIScrollViewDelegate)?.scrollViewDidScroll?(tableView)

        #expect(recorder.willDisplayCount == 1)
        #expect(willDisplayCount == 1)
        #expect(recorder.didScrollCount == 1)
        #expect(didScrollCount == 1)
    }

    @Test("UIScrollView — didScroll publisher and delegate both receive")
    @MainActor
    func scrollView_didScroll_bothReceive() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let recorder = ScrollDelegateRecorder()
        scrollView.delegate = recorder

        var publishedCount = 0
        scrollView.lx.didScrollPublisher
            .sink { publishedCount += 1 }
            .store(in: &cancellables)

        scrollView.delegate?.scrollViewDidScroll?(scrollView)

        #expect(recorder.didScrollCount == 1)
        #expect(publishedCount == 1)
    }

    @Test("didSelect — publisher and delegate both receive")
    @MainActor
    func didSelect_bothReceive() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let recorder = TableDelegateRecorder()
        tableView.delegate = recorder
        tableView.dataSource = recorder

        var published: [IndexPath] = []
        tableView.lx.didSelectRowPublisher
            .sink { published.append($0) }
            .store(in: &cancellables)

        let indexPath = IndexPath(row: 5, section: 0)
        tableView.delegate?.tableView?(tableView, didSelectRowAt: indexPath)

        #expect(recorder.didSelectCount == 1)
        #expect(published == [indexPath])
    }

    @Test("heightForRowAt — publisher observes, delegate provides return value")
    @MainActor
    func heightForRowAt_publisherObservesAndDelegateProvidesReturnValue() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let recorder = TableDelegateRecorder()
        recorder.heightForRow = 66
        tableView.delegate = recorder
        tableView.dataSource = recorder

        var publishedCount = 0
        tableView.lx.heightForRowAtPublisher
            .sink { _ in publishedCount += 1 }
            .store(in: &cancellables)

        let height = tableView.delegate?.tableView?(tableView, heightForRowAt: IndexPath(row: 0, section: 0))

        #expect(height == 66)
        #expect(publishedCount == 1)
    }

    @Test("willBeginDragging — publisher and proxy both receive")
    @MainActor
    func tableView_willBeginDragging_bothReceive() {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let recorder = TableDelegateRecorder()
        tableView.delegate = recorder
        tableView.dataSource = recorder

        var publishedCount = 0
        tableView.lx.willBeginDraggingPublisher
            .sink { publishedCount += 1 }
            .store(in: &cancellables)

        (tableView.delegate as? UIScrollViewDelegate)?.scrollViewWillBeginDragging?(tableView)

        #expect(publishedCount == 1)
    }

    @Test("willDisplay — real layout path, delegate and publisher both receive")
    @MainActor
    func willDisplay_realDisplay_bothReceive() async throws {
        var cancellables = Set<AnyCancellable>()
        defer { cancellables.removeAll() }

        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        let recorder = TableDelegateRecorder()
        tableView.delegate = recorder
        tableView.dataSource = recorder

        var publishedCount = 0
        tableView.lx.willDisplayCellPublisher
            .sink { _ in publishedCount += 1 }
            .store(in: &cancellables)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.addSubview(tableView)
        window.makeKeyAndVisible()
        tableView.reloadData()
        tableView.layoutIfNeeded()

        try await Task.sleep(nanoseconds: 500_000_000)

        #expect(recorder.willDisplayCount > 0)
        #expect(publishedCount > 0)
        #expect(recorder.willDisplayCount == publishedCount)
        _ = window
    }
}
