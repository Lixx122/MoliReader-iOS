import Foundation
import SwiftUI
import UIKit
import CoreText

struct PageSlice: Identifiable, Equatable {
    var id: Int { pageIndex }
    let pageIndex: Int
    let range: NSRange
    let text: String
}

enum PaginationEngine {
    /// CoreText-based position-invariant pagination respecting fontSize, letterSpacing, lineSpacing, paragraphSpacing & fontWeight.
    static func paginate(text: String, size: CGSize, settings: ReaderSettings) -> [PageSlice] {
        guard !text.isEmpty, size.width > 40, size.height > 60 else {
            return [PageSlice(pageIndex: 0, range: NSRange(location: 0, length: 0), text: text)]
        }

        let attr = makeAttributedString(text: text, settings: settings)
        let framesetter = CTFramesetterCreateWithAttributedString(attr)
        let totalLength = attr.length
        var slices: [PageSlice] = []
        var currentIndex = 0
        var pageIdx = 0

        let pathRect = CGRect(origin: .zero, size: size)

        while currentIndex < totalLength && pageIdx < 2000 {
            let path = CGPath(rect: pathRect, transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: currentIndex, length: 0), path, nil)
            let visibleRange = CTFrameGetVisibleStringRange(frame)
            if visibleRange.length <= 0 { break }
            let nsRange = NSRange(location: visibleRange.location, length: visibleRange.length)
            let pageText = (attr.string as NSString).substring(with: nsRange)
            slices.append(PageSlice(pageIndex: pageIdx, range: nsRange, text: pageText))
            currentIndex += visibleRange.length
            pageIdx += 1
        }

        if slices.isEmpty {
            return [PageSlice(pageIndex: 0, range: NSRange(location: 0, length: totalLength), text: text)]
        }
        return slices
    }

    static func pageIndex(forCharOffset offset: Int, in pages: [PageSlice]) -> Int {
        for page in pages {
            if offset >= page.range.location && offset < page.range.location + page.range.length {
                return page.pageIndex
            }
        }
        return 0
    }

    static func makeAttributedString(text: String, settings: ReaderSettings) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = CGFloat(settings.lineSpacing)
        paragraph.paragraphSpacing = CGFloat(settings.paragraphSpacing)
        paragraph.firstLineHeadIndent = CGFloat(settings.fontSize * 2.0)
        paragraph.lineBreakMode = .byCharWrapping
        paragraph.alignment = .justified

        let font = settings.fontFamily.uiFont(size: CGFloat(settings.fontSize), weight: settings.fontWeight.uiFontWeight)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: settings.theme.uiTextColor,
            .kern: CGFloat(settings.letterSpacing),
            .paragraphStyle: paragraph
        ]
        return NSAttributedString(string: text, attributes: attrs)
    }
}

/// P0-2: Pixel-perfect NSAttributedString renderer matching PaginationEngine 1:1 (paragraphSpacing, justified, 2em indent).
struct CoreTextPageView: UIViewRepresentable {
    let text: String
    let settings: ReaderSettings

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = false
        tv.isScrollEnabled = false
        tv.backgroundColor = .clear
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.isUserInteractionEnabled = false
        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        uiView.attributedText = PaginationEngine.makeAttributedString(text: text, settings: settings)
    }
}
