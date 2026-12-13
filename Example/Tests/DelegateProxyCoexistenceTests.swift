import XCTest
import UIKit
import Combine
import CombineCocoaKit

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

final class DelegateProxyCoexistenceTests: XCTestCase {
    private var cancellables: Set<AnyCancellable> = []

    override func tearDown() {
        cancellables.removeAll()
        super.tearDown()
    }

    // delegate 先设置，之后订阅 publisher：两者都应收到 willDisplay
    func testWillDisplay_delegateSetBeforePublisher_bothReceive() {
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

        XCTAssertEqual(recorder.willDisplayCount, 1, "外部 delegate 的 willDisplay 应被调用")
        XCTAssertEqual(published.count, 1, "willDisplayCellPublisher 应收到事件")
        XCTAssertEqual(published.first?.1, indexPath)
        XCTAssertTrue(published.first?.0 === cell)
        _ = recorder
    }

    // 先订阅 publisher，之后再设置 delegate：两者都应收到 willDisplay
    func testWillDisplay_delegateSetAfterPublisher_bothReceive() {
        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let recorder = TableDelegateRecorder()
        tableView.dataSource = recorder

        var publishedCount = 0
        tableView.lx.willDisplayCellPublisher
            .sink { _ in publishedCount += 1 }
            .store(in: &cancellables)

        tableView.delegate = recorder

        tableView.delegate?.tableView?(tableView, willDisplay: UITableViewCell(), forRowAt: IndexPath(row: 0, section: 0))

        XCTAssertEqual(recorder.willDisplayCount, 1, "publisher 之后设置的 delegate 仍应收到 willDisplay")
        XCTAssertEqual(publishedCount, 1, "willDisplayCellPublisher 应收到事件")
        _ = recorder
    }

    // 订阅后更换 delegate：publisher 继续工作，新 delegate 收到、旧 delegate 不再收到
    func testWillDisplay_delegateReplacedAfterPublisher_newDelegateAndPublisherReceive() {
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

        XCTAssertEqual(oldRecorder.willDisplayCount, 0)
        XCTAssertEqual(newRecorder.willDisplayCount, 1)
        XCTAssertEqual(publishedCount, 1)
        _ = (oldRecorder, newRecorder)
    }

    // UITableView 上同时订阅 UIScrollViewDelegate 与 UITableViewDelegate 的 publisher
    func testTableView_scrollAndTablePublishersCoexistWithDelegate() {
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

        XCTAssertEqual(recorder.willDisplayCount, 1)
        XCTAssertEqual(willDisplayCount, 1)
        XCTAssertEqual(recorder.didScrollCount, 1, "外部 delegate 的 scrollViewDidScroll 应被调用")
        XCTAssertEqual(didScrollCount, 1, "didScrollPublisher 应收到事件")
        _ = recorder
    }

    // 纯 UIScrollView：delegate 与 didScrollPublisher 同存
    func testScrollView_didScroll_bothReceive() {
        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let recorder = ScrollDelegateRecorder()
        scrollView.delegate = recorder

        var publishedCount = 0
        scrollView.lx.didScrollPublisher
            .sink { publishedCount += 1 }
            .store(in: &cancellables)

        scrollView.delegate?.scrollViewDidScroll?(scrollView)

        XCTAssertEqual(recorder.didScrollCount, 1)
        XCTAssertEqual(publishedCount, 1)
        _ = recorder
    }

    // didSelect 同存
    func testDidSelect_bothReceive() {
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

        XCTAssertEqual(recorder.didSelectCount, 1)
        XCTAssertEqual(published, [indexPath])
        _ = recorder
    }

    // 有返回值的 delegate 方法：publisher 只观察，返回值仍来自外部 delegate
    func testHeightForRowAt_publisherObservesAndDelegateProvidesReturnValue() {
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

        XCTAssertEqual(height, 66)
        XCTAssertEqual(publishedCount, 1)
        _ = recorder
    }

    // scrollViewWillBeginDragging 在旧实现中 Proxy 没有对应方法，publisher 与 delegate 无法同存
    func testTableView_willBeginDragging_bothReceive() {
        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let recorder = TableDelegateRecorder()
        tableView.delegate = recorder
        tableView.dataSource = recorder

        var publishedCount = 0
        tableView.lx.willBeginDraggingPublisher
            .sink { publishedCount += 1 }
            .store(in: &cancellables)

        (tableView.delegate as? UIScrollViewDelegate)?.scrollViewWillBeginDragging?(tableView)

        XCTAssertEqual(publishedCount, 1)
        _ = recorder
    }

    // 真实显示流程：tableView 进入 window 后，delegate 与 publisher 都应收到 willDisplay
    func testWillDisplay_realDisplay_bothReceive() {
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

        let exp = expectation(description: "display")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { exp.fulfill() }
        wait(for: [exp], timeout: 2)

        XCTAssertGreaterThan(recorder.willDisplayCount, 0, "真实显示时外部 delegate 应收到 willDisplay")
        XCTAssertGreaterThan(publishedCount, 0, "真实显示时 publisher 应收到 willDisplay")
        XCTAssertEqual(recorder.willDisplayCount, publishedCount)
        _ = recorder
        _ = window
    }
}
