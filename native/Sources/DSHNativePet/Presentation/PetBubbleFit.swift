import AppKit

/// Fits a title or two-line summary while retaining the complete status, using the bubble's actual text area.
enum PetBubbleFit {
    static func text(prefix: String = "", title: String, status: String, bubbleWidth: CGFloat, statusOnNewLine: Bool = false) -> String {
        let characters = Array(title)
        let textWidth = bubbleWidth - 14 // SwiftUI's horizontal padding: 7pt per side.
        for count in stride(from: characters.count, through: 1, by: -1) {
            let shortened = String(characters.prefix(count)) + (count < characters.count ? "…" : "")
            let candidate = "\(prefix)「\(shortened)」" + (statusOnNewLine ? "\n" : "") + status
            if fitsTwoLines(candidate, textWidth: textWidth) { return candidate }
        }
        let fallback = prefix.isEmpty ? status : "\(prefix) \(status)"
        return fitsTwoLines(fallback, textWidth: textWidth) ? fallback : status
    }

    static func channelBreakdown(header: String, items: [String], bubbleWidth: CGFloat) -> String {
        let textWidth = bubbleWidth - 14
        let joined = items.joined(separator: " · ")
        if fitsTwoLines("\(header)\n\(joined)", textWidth: textWidth) { return "\(header)\n\(joined)" }
        for keep in stride(from: items.count - 1, through: 1, by: -1) {
            let omitted = items.count - keep
            let line2 = items.prefix(keep).joined(separator: " · ") + " +\(omitted)"
            if fitsTwoLines("\(header)\n\(line2)", textWidth: textWidth) { return "\(header)\n\(line2)" }
        }
        return twoLines(first: header, second: joined, bubbleWidth: bubbleWidth)
    }

    static func twoLines(first: String, second: String, bubbleWidth: CGFloat) -> String {
        let textWidth = bubbleWidth - 14
        let full = "\(first)\n\(second)"
        if fitsTwoLines(full, textWidth: textWidth) { return full }
        let characters = Array(second)
        for count in stride(from: characters.count - 1, through: 1, by: -1) {
            let candidate = "\(first)\n\(String(characters.prefix(count)))…"
            if fitsTwoLines(candidate, textWidth: textWidth) { return candidate }
        }
        return first
    }

    private static func fitsTwoLines(_ candidate: String, textWidth: CGFloat) -> Bool {
        guard textWidth > 0 else { return false }
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        let storage = NSTextStorage(string: candidate, attributes: [.font: font])
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: textWidth, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        var lines = 0
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { _, _, _, _, _ in lines += 1 }
        return lines <= 2 && layout.usedRect(for: container).height + 4 <= 32
    }
}
