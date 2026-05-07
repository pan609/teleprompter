import Foundation
import SwiftData
import Observation

@Observable
final class ScriptListViewModel {
    var searchText: String = ""
    var selectedFolder: String? = nil
    var sortOrder: SortOrder = .updatedDesc

    enum SortOrder: String, CaseIterable {
        case updatedDesc = "最近修改"
        case createdDesc = "最近创建"
        case titleAsc = "名称排序"
    }

    func filteredScripts(_ scripts: [Script]) -> [Script] {
        var result = scripts

        if let folder = selectedFolder {
            result = result.filter { $0.folder == folder }
        }

        if !searchText.isEmpty {
            result = result.filter {
                $0.title.localizedCaseInsensitiveContains(searchText) ||
                $0.content.localizedCaseInsensitiveContains(searchText)
            }
        }

        switch sortOrder {
        case .updatedDesc:
            result.sort { $0.updatedAt > $1.updatedAt }
        case .createdDesc:
            result.sort { $0.createdAt > $1.createdAt }
        case .titleAsc:
            result.sort { $0.title.localizedCompare($1.title) == .orderedAscending }
        }

        return result
    }

    func folders(from scripts: [Script]) -> [String] {
        Array(Set(scripts.map(\.folder))).sorted()
    }

    func formatDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        if mins > 0 {
            return "\(mins)分\(secs)秒"
        }
        return "\(secs)秒"
    }
}
