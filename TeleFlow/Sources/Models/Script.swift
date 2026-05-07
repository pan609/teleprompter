import Foundation
import SwiftData

@Model
final class Script {
    var id: UUID
    var title: String
    var content: String
    var folder: String
    var createdAt: Date
    var updatedAt: Date
    var isFavorite: Bool

    /// 预估的阅读时长（秒），基于每分钟 300 字中文 / 150 words 英文
    var estimatedDuration: TimeInterval {
        let charCount = content.count
        let minutes = Double(charCount) / 300.0
        return minutes * 60
    }

    var wordCount: Int {
        content.count
    }

    init(
        title: String = "",
        content: String = "",
        folder: String = "默认",
        isFavorite: Bool = false
    ) {
        self.id = UUID()
        self.title = title
        self.content = content
        self.folder = folder
        self.createdAt = Date()
        self.updatedAt = Date()
        self.isFavorite = isFavorite
    }
}
