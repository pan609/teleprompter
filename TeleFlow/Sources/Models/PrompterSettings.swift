import SwiftUI
import Observation

@Observable
final class PrompterSettings {
    // MARK: - 文字外观

    var fontSize: CGFloat = 36
    var lineSpacing: CGFloat = 16
    var textAlignment: TextAlignment = .center
    var horizontalPadding: CGFloat = 24

    var textColorHex: String = "#FFFFFF"
    var backgroundColorHex: String = "#000000"

    // MARK: - 滚动

    /// 滚动速度：每秒移动的点数
    var scrollSpeed: CGFloat = 60
    var countdownSeconds: Int = 3

    // MARK: - 模式

    var isMirrored: Bool = false
    var isVoiceSyncEnabled: Bool = false

    // MARK: - 焦点区域

    var focusLineEnabled: Bool = true
    /// 焦点区域在屏幕中的垂直位置 (0 = 顶部, 1 = 底部)
    var focusLinePosition: CGFloat = 0.35
    /// 焦点区域上下文的淡出强度 (0 = 不淡出, 1 = 完全透明)
    var fadeIntensity: CGFloat = 0.6

    // MARK: - 字幕区域

    /// 字幕区域占屏幕高度的比例 (0.2 = 20%, 1.0 = 全屏)
    var textAreaRatio: CGFloat = 0.7
    /// 字幕区域从屏幕顶部开始的偏移比例 (0 = 顶部)
    var textAreaTopRatio: CGFloat = 0.05

    // MARK: - Computed

    var textColor: Color {
        Color(hex: textColorHex)
    }

    var backgroundColor: Color {
        Color(hex: backgroundColorHex)
    }

    // MARK: - 预设速度

    static let speedPresets: [(name: String, speed: CGFloat)] = [
        ("极慢", 30),
        ("慢速", 50),
        ("正常", 70),
        ("快速", 100),
        ("极快", 140),
    ]

    // MARK: - Persistence

    private static let userDefaultsKey = "PrompterSettings"
    private static let settingsVersionKey = "PrompterSettings_version"
    private static let currentVersion = 2

    func save() {
        let data: [String: Any] = [
            "fontSize": fontSize,
            "lineSpacing": lineSpacing,
            "textAlignment": textAlignment == .leading ? "leading" : textAlignment == .trailing ? "trailing" : "center",
            "horizontalPadding": horizontalPadding,
            "textColorHex": textColorHex,
            "backgroundColorHex": backgroundColorHex,
            "scrollSpeed": scrollSpeed,
            "countdownSeconds": countdownSeconds,
            "isMirrored": isMirrored,
            "isVoiceSyncEnabled": isVoiceSyncEnabled,
            "focusLineEnabled": focusLineEnabled,
            "focusLinePosition": focusLinePosition,
            "fadeIntensity": fadeIntensity,
            "textAreaRatio": textAreaRatio,
            "textAreaTopRatio": textAreaTopRatio,
        ]
        UserDefaults.standard.set(data, forKey: Self.userDefaultsKey)
    }

    func load() {
        guard let data = UserDefaults.standard.dictionary(forKey: Self.userDefaultsKey) else { return }
        fontSize = data["fontSize"] as? CGFloat ?? 36
        lineSpacing = data["lineSpacing"] as? CGFloat ?? 16
        if let align = data["textAlignment"] as? String {
            textAlignment = align == "leading" ? .leading : align == "trailing" ? .trailing : .center
        }
        horizontalPadding = data["horizontalPadding"] as? CGFloat ?? 24
        textColorHex = data["textColorHex"] as? String ?? "#FFFFFF"
        backgroundColorHex = data["backgroundColorHex"] as? String ?? "#000000"
        scrollSpeed = data["scrollSpeed"] as? CGFloat ?? 60
        countdownSeconds = data["countdownSeconds"] as? Int ?? 3
        isMirrored = data["isMirrored"] as? Bool ?? false
        isVoiceSyncEnabled = data["isVoiceSyncEnabled"] as? Bool ?? false
        focusLineEnabled = data["focusLineEnabled"] as? Bool ?? true
        focusLinePosition = data["focusLinePosition"] as? CGFloat ?? 0.35
        fadeIntensity = data["fadeIntensity"] as? CGFloat ?? 0.6
        textAreaRatio = data["textAreaRatio"] as? CGFloat ?? 0.7
        textAreaTopRatio = data["textAreaTopRatio"] as? CGFloat ?? 0.05

        let savedVersion = UserDefaults.standard.integer(forKey: Self.settingsVersionKey)
        if savedVersion < Self.currentVersion {
            textAreaRatio = 0.7
            textAreaTopRatio = 0.05
            UserDefaults.standard.set(Self.currentVersion, forKey: Self.settingsVersionKey)
            save()
        }
    }
}
