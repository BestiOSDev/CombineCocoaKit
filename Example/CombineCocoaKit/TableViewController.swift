//
//  TableTableViewController.swift
//  LCombineExtension_Example
//
//  Created by dongzb01 on 2022/8/4.
//

import UIKit
import Combine
import SnapKit
import CombineCocoaKit

class TableViewController: UIViewController {
    
    var cancelables: Set<AnyCancellable> = []
    let tableView = UITableView(frame: .zero, style: .grouped)
    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "TableViewController"
        self.view.addSubview(self.tableView)
        self.tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        self.tableView.delegate = self
        self.tableView.dataSource = self
        self.tableView.register(UITableViewCell.self, forCellReuseIdentifier: "kCellIdentifier")
        debugPrint("[TableVC] viewDidLoad: delegate=\(String(describing: tableView.delegate)), dataSource=\(String(describing: tableView.dataSource))")
        registerPublisher()
        debugPrint("[TableVC] registerPublisher done: delegate=\(String(describing: tableView.delegate))")
    }
    
    func registerPublisher() {
        self.tableView.lx.willDisplayCellPublisher.sink { (cell, indexPath) in
            debugPrint("[Publisher] willDisplayCell row=\(indexPath.row) text=\(cell.textLabel?.text ?? "")")
        }.store(in: &self.cancelables)
        
        self.tableView.lx.willDisplayHeaderViewPublisher.sink { (headerView: UIView, section: Int) in
            headerView.backgroundColor = .red
            debugPrint("[Publisher] willDisplayHeaderView section=\(section) view=\(headerView)")
        }.store(in: &cancelables)
        
        self.tableView.lx.willDisplayFooterViewPublisher.sink { (footerView: UIView, section: Int) in
            footerView.backgroundColor = .yellow
            debugPrint("[Publisher] willDisplayFooterView section=\(section) view=\(footerView)")
        }.store(in: &cancelables)
        
        self.tableView.lx.didEndDisplayingCellPublisher.sink { (cell: UITableViewCell, indexPath: IndexPath) in
            cell.backgroundColor = .white
            debugPrint("[Publisher] didEndDisplayingCell row=\(indexPath.row) text=\(cell.textLabel?.text ?? "")")
        }.store(in: &cancelables)
        
        self.tableView.lx.didEndDisplayingHeaderViewPublisher.sink { (_: UIView, section: Int) in
            debugPrint("[Publisher] didEndDisplayingHeaderView section=\(section)")
        }.store(in: &cancelables)
        
        self.tableView.lx.didEndDisplayingFooterViewPublisher.sink { (_: UIView, section: Int) in
            debugPrint("[Publisher] didEndDisplayingFooterView section=\(section)")
        }.store(in: &cancelables)
        
        self.tableView.lx.heightForRowAtPublisher.sink { (indexPath: IndexPath) in
            debugPrint("[Publisher] heightForRowAt row=\(indexPath.row)")
        }.store(in: &cancelables)
        
        self.tableView.lx.didSelectRowPublisher.sink { indexPath in
            debugPrint("[Publisher] didSelectRow row=\(indexPath.row)")
        }.store(in: &cancelables)
        
        self.tableView.lx.didScrollPublisher.sink {
            debugPrint("[Publisher] didScroll contentOffset=\(self.tableView.contentOffset)")
        }.store(in: &cancelables)
        
        // 修复单例类使用同一个publisher， 多次订阅时 无法相应 receiveValue 事件
        SingletonClass.shared.publisher.sink { value in
            debugPrint("[Publisher] SingletonClass subscribe#1 value=\(value)")
        }.store(in: &cancelables)
        SingletonClass.shared.publisher.sink { value in
            debugPrint("[Publisher] SingletonClass subscribe#2 value=\(value)")
        }.store(in: &cancelables)
    }

}

// MARK: - UITableViewDataSource, UITableViewDelegate

extension TableViewController: UITableViewDataSource, UITableViewDelegate {
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return 30
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "kCellIdentifier")
        cell?.textLabel?.text = "IndexPath.row = \(indexPath.row)"
        return cell!
    }
    
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        debugPrint("[Delegate] heightForRowAt row=\(indexPath.row)")
        return 44.0
    }
    
    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        let label = UILabel(frame: CGRect(x: 0.0, y: 0.0, width: self.view.frame.size.width, height: 50.0))
        label.text = "footer \(section)"
        return label
    }
    
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let label = UILabel(frame: CGRect(x: 0.0, y: 0.0, width: self.view.frame.size.width, height: 50.0))
        label.text = "header \(section)"
        return label
    }
    
    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return 50.0
    }
    
    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        return 50.0
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        debugPrint("[Delegate] didSelectRowAt row=\(indexPath.row)")
        SingletonClass.shared.publisher.accept(indexPath.row)
    }
    
    func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {
        debugPrint("[Delegate] willDisplayHeaderView section=\(section)")
    }
    
    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        debugPrint("[Delegate] willDisplayCell row=\(indexPath.row) text=\(cell.textLabel?.text ?? "")")
    }
    
    func tableView(_ tableView: UITableView, willDisplayFooterView view: UIView, forSection section: Int) {
        debugPrint("[Delegate] willDisplayFooterView section=\(section)")
    }
    
    func tableView(_ tableView: UITableView, didEndDisplaying cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        debugPrint("[Delegate] didEndDisplayingCell row=\(indexPath.row) text=\(cell.textLabel?.text ?? "")")
        cell.backgroundColor = .white
    }
    
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        debugPrint("[Delegate] scrollViewDidScroll contentOffset=\(scrollView.contentOffset)")
    }
    
}
