import AppKit
import SwiftUI

private struct HoverChannelPill: View {
    let badge: PetMessageProjector.ChannelBadge

    private var tint: Color {
        switch badge.tone {
        case .antigravity: Color(nsColor: .systemBlue)
        case .codex: Color(nsColor: .systemGreen)
        case .claude: Color(nsColor: .systemOrange)
        case .dsh: Color(nsColor: .systemIndigo)
        case .other: Color(nsColor: .secondaryLabelColor)
        }
    }

    var body: some View {
        Text(badge.shortLabel)
            .font(.system(size: 10, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(tint)
            .padding(.vertical, 2)
            .padding(.horizontal, 6)
            .frame(minWidth: 46)
            .background(tint.opacity(0.14), in: Capsule())
    }
}

private struct HoverRowButton: View {
    let row: PetMessageProjector.HoverCardRow
    let onTap: () -> Void
    @State private var hovered = false

    private var statusColor: Color {
        switch row.statusTone {
        case .waiting: Color(nsColor: .systemOrange)
        case .working: Color(nsColor: .systemGreen)
        case .thinking: Color(nsColor: .systemBlue)
        case .stale: Color(nsColor: .secondaryLabelColor)
        }
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                HoverChannelPill(badge: row.channel)
                Text(row.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(nsColor: .labelColor))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6, height: 6)
                    Text(row.statusText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(row.statusTone == .waiting ? statusColor : Color(nsColor: .secondaryLabelColor))
                }
                .fixedSize()
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .background(
                hovered ? Color(nsColor: .labelColor).opacity(0.08) : Color.clear,
                in: RoundedRectangle(cornerRadius: 7)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

struct PetHoverCardView: View {
    let model: PetMessageProjector.HoverCardModel
    let onSelect: (String, String) -> Void
    let onOpenAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(model.headerTitle)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .labelColor))
                Spacer(minLength: 8)
                Text(model.headerCount)
                    .font(.system(size: 11))
                    .foregroundStyle(Color(nsColor: .secondaryLabelColor))
            }
            .padding(.horizontal, 6)

            Divider()
                .opacity(0.55)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(model.rows) { row in
                    HoverRowButton(row: row) {
                        onSelect(row.sourceId, row.sessionId)
                    }
                }
            }

            if model.overflowCount > 0 {
                Divider()
                    .opacity(0.45)
                Button(action: onOpenAll) {
                    Text("还有 \(model.overflowCount) 个会话，点击查看全部")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 8)
        .frame(width: 280)
        .fixedSize(horizontal: false, vertical: true)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.75)
        )
    }
}

private final class PetHoverCardPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false
        animationBehavior = .none
    }
}

private final class HoverTrackingHostingView<Content: View>: NSHostingView<Content> {
    var onHoverChanged: ((Bool) -> Void)?
    private var tracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { onHoverChanged?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChanged?(false) }
}

@MainActor
final class PetHoverCardController {
    var onSelectSession: ((String, String) -> Void)?
    var onOpenAll: (() -> Void)?

    private var panel: PetHoverCardPanel?
    private var hosting: HoverTrackingHostingView<PetHoverCardView>?
    private var currentModel: PetMessageProjector.HoverCardModel?
    private weak var anchorPanel: NSPanel?
    private var allowed = true
    private var petHovered = false
    private var cardHovered = false
    private var showTimer: Timer?
    private var hideTimer: Timer?

    var isVisible: Bool { panel?.isVisible ?? false }

    func update(model: PetMessageProjector.HoverCardModel?, anchorPanel: NSPanel?, allowed: Bool) {
        self.currentModel = model
        self.anchorPanel = anchorPanel
        self.allowed = allowed
        guard allowed, let model else {
            hideImmediately()
            return
        }
        if isVisible {
            renderAndPosition(model: model)
        } else if petHovered, showTimer == nil {
            scheduleShow()
        }
    }

    func setPetHovered(_ hovered: Bool) {
        petHovered = hovered
        if hovered {
            cancelHide()
            guard allowed, currentModel != nil else { return }
            if !isVisible { scheduleShow() }
        } else {
            cancelShow()
            if !cardHovered { scheduleHide() }
        }
    }

    func hideImmediately() {
        cancelShow()
        cancelHide()
        cardHovered = false
        panel?.orderOut(nil)
    }

    /// Computes a non-clipping frame preferring centered placement above the pet, flipping below if needed.
    static func anchoredFrame(cardSize: NSSize, anchorFrame: NSRect, screenFrame: NSRect,
                              gap: CGFloat = 6, margin: CGFloat = 8) -> NSRect {
        let minX = screenFrame.minX + margin
        let maxX = max(minX, screenFrame.maxX - margin - cardSize.width)
        let idealX = anchorFrame.midX - cardSize.width / 2
        let x = min(max(idealX, minX), maxX)

        let aboveY = anchorFrame.maxY + gap
        let belowY = anchorFrame.minY - gap - cardSize.height
        let minY = screenFrame.minY + margin
        let maxY = max(minY, screenFrame.maxY - margin - cardSize.height)

        let y: CGFloat
        if aboveY + cardSize.height <= screenFrame.maxY - margin {
            y = max(aboveY, minY)
        } else if belowY >= minY {
            y = min(belowY, maxY)
        } else {
            y = min(max(aboveY, minY), maxY)
        }
        return NSRect(origin: NSPoint(x: round(x), y: round(y)), size: cardSize)
    }

    private func setCardHovered(_ hovered: Bool) {
        cardHovered = hovered
        if hovered {
            cancelHide()
        } else if !petHovered {
            scheduleHide()
        }
    }

    private func scheduleShow() {
        cancelShow()
        let timer = Timer(timeInterval: 0.22, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.petHovered, self.allowed, let model = self.currentModel else { return }
                self.renderAndPosition(model: model)
                self.panel?.orderFrontRegardless()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        showTimer = timer
    }

    private func scheduleHide() {
        cancelHide()
        let timer = Timer(timeInterval: 0.20, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.petHovered, !self.cardHovered else { return }
                self.panel?.orderOut(nil)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }

    private func cancelShow() {
        showTimer?.invalidate()
        showTimer = nil
    }

    private func cancelHide() {
        hideTimer?.invalidate()
        hideTimer = nil
    }

    private func renderAndPosition(model: PetMessageProjector.HoverCardModel) {
        guard let anchorPanel else { return }
        let rootView = PetHoverCardView(
            model: model,
            onSelect: { [weak self] sourceId, sessionId in
                self?.hideImmediately()
                self?.onSelectSession?(sourceId, sessionId)
            },
            onOpenAll: { [weak self] in
                self?.hideImmediately()
                self?.onOpenAll?()
            }
        )
        let cardPanel: PetHoverCardPanel
        let host: HoverTrackingHostingView<PetHoverCardView>
        if let existingPanel = panel, let existingHost = hosting {
            cardPanel = existingPanel
            host = existingHost
            host.rootView = rootView
        } else {
            cardPanel = PetHoverCardPanel()
            host = HoverTrackingHostingView(rootView: rootView)
            host.onHoverChanged = { [weak self] hovered in self?.setCardHovered(hovered) }
            cardPanel.contentView = host
            panel = cardPanel
            hosting = host
        }
        let size = host.fittingSize
        let screenFrame = anchorPanel.screen?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = Self.anchoredFrame(cardSize: size, anchorFrame: anchorPanel.frame, screenFrame: screenFrame)
        cardPanel.setFrame(frame, display: true)
    }
}
