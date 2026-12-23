import AppKit
import Observation
import PRtyCore
import SwiftUI

private struct Pill: View {
    var model: AppModel
    var notch: CGSize

    var body: some View {
        PillView(indicator: model.indicator, height: notch.height).padding(.trailing, notch.width)
            .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel(
                model.spokenSummary
            )
            .accessibilityAction { model.toggle() }
    }
}

/// Takes the first click, although its window is never active.
private final class ClickView<Content: View>: NSHostingView<Content> {
    var click: () -> Void = {}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { click() }
}

private final class PanelHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Stays where it is put: macOS would move a window that reaches into the menu bar below it.
private class OverlayPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class KeyPanel: OverlayPanel {
    override var canBecomeKey: Bool { true }
    /// Without a title bar it would be a window of an unknown kind, which VoiceOver passes over.
    override func accessibilitySubrole() -> NSAccessibility.Subrole? { .standardWindow }
}

/// The shadow behind the list: a close one, one that lifts it, and a wide, soft one. macOS would draw its own around the window, which is taller than the list while that moves.
private final class ShadeView: NSView {
    static let margin: CGFloat = 170
    private let shades = [(2.0, 6.0, 0.12), (12, 32, 0.2), (32, 90, 0.38)].map { down, blur, strength in
        let shade = CALayer()
        shade.shadowOpacity = Float(strength)
        // As in CSS, where the blur is twice as wide.
        shade.shadowRadius = blur / 2
        shade.shadowOffset = CGSize(width: 0, height: -down)
        return shade
    }
    /// Nothing under the list itself, which shines through while it fades.
    private let hole = CAShapeLayer()

    /// How tall the list is. It hangs from the top.
    var height: CGFloat = 0 { didSet { if height != oldValue { draw() } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        hole.fillRule = .evenOdd
        layer?.mask = hole
        for shade in shades { layer?.addSublayer(shade) }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        draw()
    }

    private func draw() {
        let m = ShadeView.margin
        let list = CGRect(x: m, y: bounds.height - m - height, width: bounds.width - 2 * m, height: height)
        guard list.width > 28, list.height > 28 else { return }
        let path = CGPath(roundedRect: list, cornerWidth: 14.pt, cornerHeight: 14.pt, transform: nil)
        let around = CGMutablePath()
        around.addRect(bounds)
        around.addPath(path)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for shade in shades {
            shade.frame = bounds
            shade.shadowPath = path
        }
        hole.frame = bounds
        hole.path = around
        CATransaction.commit()
    }
}

/// The list grows out of the notch, and goes back into it, together with its shadow.
@MainActor
private enum Entrance {
    static let comes: TimeInterval = 0.18, leaves: TimeInterval = 0.12

    /// `top` is how far the top of the list is below the top of `view`.
    static func play(_ view: NSView?, top: CGFloat = 0, leaving: Bool = false) {
        guard let view, let layer = view.layer else { return }
        // Around the middle of the top edge of the list.
        let x = view.frame.midX - layer.position.x
        let y = view.frame.maxY - top - layer.position.y
        let size = leaving ? 0.985 : 0.97
        let small = CATransform3DTranslate(
            CATransform3DScale(CATransform3DMakeTranslation(x, y, 0), size, size, 1), -x, -y, 0)
        let scale = CABasicAnimation(keyPath: "transform")
        let fade = CABasicAnimation(keyPath: "opacity")
        let both = CAAnimationGroup()
        if leaving {
            (scale.toValue, fade.toValue) = (small, 0)
        } else {
            (scale.fromValue, fade.fromValue) = (small, 0)
        }
        both.animations = [scale, fade]
        both.duration = leaving ? leaves : comes
        both.timingFunction = leaving ? CAMediaTimingFunction(name: .easeOut) : Motion.timing
        both.isRemovedOnCompletion = !leaving
        both.fillMode = leaving ? .forwards : .removed
        layer.add(both, forKey: "entrance")
    }

    static func stop(_ view: NSView?) { view?.layer?.removeAnimation(forKey: "entrance") }
}

/// What the list looked like when it closed. It fades away in its place, while the list itself is gone and can open again.
@MainActor
private final class Farewell {
    private let window: NSPanel, shade: NSPanel
    private var isDone = false

    init?(of panel: NSPanel, shade: NSPanel, in window: NSPanel) {
        guard let view = panel.contentView, let look = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            return nil
        }
        view.cacheDisplay(in: view.bounds, to: look)
        (self.window, self.shade) = (window, shade)
        let host = NSView(frame: view.bounds)
        host.wantsLayer = true
        host.layer?.contents = look.cgImage
        window.ignoresMouseEvents = true
        window.level = panel.level
        window.setFrame(panel.frame, display: false)
        window.contentView = host
        window.orderFrontRegardless()
        // It is on the screen before the list goes.
        window.displayIfNeeded()
        CATransaction.flush()
    }

    func leave() {
        Entrance.play(window.contentView, leaving: true)
        Entrance.play(shade.contentView, top: ShadeView.margin, leaving: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + Entrance.leaves) { [self] in
            guard !isDone else { return }
            shade.orderOut(nil)
            end()
        }
    }

    /// Also when the list opens again meanwhile.
    func end() {
        isDone = true
        Entrance.stop(shade.contentView)
        window.orderOut(nil)
        window.contentView = nil
    }
}

/// Shows the model on screen: at the notch, or as an icon in the menu bar, and the list below it.
@MainActor
final class Windows: NSObject, NSWindowDelegate, ListWindow {
    private let model: AppModel
    private let panel = KeyPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private let pill = Windows.overlay(), glow = Windows.overlay(), shade = Windows.overlay(), last = Windows.overlay()
    private var item: NSStatusItem?
    /// How often the list waited for a new icon.
    private var waits = 0
    private var panelHeight: CGFloat = 0
    /// While the list changes its height, the window has room for all of it, and the list alone moves. Two things that move together never meet exactly.
    private var isRoomy = false
    private var farewell: Farewell?
    /// You clicked to open the list, so it comes out of the notch. By shortcut it is just there.
    private var isClicked = false
    /// How tall the list can be.
    private var space: CGFloat = 0
    /// From the top left corner of the list to the mouse that drags it.
    private var grip: CGSize?
    /// Where the open list hangs. Nil while it is closed, or where you put it.
    private var hang: Hang?
    private var closedAt = Date.distantPast
    private var monitors: [Any] = []
    private let voice = Voice()
    /// The app that was in front before the list, while VoiceOver is on. It comes back when the list closes.
    private var before: NSRunningApplication?
    /// The app is just coming to the front, which can take the keys from the list for a moment.
    private var isComing = false

    private struct Notch: Equatable {
        var frame: CGRect
        var screen: CGRect
    }
    private var notch: Notch?
    /// The notch and the indicator on its left.
    private var shape: CGRect? {
        guard model.usesNotch, let notch else { return nil }
        let wing = PillView.wing(model.indicator.mark)
        return CGRect(
            x: notch.frame.minX - wing, y: notch.frame.minY, width: notch.frame.width + wing, height: notch.frame.height
        )
    }

    init(model: AppModel) {
        self.model = model
        super.init()
        model.window = self
        model.voice = { [weak self] text, isOpening in
            guard let self else { return }
            voice.say(text, from: panel, isOpening: isOpening)
        }
        panel.delegate = self
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.collectionBehavior = Windows.everywhere
        panel.title = "PRty"
        // Clicks go through it.
        shade.ignoresMouseEvents = true
        shade.contentView = ShadeView()
        // Only light and shade: nothing for VoiceOver.
        for window in [shade, glow, last] { window.setAccessibilityElement(false) }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.findNotch()
                self?.update()
            }
        }
        // The menus in Settings, which SwiftUI makes.
        NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil
        ) { note in
            nonisolated(unsafe) let menu = note.object as? NSMenu
            MainActor.assumeIsolated { if let menu { MenuArea.enlarge(menu) } }
        }
        // Clicks in other apps close the list, unless it is pinned. Keys belong to the list while it is open.
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                guard let model = self?.model, model.isOpen, !ScreenKeyboard.isUnderPointer else { return }
                model.close(forAnotherApp: true)
            },
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, event.window === panel else { return event }
                return MenuArea.press(event) || model.press(event) ? nil : event
            },
            NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                guard let self, event.window === panel else { return event }
                let holds = event.modifierFlags.intersection(Shortcut.modifiers) == .command
                if model.holdsCommand != holds { model.holdsCommand = holds }
                return event
            },
        ].compactMap { $0 }
        findNotch()
        watch()
    }

    /// On every desktop, and in place during Mission Control. All windows share it: macOS would hide the list there and leave its shadow.
    private static let everywhere: NSWindow.CollectionBehavior = [
        .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]

    /// A window that lies over the menu bar on every desktop.
    private static func overlay() -> NSPanel {
        let window = OverlayPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        window.collectionBehavior = everywhere
        return window
    }

    private func findNotch() {
        let found = NSScreen.screens.lazy.compactMap { screen -> Notch? in
            guard screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea,
                let right = screen.auxiliaryTopRightArea
            else { return nil }
            let height = screen.safeAreaInsets.top
            return Notch(
                frame: CGRect(
                    x: left.maxX, y: screen.frame.maxY - height, width: right.minX - left.maxX, height: height),
                screen: screen.frame)
        }.first
        if found != notch {
            notch = found
            if let notch { build(notch) }
        }
        model.hasNotch = notch != nil
    }

    private func build(_ notch: Notch) {
        let view = ClickView(rootView: Pill(model: model, notch: notch.frame.size))
        view.click = { [weak self] in self?.click() }
        view.sizingOptions = []
        pill.contentView = view
        pill.level = .statusBar + 2
        glow.level = .statusBar + 1
        glow.ignoresMouseEvents = true
    }

    /// Calls `update` now and after every change of what it read.
    private func watch() {
        withObservationTracking {
            update()
        } onChange: { [weak self] in
            Task { @MainActor in self?.watch() }
        }
    }

    private func update() {
        if let shape {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            waits = 0
            pill.setFrame(shape, display: true)
            pill.orderFrontRegardless()
            updateGlow(shape)
        } else {
            pill.orderOut(nil)
            updateGlow(nil)
            updateItem()
        }
        updatePanel()
    }

    private func updateGlow(_ shape: CGRect?) {
        guard let shape, !model.glowing.isEmpty else {
            glow.orderOut(nil)
            // Without a view nothing is drawn, so it costs nothing.
            glow.contentView = nil
            return
        }
        let m = GlowView.margin
        let frame = CGRect(x: shape.minX - m, y: shape.minY - m, width: shape.width + 2 * m, height: shape.height + m)
        guard glow.frame != frame || (glow.contentView as? GlowView)?.tabs != model.glowing else { return }
        glow.setFrame(frame, display: false)
        glow.contentView = GlowView(shape: shape.size, tabs: model.glowing)
        glow.orderFrontRegardless()
        pill.orderFrontRegardless()
    }

    private func updateItem() {
        let item = item ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.item = item
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clickItem)
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        let indicator = model.indicator
        button.image = indicator.image
        button.imagePosition = .imageLeading
        // A hair space: with the 2 pt of the button itself and 1 pt in the icon, the number is 4 pt from the raccoon.
        button.attributedTitle = NSAttributedString(
            string: indicator.mark.map { "\u{200A}\($0)" } ?? "",
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .bold)])
        button.alphaValue = indicator.isDim ? Indicator.dimmed : 1
        button.setAccessibilityLabel(model.spokenSummary)
        button.toolTip = model.summary
        // Pressed all day, it would say nothing.
        let isOpen = model.isOpen && !model.isPinned
        DispatchQueue.main.async { button.highlight(isOpen) }
    }

    // MARK: The list

    @objc private func clickItem() { click() }

    private func click() {
        isClicked = true
        toggle()
        // The window follows the model a moment later.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.isClicked = false }
    }

    func toggle() {
        // The click that closed the list just now is not a click to open it again.
        if !model.isOpen, Date.now.timeIntervalSince(closedAt) < 0.2 { return }
        model.toggle()
    }

    private func updatePanel() {
        // Nil follows the system.
        let appearance = model.theme.appearance
        if panel.appearance != appearance { panel.appearance = appearance }
        guard model.isOpen else {
            if panel.isVisible {
                closedAt = .now
                farewell = Motion.isOff ? nil : Farewell(of: panel, shade: shade, in: last)
                panel.orderOut(nil)
                panel.contentView = nil
                goBack()
                if let farewell { farewell.leave() } else { shade.orderOut(nil) }
                grip = nil
                isRoomy = false
            }
            hang = nil
            return
        }
        // A pinned list is over the windows of other apps, but under the menu bar, the Dock and what macOS asks. The shade is always behind it.
        let isPinned = model.isPinned
        let level: NSWindow.Level = isPinned ? .floating + 1 : .statusBar + 3
        if panel.level != level { (panel.level, shade.level) = (level, isPinned ? .floating : .mainMenu + -1) }
        // Open already: the indicator went to the notch or to the menu bar, or the screens changed.
        if panel.isVisible { return arrange() }
        guard let place = place() else { return }
        space = place.space
        farewell?.end()
        farewell = nil
        let view = PanelHost(rootView: panelView)
        view.sizingOptions = []
        panel.contentView = view
        panelHeight = min(500, space)
        arrange()
        view.layoutSubtreeIfNeeded()
        shade.orderFrontRegardless()
        // Pinned before it opened: the app just started, and nobody asked for the keys.
        if isPinned { panel.orderFrontRegardless() } else { focus() }
        panel.makeFirstResponder(nil)
        if isClicked, !Motion.isOff {
            Entrance.play(view)
            Entrance.play(shade.contentView, top: ShadeView.margin)
        }
    }

    private var panelView: PanelView {
        PanelView(model: model, maxHeight: space) { [weak self] height in
            self?.resize(height)
        } drawn: { [weak shade = shade.contentView as? ShadeView] height in
            shade?.height = height
        }
    }

    private func resize(_ height: CGFloat) {
        guard height > 0, height != panelHeight else { return }
        panelHeight = height
        arrange()
    }

    func makeRoom() {
        guard panel.isVisible, !isRoomy else { return }
        isRoomy = true
        arrange()
        takeRoom(after: 0.4)
    }

    /// Nothing moves any more: the window is as tall as the list again.
    private func takeRoom(after wait: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, isRoomy else { return }
            if model.motion != nil { return takeRoom(after: 0.1) }
            isRoomy = false
            arrange()
        }
    }

    /// Puts the list in its place. A new `space` can change its height, which comes back through `resize`.
    private func arrange() {
        guard let place = place() else { return }
        if space != place.space {
            space = place.space
            (panel.contentView as? PanelHost<PanelView>)?.rootView = panelView
        }
        func frame(_ height: CGFloat) -> CGRect {
            CGRect(x: place.corner.x, y: place.corner.y - height, width: PanelView.width, height: height)
        }
        // The shade always has room for the tallest list.
        let room = max(space, panelHeight)
        let all = frame(room).insetBy(dx: -ShadeView.margin, dy: -ShadeView.margin)
        let list = frame(isRoomy ? room : panelHeight)
        if list != panel.frame { panel.setFrame(list, display: true) }
        if all != shade.frame { shade.setFrame(all, display: true) }
    }

    /// The top left corner of the list, and the space below it: where you put it, or else under the notch or the icon.
    private func place() -> (corner: CGPoint, space: CGFloat)? {
        if let corner = model.corner {
            hang = nil
            let spot = spot(corner)
            return (spot.corner, spot.height)
        }
        let anchor: CGRect
        let screen: CGRect
        if let shape, let notch {
            (anchor, screen) = (shape, notch.screen)
        } else if let window = item?.button?.window, let on = window.screen ?? NSScreen.main {
            // A new icon gets its place in the menu bar a moment later. Not forever: a list in the wrong place is better than none.
            if window.frame.midY < on.frame.midY, waits < 40 {
                waits += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.updatePanel() }
                return nil
            }
            (anchor, screen) = (window.frame, on.frame)
        } else {
            return nil
        }
        let hang = Hang(under: anchor, isAtNotch: shape != nil, width: PanelView.width, on: screen).keeping(hang)
        let top = anchor.minY - 8
        self.hang = hang
        return (CGPoint(x: hang.x, y: top), max(300.pt, top - screen.minY - 24))
    }

    private func spot(_ corner: CGPoint) -> Spot {
        // The menu bar can hide itself, the notch cannot.
        Spot(
            corner, width: PanelView.width, scale: Scale.shared.size.factor,
            on: NSScreen.screens.map { screen in
                var free = screen.visibleFrame
                free.size.height = min(free.maxY, screen.frame.maxY - screen.safeAreaInsets.top) - free.minY
                return free
            })
    }

    // MARK: Where you put the list

    var corner: CGPoint { CGPoint(x: panel.frame.minX, y: panel.frame.maxY) }

    func focus() { panel.makeKeyAndOrderFront(nil) }

    func drag() {
        let mouse = NSEvent.mouseLocation
        let corner = corner
        let grip = grip ?? CGSize(width: mouse.x - corner.x, height: mouse.y - corner.y)
        self.grip = grip
        model.corner = spot(CGPoint(x: (mouse.x - grip.width).rounded(), y: (mouse.y - grip.height).rounded())).corner
        arrange()
    }

    func drop() {
        grip = nil
        if model.isPinned { model.write() }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        comeToFront()
        model.look()
    }

    func windowDidResignKey(_ notification: Notification) {
        guard isComing else { return model.lookAway() }
        // Only for a moment, or for good?
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            if let self, !panel.isKeyWindow { model.lookAway() }
        }
    }

    // MARK: VoiceOver

    /// VoiceOver only follows the app in front, and the list opens over the app you work in. So while VoiceOver is on,
    /// PRty comes to the front with it.
    private func comeToFront() {
        guard model.hasVoiceOver, !NSApp.isActive else { return }
        before = NSWorkspace.shared.frontmostApplication
        isComing = true
        NSApp.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.isComing = false }
    }

    /// Back to the app you were in, unless you went to another one yourself.
    private func goBack() {
        defer { before = nil }
        guard let before, NSApp.isActive, !model.isLeaving else { return }
        NSApp.yieldActivation(to: before)
        before.activate()
    }
}

private func + (level: NSWindow.Level, by: Int) -> NSWindow.Level { NSWindow.Level(rawValue: level.rawValue + by) }
