import Foundation
import SwiftUI

// MARK: - Reading Theme

enum ReaderTheme: String, Codable, CaseIterable, Identifiable {
    case pureWhite = "pureWhite"
    case warmPaper = "warmPaper"
    case eyeGreen = "eyeGreen"
    case inkBlack = "inkBlack"
    case deepGray = "deepGray"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pureWhite: return "纯白"
        case .warmPaper: return "暖纸"
        case .eyeGreen: return "护眼"
        case .inkBlack: return "墨黑"
        case .deepGray: return "深灰"
        }
    }

    var isDark: Bool {
        self == .inkBlack || self == .deepGray
    }

    var backgroundColor: Color {
        switch self {
        case .pureWhite: return Color(hex: 0xFFFFFF)
        case .warmPaper: return Color(hex: 0xF7F2E8)
        case .eyeGreen: return Color(hex: 0xE8F3E8)
        case .inkBlack: return Color(hex: 0x0F1115)
        case .deepGray: return Color(hex: 0x1C1E24)
        }
    }

    var textColor: Color {
        switch self {
        case .pureWhite: return Color(hex: 0x18181B)
        case .warmPaper: return Color(hex: 0x2C241B)
        case .eyeGreen: return Color(hex: 0x1E2E22)
        case .inkBlack: return Color(hex: 0xD4D4D8)
        case .deepGray: return Color(hex: 0xD8DCE4)
        }
    }

    var secondaryTextColor: Color {
        isDark ? Color.white.opacity(0.45) : Color.black.opacity(0.42)
    }

    var uiTextColor: UIColor {
        switch self {
        case .pureWhite: return UIColor(red: 0.094, green: 0.094, blue: 0.106, alpha: 1)
        case .warmPaper: return UIColor(red: 0.173, green: 0.141, blue: 0.106, alpha: 1)
        case .eyeGreen: return UIColor(red: 0.118, green: 0.180, blue: 0.133, alpha: 1)
        case .inkBlack: return UIColor(red: 0.831, green: 0.831, blue: 0.847, alpha: 1)
        case .deepGray: return UIColor(red: 0.847, green: 0.863, blue: 0.894, alpha: 1)
        }
    }
}

// MARK: - Page Turn Mode & Tap Zone

enum PageTurnMode: String, Codable, CaseIterable, Identifiable {
    case coverSlide = "coverSlide"
    case slide = "slide"
    case scroll = "scroll"
    case crossfade = "crossfade"
    case none = "none"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .coverSlide: return "覆盖平移"
        case .slide: return "左右平滑"
        case .scroll: return "上下滚动"
        case .crossfade: return "淡入淡出"
        case .none: return "无动画"
        }
    }
}

enum TapZoneMode: String, Codable, CaseIterable, Identifiable {
    case standard = "standard"
    case oneHandRight = "oneHandRight"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .standard: return "标准三区（左退 / 中菜单 / 右进）"
        case .oneHandRight: return "单手模式（中下区均下一页）"
        }
    }
}

enum FontWeightOption: Int, Codable, CaseIterable, Identifiable {
    case light = 300
    case regular = 400
    case medium = 500
    case semibold = 600

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .light: return "细体"
        case .regular: return "常规"
        case .medium: return "中等"
        case .semibold: return "加粗"
        }
    }

    var uiFontWeight: UIFont.Weight {
        switch self {
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        }
    }

    var swiftUIWeight: Font.Weight {
        switch self {
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        }
    }
}

enum FontFamilyOption: String, Codable, CaseIterable, Identifiable {
    case pingFang = "pingFang"
    case songti = "songti"
    case kaiti = "kaiti"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pingFang: return "苹方"
        case .songti: return "宋体"
        case .kaiti: return "楷体"
        }
    }

    func uiFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        switch self {
        case .pingFang:
            return UIFont.systemFont(ofSize: size, weight: weight)
        case .songti:
            return UIFont(name: "Songti SC", size: size) ?? UIFont.systemFont(ofSize: size, weight: weight)
        case .kaiti:
            return UIFont(name: "Kaiti SC", size: size) ?? UIFont.systemFont(ofSize: size, weight: weight)
        }
    }
}

// MARK: - Reader Settings

struct ReaderSettings: Codable, Equatable {
    var fontSize: Double = 19.0            // 13...32 step 1
    var letterSpacing: Double = 0.2        // -0.6...3.0 step 0.2
    var lineSpacing: Double = 9.0          // 2...24 step 1
    var paragraphSpacing: Double = 14.0    // 4...32 step 2
    var horizontalMargin: Double = 22.0    // 12...44 step 2
    var verticalMargin: Double = 16.0      // 8...40 step 2
    var fontWeight: FontWeightOption = .regular
    var fontFamily: FontFamilyOption = .pingFang
    var brightness: Double = 0.65          // 0.1...1.0 step 0.1
    var headerOffsetY: Double = 0.0        // -6...28 step 2
    var footerOffsetY: Double = 0.0        // -6...28 step 2
    var showHeader: Bool = true
    var showFooter: Bool = true
    var theme: ReaderTheme = .pureWhite
    var pageTurnMode: PageTurnMode = .coverSlide
    var tapZoneMode: TapZoneMode = .standard
    var reduceTransparency: Bool = false
    var reduceMotion: Bool = false
    var dailyGoalMinutes: Int = 30
    var ttsRate: Float = 0.50
}

// MARK: - Book & Chapter

struct Chapter: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var index: Int
    var title: String
    var content: String
    var globalStartOffset: Int
}

struct Book: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var author: String
    var format: String // "TXT" or "EPUB"
    var coverTintHex: UInt
    var addedAt: Date = Date()
    var lastReadAt: Date = Date()
    var chapters: [Chapter]
    var currentChapterIndex: Int = 0
    var currentCharOffset: Int = 0
    var totalReadSeconds: Int = 0

    var totalChars: Int {
        chapters.reduce(0) { $0 + $1.content.count }
    }

    var progressFraction: Double {
        guard !chapters.isEmpty else { return 0 }
        let safeIdx = min(max(0, currentChapterIndex), chapters.count - 1)
        let chapter = chapters[safeIdx]
        let total = max(1, totalChars)
        let globalPos = chapter.globalStartOffset + min(currentCharOffset, chapter.content.count)
        return min(1.0, max(0.0, Double(globalPos) / Double(total)))
    }
}

// MARK: - Bookmark

struct Bookmark: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var bookId: UUID
    var chapterIndex: Int
    var charOffset: Int
    var chapterTitle: String
    var excerpt: String
    var createdAt: Date = Date()
}

// MARK: - Replace Rule

struct ReplaceRule: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var pattern: String
    var replacement: String
    var isRegex: Bool = false
    var isEnabled: Bool = true
    var ttsOnly: Bool = false
    var scopeBookId: UUID? = nil // nil = global
}

// MARK: - Book Source (Legado 3.0 Compatible)

struct BookSource: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var bookSourceName: String
    var bookSourceUrl: String
    var bookSourceGroup: String = "默认分组"
    var searchUrl: String = ""
    var enabled: Bool = true
    var lastPingMs: Int? = nil
    var lastPingOK: Bool? = nil
    var rawJSON: String = ""
}

// MARK: - Daily Reading Stat

struct DailyStat: Identifiable, Codable, Hashable {
    var id: String { dateKey } // yyyy-MM-dd
    var dateKey: String
    var readSeconds: Int
    var pageTurns: Int
}
