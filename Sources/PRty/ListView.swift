import AppKit
import PRtyCore
import SwiftUI

/// The panel under the notch or the menu bar icon.
struct PanelView: View {
    static var width: CGFloat { 460.pt }
    var model: AppModel
    /// The panel never grows past this.
    var maxHeight: CGFloat
    var resized: (CGFloat) -> Void = { _ in }
    /// The same in every frame of a movement, for the shadow.
    var drawn: @MainActor @Sendable (CGFloat) -> Void = { _ in }
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let isDark = model.theme.isDark ?? (scheme == .dark)
        let theme = model.theme.theme(
            systemIsDark: isDark, systemIsStrong: contrast == .increased || ThemeChoice.isStrong)
        VStack(spacing: 0) {
            switch model.page {
            case .list: ListPage(model: model, maxHeight: maxHeight).transition(.identity)
            case .settings: SettingsPage(model: model, maxHeight: maxHeight).transition(.identity)
            }
        }
        .environment(\.theme, theme).environment(\.colorScheme, isDark ? .dark : .light)
        .font(.system(size: 13.pt)).foregroundStyle(theme.ink)
        .frame(width: PanelView.width).fixedSize(horizontal: false, vertical: true)
        .background { Sheet(drawn: drawn).fill(theme.background) }
        .clipShape(.rect(cornerRadius: 14.pt))
        .overlay { RoundedRectangle(cornerRadius: 14.pt).strokeBorder(theme.ring) }
        .gesture(drag(model, after: 4))
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            model.height = $0
            resized($0)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// The fill of the panel, which says how tall it is drawn. SwiftUI tells everyone else only where a movement ends.
private struct Sheet: Shape {
    var drawn: @MainActor @Sendable (CGFloat) -> Void

    func path(in rect: CGRect) -> Path {
        let height = rect.height
        let drawn = drawn
        if Thread.isMainThread {
            MainActor.assumeIsolated { drawn(height) }
        } else {
            DispatchQueue.main.async { drawn(height) }
        }
        return Path(rect)
    }
}

/// Moves the list. What you can click or scroll comes first.
@MainActor private func drag(_ model: AppModel, after distance: CGFloat) -> some Gesture {
    DragGesture(minimumDistance: distance).onChanged { _ in model.window?.drag() }.onEnded { _ in model.window?.drop() }
}

/// The header moves the list from anywhere, also from its buttons once the mouse is on its way: little else may be left on the screen.
struct Handle: ViewModifier {
    var model: AppModel
    func body(content: Content) -> some View { content.contentShape(.rect).highPriorityGesture(drag(model, after: 6)) }
}

/// Keeps the list open, whatever you click.
private struct PinButton: View {
    var model: AppModel
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        let isPinned = model.isPinned
        Button {
            model.togglePin()
        } label: {
            ZStack {
                if model.holdsCommand {
                    Keys("P")
                } else {
                    Icon(kind: .pin, size: 16).background {
                        Mark(kind: .pin).fill().opacity(isPinned ? 1 : 0).animation(
                            isStill ? nil : Motion.light, value: isPinned)
                    }
                }
            }
            .frame(width: 32.pt, height: 32.pt).background(
                isPinned ? theme.selected : .clear, in: .rect(cornerRadius: 6.pt))
        }
        .look(QuietStyle.icon).foregroundStyle(isPinned ? theme.ink : theme.muted)
        .help(isPinned ? "Unpin, ⌘P" : "Pin: the list stays open, ⌘P")
        .accessibilityHint("Keeps the list open. Command P").accessibilityLabel("Pin").accessibilityValue(
            isPinned ? "On" : "Off"
        ).accessibilityAddTraits(.isToggle)
    }
}

/// Only a pinned list has one.
struct CloseButton: View {
    var model: AppModel
    @Environment(\.theme) private var theme

    var body: some View {
        Button {
            model.unpinAndClose()
        } label: {
            Icon(kind: .cross, size: 18).frame(width: 32.pt, height: 32.pt)
        }
        .look(QuietStyle.icon).foregroundStyle(theme.muted).help("Unpin and close").accessibilityLabel(
            "Unpin and close the list")
    }
}

private struct ListPage: View {
    var model: AppModel
    var maxHeight: CGFloat
    @Environment(\.theme) private var theme
    /// For each tab: the one that goes away is measured once more, with the folds of the one that comes.
    @State private var contentHeights: [AppModel.Tab: CGFloat] = [:]
    @State private var bannerHeight: CGFloat = 0
    @State private var edges = Edges()
    private var barHeight: CGFloat { model.selection.isEmpty ? 0 : SelectionBar.height }
    /// The header and the footer.
    static var frame: CGFloat { 50.pt + 40.pt + 1 }
    @Environment(\.accessibilityReduceMotion) private var isStill

    init(model: AppModel, maxHeight: CGFloat) {
        (self.model, self.maxHeight) = (model, maxHeight)
        // Back from Settings, the list goes on from the height of that page.
        _contentHeights = State(initialValue: [
            model.tab: max(0, model.height - ListPage.frame - keysHeight - barHeight)
        ])
    }

    /// The keys stand in rows of three, above the line that is always there. In a short list they scroll, and leave room for a row.
    private var keysHeight: CGFloat {
        guard model.showsKeys else { return 0 }
        return min(
            CGFloat(keyRows.count) * 26.pt + 11.pt,
            max(37.pt, maxHeight - ListPage.frame - 70.pt - bannerHeight - barHeight)
        )
    }

    var body: some View {
        let tab = model.tab
        let contentHeight = contentHeights[tab] ?? contentHeights.values.first ?? 0
        let height = min(contentHeight, maxHeight - ListPage.frame - keysHeight - bannerHeight - barHeight)
        header
        VStack(spacing: 0) {
            if let text = model.chatTrouble {
                banner(text) { Button("Choose terminal") { model.turn(to: .settings) }.look(PushStyle()) }
            } else if let text = bannerText {
                banner(text) { if case .limited = model.trouble {} else { checkNow } }
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            bannerHeight = $0
        }
        ScrollViewReader { scroll in
            ScrollView {
                content.environment(\.theme, tab == .mine ? theme.own : theme).padding(
                    .init(top: 4.pt, leading: 6.pt, bottom: 6.pt, trailing: 6.pt)
                )
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: { new in
                    withAnimation(model.motion?.animation) { contentHeights[tab] = new }
                }
                .modifier(FindsEdges(edges: $edges))
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: height).modifier(Cues(scrolls: contentHeight > height + 1, edges: edges))
            .onChange(of: model.reveal) { _, key in if let key { scroll.scrollTo(key) } }
            .onChange(of: height) { old, new in
                if new < old, let selected = model.selected { scroll.scrollTo(selected) }
            }
            .id(tab)
        }
        .modifier(Arrives(x: -8, animation: model.motion == nil ? nil : Motion.glide(0.18)))
        // Under the list: on top it would push every row away from your pointer.
        if let repository = model.selection.repository {
            SelectionBar(model: model, count: model.selection.count, repository: repository).transition(Soft.bar)
        }
        footer
    }

    private var checkNow: some View {
        Button {
            model.refresh()
        } label: {
            HStack(spacing: 6.pt) {
                if model.isChecking { Spinner(isOn: true, size: 12) }
                Text("Check GitHub now")
            }
        }
        .look(PushStyle())
    }

    private var header: some View {
        HStack(spacing: 8.pt) {
            if model.isSignedOut || model.isFirstCheck {
                if model.isFirstCheck, model.trouble == nil {
                    Text("Checking GitHub…").foregroundStyle(theme.muted).padding(.leading, 4.pt)
                }
            } else {
                TabSwitch(model: model)
            }
            Spacer(minLength: 0)
            refresh
            // Not at the end: the x comes in there, and must not be under the second click of two.
            PinButton(model: model)
            Button {
                model.turn(to: .settings)
            } label: {
                ZStack { if model.holdsCommand { Keys(",") } else { Icon(kind: .settings, size: 16) } }.frame(
                    width: 32.pt, height: 32.pt)
            }
            .look(QuietStyle.icon).foregroundStyle(theme.muted).help("Settings, ⌘,").accessibilityLabel("Settings")
            .accessibilityHint("Command Comma")
            if model.isPinned { CloseButton(model: model) }
        }
        .padding(.leading, 12.pt).padding(.trailing, 8.pt).frame(height: 50.pt)
        .overlay(alignment: .bottom) { theme.line.frame(height: 1) }
        .modifier(Handle(model: model))
    }

    /// The age of the list, and the arrow that makes it new. Both are one button.
    private var refresh: some View {
        Button {
            model.refresh()
        } label: {
            HStack(spacing: 6.pt) {
                if model.isChecking, isStill || Motion.isReduced {
                    // The arrow does not turn then, so a word says it.
                    Text("Checking…").font(.system(size: 12.pt)).fixedSize().accessibilityLabel("Refresh. Checking")
                } else if let at = model.checkedAt, !model.isSignedOut {
                    TimelineView(.periodic(from: .now, by: 1)) { time in
                        let age = Age(of: at, now: time.date)
                        Text(age.short).font(.system(size: 12.pt)).monospacedDigit().fixedSize().accessibilityLabel(
                            "Refresh. Checked \(age.spoken) ago")
                    }
                } else {
                    Color.clear.frame(width: 0, height: 0).accessibilityLabel("Refresh")
                }
                ZStack {
                    Spinner(isOn: model.isChecking).opacity(model.holdsCommand ? 0 : 1)
                    if model.holdsCommand { Keys("R") }
                }
                .frame(width: 18.pt)
            }
            .padding(.horizontal, 7.pt).frame(height: 32.pt)
        }
        .look(QuietStyle.icon).foregroundStyle(theme.muted).help("Refresh, ⌘R")
        .accessibilityHint("Command R")
    }

    private var bannerText: String? {
        let old =
            model.checkedAt.map { " This list is from \(Age(of: $0, now: .now).long)." }
            ?? " It tries again every \(model.interval.name)."
        return switch model.trouble {
        case .offline: "Can’t reach GitHub. Check your connection.\(old)"
        case .failed(let why): "\(why)\(old)"
        case .limited(let until):
            "You’ve used up GitHub’s limit. The list updates again at \(until.formatted(date: .omitted, time: .shortened))."
        case .noCLI, .signedOut, nil: nil
        }
    }

    private func banner(_ text: String, @ViewBuilder button: () -> some View) -> some View {
        HStack(spacing: 12.pt) {
            Text(text).font(.system(size: 12.pt)).fixedSize(horizontal: false, vertical: true).frame(
                maxWidth: .infinity, alignment: .leading)
            button().environment(\.theme, theme.onNote)
        }
        .padding(.init(top: 10.pt, leading: 16.pt, bottom: 10.pt, trailing: 12.pt)).frame(minHeight: 53.pt)
        .background(theme.note).overlay(alignment: .bottom) { theme.line.frame(height: 1) }
    }

    @ViewBuilder private var content: some View {
        VStack(spacing: 0) {
            if model.trouble == .signedOut {
                SetupView(
                    title: "GitHub CLI is signed out",
                    text: "PRty uses its login. Sign in from a terminal, then check again.",
                    commands: ["gh auth login"], check: model.refresh)
            } else if model.trouble == .noCLI {
                SetupView(
                    title: "GitHub CLI is missing",
                    text: "PRty uses its login. Install it and sign in from a terminal, then check again.",
                    commands: ["brew install gh", "gh auth login"], check: model.refresh)
            } else if model.isFirstCheck {
                Placeholder()
            } else {
                let repositories = model.board.repositories(model.tab)
                ForEach(repositories) { repository in
                    VStack(spacing: 0) {
                        RepositoryHeading(model: model, repository: repository).padding(
                            .top, repository.id == repositories.first?.id ? 0 : 4.pt
                        )
                        .id(Stop.repository(repository.id))
                        if !model.isFolded(repository.id) {
                            ForEach(repository.news) {
                                RowView(model: model, row: $0, isGrouped: false).asRow(.row($0.id))
                            }
                            ForEach(repository.groups) { GroupView(model: model, group: $0) }
                        }
                    }
                    .modifier(Dims(isDim: isOther(repository.id))).geometryGroup().transition(Soft.row)
                }
                if repositories.isEmpty { empty }
                if !model.board.done(model.tab).isEmpty { done }
            }
        }
    }

    private var empty: some View {
        // It seldom gets empty, so here one comes after the other. A list that is empty from the start is just there.
        let comes = model.motion != nil
        func arrives(_ wait: TimeInterval) -> Arrives {
            Arrives(y: 6, blur: 4, animation: comes ? Motion.glide(0.3).delay(wait) : nil)
        }
        return VStack(spacing: 2.pt) {
            Text("Nothing! Let’s PRty!").font(.system(size: 17.pt, weight: .bold)).frame(height: 22.pt)
                .accessibilityAddTraits(.isHeader).modifier(arrives(0.08))
            PartyView(isPinned: model.isPinned).modifier(arrives(0.18))
        }
        // The floor goes from side to side.
        .padding(.init(top: 24.pt, leading: (-6).pt, bottom: 2.pt, trailing: (-6).pt))
    }

    /// The section at the bottom: Reviewed, or Merged on Mine.
    @ViewBuilder private var done: some View {
        let rows = model.board.done(model.tab)
        theme.line.frame(height: 1).padding(.init(top: 8.pt, leading: 10.pt, bottom: 4.pt, trailing: 10.pt))
        Button {
            model.toggleDone()
        } label: {
            HStack(spacing: 6.pt) {
                Mark(kind: .caret).fill().frame(width: 10.pt, height: 10.pt).rotationEffect(
                    .degrees(model.showsDone ? 90 : 0))
                Text(model.tab == .mine ? "Merged" : "Reviewed").fontWeight(.bold)
                Text("\(rows.count)").monospacedDigit().foregroundStyle(theme.muted)
                Spacer()
                Keys("Space")
            }
            .padding(.horizontal, 10.pt).frame(height: 36.pt)
        }
        .look(QuietStyle(radius: 8.pt, reach: Reach(y: 2.pt), givesWay: false)).accessibilityValue(
            model.showsDone ? "Open" : "Closed")
        if model.showsDone {
            ForEach(rows) {
                DoneRow(model: model, row: $0).modifier(Dims(isDim: isOther($0.id.repo))).asRow(.row($0.id))
            }
        }
    }

    /// While you select in one repository, the others step back.
    private func isOther(_ repository: String) -> Bool { model.selection.repository.map { $0 == repository } == false }

    private var footer: some View {
        VStack(spacing: 0) {
            if model.showsKeys {
                ScrollView { allKeys.padding(.top, 11.pt) }.scrollBounceBehavior(.basedOnSize).frame(height: keysHeight)
            }
            HStack(spacing: 12.pt) {
                Brand(model: model)
                Button {
                    model.toggleKeys()
                } label: {
                    HStack(spacing: 6.pt) {
                        Keys("?")
                        // A note or an undo needs the room of the words.
                        if model.footnote == nil, model.offer?.undo == nil {
                            Text(model.showsKeys ? "hide shortcuts" : "shortcuts").fixedSize().transition(Soft.line)
                        }
                    }
                    .padding(.horizontal, 6.pt).frame(height: 28.pt)
                }
                .look(QuietStyle(reach: Reach(y: 6.pt))).padding(.leading, (-6).pt)
                .accessibilityLabel(model.showsKeys ? "Hide shortcuts" : "Show shortcuts")
                // One goes while the next one comes, so they share the place.
                ZStack(alignment: .trailing) {
                    if let note = model.footnote {
                        HStack(spacing: 5.pt) {
                            if note.isDone { Icon(kind: .check, size: 13) }
                            Text(note.text).lineLimit(1)
                        }
                        .accessibilityHidden(true).transition(Soft.line)
                    } else if let undo = model.offer?.undo {
                        HStack(spacing: 5.pt) {
                            Text(undo.text).lineLimit(1).accessibilityHidden(true)
                            Button {
                                model.undo()
                            } label: {
                                HStack(spacing: 6.pt) {
                                    Text("Undo").fontWeight(.bold).foregroundStyle(theme.ink)
                                    Keys("⌘Z")
                                }.padding(.horizontal, 7.pt).frame(height: 28.pt)
                            }
                            .look(QuietStyle(reach: Reach(y: 6.pt))).padding(.trailing, (-4).pt).accessibilityLabel(
                                "Undo. \(undo.text)")
                        }
                        .transition(Soft.line)
                    } else if model.showsKeys, !model.selection.isEmpty || !model.isPinned {
                        hint(Hint(["esc"], model.selection.isEmpty ? "close" : "unselect all")).accessibilityHidden(
                            true
                        ).transition(Soft.line)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                QuitButton()
            }
            .frame(height: 40.pt).padding(.top, 1)
        }
        .font(.system(size: 12.pt)).foregroundStyle(theme.muted).padding(.horizontal, 16.pt)
        .background(theme.background).overlay(alignment: .top) { theme.line.frame(height: 1) }
        // It moves as one, with what is leaving it, and the bar of a selection comes out from behind it.
        .geometryGroup().zIndex(1)
    }

    private struct Hint {
        var keys: [String]
        var word: String
        /// What a key cannot do now is dimmed.
        var works: Bool
        /// How many thirds of the list it takes.
        var columns: Int
        /// The keys for VoiceOver.
        var spoken: [String]

        init(_ keys: [String], _ word: String, works: Bool = true, columns: Int = 1, spoken: [String]? = nil) {
            self.keys = keys
            self.word = word
            self.works = works
            self.columns = columns
            self.spoken = spoken ?? keys
        }
    }

    /// Every key of the list, with what it does to the selected row. They keep their places, so the eye finds them again.
    private var keys: [Hint] {
        let isReady = !model.isSignedOut && !model.isFirstCheck
        // Nothing closes a pinned list but its x.
        let general =
            [
                Hint(["⌘ 1", "⌘ 2"], "tabs", works: isReady), Hint(["⌘ R"], "refresh"), Hint(["⌘ ,"], "settings"),
                Hint(["⌘ P"], model.isPinned ? "unpin" : "pin"),
            ]
            + (model.stops.isEmpty && model.offer == nil ? [] : [Hint(["⌘ Z"], "undo", works: model.offer != nil)])
            + (model.isPinned ? [] : [Hint(["⌘ W"], "close")])
            + [
                Hint(["⇧ ⌘ F"], "feedback"),
                // Your own shortcut can have five keys, which do not fit a third of the list.
                Hint(model.shortcut.keys, "open anywhere", columns: 2),
            ]
        guard !model.stops.isEmpty else { return general }
        let row = model.selectedRow
        let isMine = model.tab == .mine
        let actions = row.map(model.menuActions) ?? []
        let heading = model.selectedHeading
        // ⌘ ↵ and ⌘ C take what is selected, wherever the cursor is.
        let isMany = model.selection.count > 1
        return [
            Hint(["↵"], heading.map { model.isFolded($0) ? "unfold" : "fold" } ?? "open"),
            Hint(
                ["⌘ ↵"], isMany ? "one chat" : actions.contains(.resume) ? "resume chat" : "chat",
                works: row != nil || !model.selection.isEmpty),
            Hint(["⇧ ↵"], "open stack", works: actions.contains { if case .openStack = $0 { true } else { false } }),
            Hint(["⌘ C"], isMany ? "copy links" : "copy link", works: row != nil || !model.selection.isEmpty),
            Hint(
                ["⌘ ⌫"], actions.contains(.wake) ? "wake now" : "snooze \(model.nap.short)",
                works: row != nil && !isMine),
            Hint(
                ["⌫"], "clear news",
                works: row.map { model.selection.allows(.clear, for: $0, among: model.rows(for: $0)) } == true),
            Hint(["⌘ ."], "menu", works: row != nil),
            Hint(["↑", "↓", "J", "K"], "move"),
            Hint(["←", "→"], "fold, unfold", works: heading != nil),
            // On a heading Space folds it, as ↵ does. Three keys and "fold, unfold" do not fit a third of the list.
            Hint(
                ["Space"], heading.map { model.isFolded($0) ? "unfold" : "fold" } ?? (isMine ? "merged" : "reviewed"),
                works: heading != nil || !model.board.done(model.tab).isEmpty),
            // Four keys do not fit a third of the list, so each ⇧ is shown for two of them, and said for each.
            Hint(["⇧ ↑ ↓", "⇧ J K"], "select", works: row != nil, spoken: ["⇧ ↑", "⇧ ↓", "⇧ J", "⇧ K"]),
            // As in the bar over a selection: "select, unselect" is too long for a third of the list.
            Hint(["⌘ →", "⌘ ←"], "add, remove", works: row != nil),
        ] + general
    }

    /// The keys in rows of three thirds.
    private var keyRows: [[Hint]] {
        keys.reduce(into: [[]]) { rows, hint in
            if rows[rows.count - 1].reduce(hint.columns, { $0 + $1.columns }) > 3 { rows.append([]) }
            rows[rows.count - 1].append(hint)
        }
    }

    private var allKeys: some View {
        // Each has a fixed width, so that a long one cannot push the others out of the list.
        let third = (PanelView.width - 2 * 16.pt) / 3
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(keyRows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, key in
                        hint(key).opacity(key.works ? 1 : 0.38)
                            .frame(width: third * CGFloat(key.columns), height: 26.pt, alignment: .leading)
                    }
                }
            }
        }
    }

    private func hint(_ hint: Hint) -> some View {
        HStack(spacing: 6.pt) {
            Keys(hint.keys)
            Text(hint.word).fixedSize()
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(hint.word). \(Spoken.keys(hint.spoken))")
        .accessibilityAddTraits(.isStaticText)
    }
}

/// A row of the list, where `Stop` finds it.
extension View {
    fileprivate func asRow(_ stop: Stop) -> some View { id(stop).geometryGroup().transition(Soft.row) }
}

/// The other repositories, while you select in one.
private struct Dims: ViewModifier {
    var isDim: Bool
    func body(content: Content) -> some View { content.paced(Motion.light) { $0.opacity(isDim ? 0.7 : 1) } }
}

/// Under the list while rows are selected: how many, where, and what you can do with them.
private struct SelectionBar: View {
    static var height: CGFloat { 9.pt + 26.pt + 5.pt + 16.pt + 9.pt }
    var model: AppModel
    /// Not read from the model, which has nothing selected any more while the bar fades out.
    var count: Int, repository: String
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 5.pt) {
            HStack(spacing: 6.pt) {
                SelectedMark()
                Text("\(Text("\(count) selected").fontWeight(.bold)) in \(Text(verbatim: repository))").foregroundStyle(
                    theme.ink)
                Spacer(minLength: 8.pt)
                Button {
                    model.unselectAll()
                } label: {
                    HStack(spacing: 6.pt) {
                        Text("Unselect all")
                        Keys(["esc"], isSmall: true, isStrong: true)
                    }
                }
                .look(PushStyle(isSmall: true)).environment(\.theme, theme.onNote)
            }
            .frame(height: 26.pt)
            HStack(spacing: 14.pt) {
                hint(["⇧↑↓JK"], "select")
                hint(["⌘→", "⌘←"], "add, remove")
                hint(["⌘C"], "copy links")
                hint(["⌘↵"], "one chat")
            }
            .frame(height: 16.pt).accessibilityHidden(true)
        }
        .lineLimit(1).font(.system(size: 12.pt)).foregroundStyle(theme.muted)
        .padding(.init(top: 9.pt, leading: 16.pt, bottom: 9.pt, trailing: 10.pt)).frame(
            maxWidth: .infinity, alignment: .leading
        )
        .frame(height: SelectionBar.height)
        .background(theme.note).overlay(alignment: .top) { theme.line.frame(height: 1) }
        .accessibilityElement(children: .contain).accessibilityLabel(
            "\(count) selected in \(Spoken.name(repository))")
    }

    private func hint(_ keys: [String], _ word: String) -> some View {
        HStack(spacing: 4.pt) {
            Keys(keys, isSmall: true)
            Text(word)
        }
        .fixedSize()
    }
}

/// Reviews and Mine, each with what waits there.
private struct TabSwitch: View {
    var model: AppModel
    @Environment(\.theme) private var theme
    @State private var over: AppModel.Tab?

    var body: some View {
        HStack(spacing: 2.pt) {
            tab(.reviews, "Reviews", key: "1", count: model.board.waiting.count)
            tab(.mine, "Mine", key: "2", count: model.board.news.count)
        }
        .padding(2.pt).background(theme.track, in: .rect(cornerRadius: 9.pt))
        .accessibilityElement(children: .contain).accessibilityLabel("Lists")
    }

    private func tab(_ tab: AppModel.Tab, _ word: String, key: String, count: Int) -> some View {
        let isOn = model.tab == tab
        return Button {
            model.show(tab)
        } label: {
            HStack(spacing: 6.pt) {
                Text(word).font(.system(size: 13.pt, weight: .bold)).foregroundStyle(
                    isOn || over == tab ? theme.ink : theme.muted)
                if count > 0 {
                    Text("\(count)").font(.system(size: 11.pt, weight: .heavy)).monospacedDigit().rolls(count)
                        .foregroundStyle(Theme.black)
                        .padding(.horizontal, 4.pt).frame(minWidth: 16.pt).frame(height: 16.pt).background(
                            tab == .mine ? Theme.teal : Theme.orange, in: .capsule)
                }
                Text("⌘\(key)").font(.system(size: 12.pt)).foregroundStyle(theme.muted)
            }
            .lineLimit(1).fixedSize().padding(.horizontal, 9.pt).frame(height: 28.pt)
            .background {
                if isOn {
                    RoundedRectangle(cornerRadius: 7.pt).fill(theme.thumb).shadow(
                        color: .black.opacity(0.14), radius: 1.5, y: 1
                    )
                    .overlay { RoundedRectangle(cornerRadius: 7.pt).stroke(.black.opacity(0.06), lineWidth: 0.5) }
                }
            }
            .reaches(Reach(y: 6.pt)).onHover { if $0 { over = tab } else if over == tab { over = nil } }
        }
        .buttonStyle(.plain).reaching(Reach(y: 6.pt))
        .accessibilityLabel(count == 0 ? word : tab == .mine ? "\(word), \(count) with news" : "\(word), \(count)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The name of a repository, above its PRs. It folds them away.
private struct RepositoryHeading: View {
    var model: AppModel
    var repository: Repository
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isStill
    /// VoiceOver reads this heading, so the keys of the list are for it too.
    @AccessibilityFocusState private var isRead: Bool

    var body: some View {
        let isFolded = model.isFolded(repository.id)
        let isSelected = model.selected == .repository(repository.id)
        let count = repository.rows.count
        let fresh = isFolded ? repository.fresh : 0
        let name = repository.id.split(separator: "/", maxSplits: 1).map(String.init)
        Button {
            model.toggle(repository.id)
        } label: {
            HStack(spacing: 6.pt) {
                Mark(kind: .caret).fill().foregroundStyle(theme.muted).frame(width: 10.pt, height: 10.pt)
                    .rotationEffect(
                        .degrees(isFolded ? 0 : 90)
                    )
                    .animation(isStill ? nil : Motion.glide(Motion.close), value: isFolded)
                Icon(kind: .repository, size: 14).foregroundStyle(theme.muted)
                Text(
                    "\(Text(verbatim: name[0] + "/").foregroundStyle(theme.muted))\(Text(verbatim: name.last ?? "").fontWeight(.bold))"
                ).lineLimit(1)
                Text("\(count)").monospacedDigit().foregroundStyle(theme.muted).fixedSize()
                Spacer(minLength: 8.pt)
                Keys(isFolded ? "→" : "←").isCursor(isSelected)
                if fresh > 0 {
                    // The dot stands where those of the rows do.
                    HStack(spacing: 6.pt) {
                        Text("\(fresh) new").font(.system(size: 12.pt, weight: .bold)).monospacedDigit()
                            .foregroundStyle(
                                theme.news)
                        Dot()
                    }
                    .fixedSize().transition(Soft())
                }
            }
            .padding(.horizontal, 10.pt).frame(height: 36.pt)
            .background { RoundedRectangle(cornerRadius: 8.pt).fill(theme.selected).isCursor(isSelected) }
            .overlay { CursorRing(isOn: isSelected && model.isByKey) }
            .reaches(Reach(y: 2.pt))
        }
        .buttonStyle(.plain).reaching(Reach(y: 2.pt)).help(repository.id).modifier(
            Selects(model: model, stop: .repository(repository.id))
        )
        .accessibilityLabel(repository.spoken(isFolded: isFolded)).accessibilityHint("")
        .accessibilityFocused($isRead)
        .onChange(of: isRead) { _, reads in if reads { model.read(.repository(repository.id)) } }
        .accessibilityAddTraits(isSelected ? [.isHeader, .isSelected] : .isHeader)
    }
}

/// The line over a stack. All of it opens the stack on GitHub, if GitHub has a number for it.
private struct StackHeading: View {
    var group: PRtyCore.Group
    var stack: StackPlace
    var isMine: Bool
    var open: (Int) -> Void
    @Environment(\.theme) private var theme
    @State private var isOver = false

    var body: some View {
        if let number = group.number {
            Button {
                open(number)
            } label: {
                line(number)
            }
            .buttonStyle(.plain).onHover { isOver = $0 }.help("Open stack #\(number) on GitHub")
            .accessibilityLabel("\(group.isWhole ? "Stack" : "Part of a stack") of \(stack.size)")
            .accessibilityHint("Opens the stack on GitHub")
        } else {
            line(nil)
        }
    }

    private func line(_ number: Int?) -> some View {
        HStack(spacing: 5.pt) {
            Icon(kind: .stack, size: 14)
            Text(
                "\(Text(group.isWhole ? "Stack of \(stack.size)" : "Part of a stack of \(stack.size)").fontWeight(.bold).foregroundStyle(theme.ink))\(group.isWhole ? " · on \(stack.base)" : isMine ? "" : " · \(group.rows.count) for you")"
            )
            .monospacedDigit().lineLimit(1)
            if let number {
                HStack(spacing: 2.pt) {
                    Text(verbatim: "#\(number)").monospacedDigit().underline(color: isOver ? theme.ink : theme.dash)
                    Icon(kind: .link, size: 11)
                }
                .fontWeight(.bold).foregroundStyle(theme.ink).fixedSize().padding(.leading, 4.pt)
            }
        }
        .font(.system(size: 12.pt)).foregroundStyle(theme.muted).padding(.top, 8.pt).frame(
            maxWidth: .infinity, alignment: .leading
        ).frame(height: 36.pt).contentShape(.rect)
    }
}

/// A stack, or one row.
private struct GroupView: View {
    var model: AppModel
    var group: PRtyCore.Group
    @Environment(\.theme) private var theme
    private var isMine: Bool { model.tab == .mine }

    var body: some View {
        if let stack = group.stack {
            VStack(alignment: .leading, spacing: 0) {
                StackHeading(group: group, stack: stack, isMine: isMine) { model.openStack($0, of: group.id) }
                VStack(spacing: 0) {
                    ForEach(group.rows) { RowView(model: model, row: $0, isGrouped: true).asRow(.row($0.id)) }
                }
                .padding(.leading, 6.pt)
                .overlay(alignment: .leading) {
                    Line().stroke(
                        group.isWhole ? theme.rail : theme.dash,
                        style: StrokeStyle(lineWidth: 2, dash: group.isWhole ? [] : [4.pt, 4.pt])
                    ).frame(width: 2)
                }
                .padding(.leading, 4.pt)
            }
            .padding(.init(top: 4.pt, leading: 10.pt, bottom: 4.pt, trailing: 0)).geometryGroup().transition(Soft.row)
        } else {
            ForEach(group.rows) { RowView(model: model, row: $0, isGrouped: false).asRow(.row($0.id)) }
        }
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path {
                $0.move(to: CGPoint(x: rect.midX, y: 0))
                $0.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            }
        }
    }
}

private struct RowView: View {
    var model: AppModel
    var row: Row
    var isGrouped: Bool
    @Environment(\.theme) private var theme
    private var isMine: Bool { model.tab == .mine }

    var body: some View {
        ActionRow(model: model, row: row) {
            HStack(spacing: 10.pt) {
                SwiftUI.Group {
                    if isMine {
                        StandingMark(row: row)
                    } else {
                        Avatar(login: row.subject.author.login, url: row.subject.author.avatar)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                VStack(alignment: .leading, spacing: 2.pt) {
                    if let reason = row.reason {
                        HStack(spacing: 5.pt) {
                            // Your own PRs have it in the circle in front.
                            if !isMine { Icon(kind: reason.mark, size: 13) }
                            Text(reason.text)
                        }
                        .font(.system(size: 12.pt, weight: .bold)).foregroundStyle(theme.news(reason.tone)).frame(
                            height: 16.pt)
                    }
                    Text(row.subject.title).fontWeight(.semibold).frame(height: 17.pt)
                    HStack(spacing: 4.pt) {
                        Text(verbatim: isMine ? "#\(row.id.number)" : "\(row.subject.author.login) · #\(row.id.number)")
                            .layoutPriority(isMine ? 1 : 0)
                        if let status = row.status {
                            Text("·")
                            Text(status.text).fontWeight(status.tone == .calm ? .regular : .semibold).foregroundStyle(
                                theme.word(status.tone))
                        }
                        if row.stack != nil, !isGrouped {
                            Text("·")
                            Icon(kind: .stack, size: 13)
                            Text("in a stack").fixedSize()
                        }
                    }
                    .font(.system(size: 12.pt)).foregroundStyle(theme.muted).frame(height: 16.pt)
                }
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                // Before the dot, with its place kept, so that the dot never moves for the cursor.
                Keys("↵").isCursor(model.selected == .row(row.id))
                if row.isNew {
                    Dot().transition(Soft.mark)
                }
            }
            .padding(.horizontal, 10.pt).padding(.vertical, 8.pt).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// In front of your own PRs: the news, or where the PR stands.
private struct StandingMark: View {
    var row: Row
    @Environment(\.theme) private var theme

    var body: some View {
        let tone = row.reason?.tone ?? row.standing?.tone ?? .calm
        Icon(kind: row.reason?.mark ?? row.standing?.mark ?? .clock, size: 15)
            .foregroundStyle(tone == .calm ? theme.calm : theme.news(tone)).frame(width: 24.pt, height: 24.pt)
            .background(tone == .good ? theme.goodTint : tone == .bad ? theme.badTint : theme.calmTint, in: .circle)
    }
}

extension Theme {
    fileprivate func news(_ tone: Tone) -> Color { tone == .good ? goodNews : tone == .bad ? badNews : news }
    fileprivate func word(_ tone: Tone) -> Color { tone == .good ? good : tone == .bad ? bad : muted }
}

extension Reason {
    fileprivate var mark: Mark.Kind {
        switch self {
        case .reReview: .again
        case .comment, .commentFrom: .comment
        case .mention: .mention
        case .approved: .check
        case .changesRequested: .changes
        case .checksFailed: .cross
        case .conflicts: .warning
        }
    }
}

extension Standing {
    fileprivate var mark: Mark.Kind {
        switch self {
        case .ready, .readyAfter, .approved: .check
        case .changesRequested: .changes
        case .checksFailed: .cross
        case .conflicts: .warning
        case .commented: .comment
        case .draft: .draft
        case .checksRunning, .unasked, .waiting: .clock
        }
    }
}

/// A row of Reviewed or Merged.
private struct DoneRow: View {
    var model: AppModel
    var row: Row
    @Environment(\.theme) private var theme

    private var state: (text: String, color: Color) {
        switch row.verdict {
        case .approved: ("You approved", theme.good)
        case .changesRequested: ("You asked for changes", theme.bad)
        case .dismissed: ("Your review was dismissed", theme.muted)
        case .commented, nil: ("You commented", theme.muted)
        }
    }

    var body: some View {
        ActionRow(model: model, row: row) {
            HStack(spacing: 8.pt) {
                HStack(spacing: 4.pt) {
                    Text(row.subject.title)
                    Text(verbatim: "#\(row.id.number)").foregroundStyle(theme.muted).layoutPriority(1)
                }
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Keys("↵").isCursor(model.selected == .row(row.id))
                if let snooze = row.snooze {
                    TimelineView(.periodic(from: .now, by: 30)) { time in
                        HStack(spacing: 4.pt) {
                            Icon(kind: .moon, size: 12)
                            Text("Snoozed, \(snooze.left(at: time.date))")
                        }
                    }
                    .fontWeight(.semibold).foregroundStyle(theme.muted).fixedSize()
                } else if let merged = row.subject.mergedAt {
                    TimelineView(.periodic(from: .now, by: 30)) { time in
                        Text("Merged \(Age(of: merged, now: time.date).short)")
                    }
                    .fontWeight(.semibold).monospacedDigit().foregroundStyle(theme.muted).fixedSize()
                } else {
                    Text(state.text).fontWeight(.semibold).foregroundStyle(state.color).fixedSize()
                }
            }
            .font(.system(size: 12.pt)).padding(.leading, 26.pt).padding(.trailing, 10.pt).frame(height: 40.pt)
        }
    }
}

/// How to sign in, with commands to copy.
private struct SetupView: View {
    var title: String
    var text: String
    var commands: [String]
    var check: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var copied: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10.pt) {
            VStack(alignment: .leading, spacing: 4.pt) {
                Text(title).font(.system(size: 15.pt, weight: .bold))
                Text(text).lineSpacing(2.pt).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(commands, id: \.self) { command in
                HStack {
                    Text(command).font(.system(size: 12.pt, design: .monospaced)).textSelection(.enabled)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                        copied = command
                    } label: {
                        HStack(spacing: 6.pt) {
                            ZStack {
                                Icon(kind: .copy, size: 14).modifier(Swap(isIn: copied != command))
                                Icon(kind: .check, size: 14).modifier(Swap(isIn: copied == command))
                            }
                            .animation(isStill ? nil : Motion.glide(0.22), value: copied)
                            Text(copied == command ? "Copied" : "Copy")
                        }
                    }
                    .look(PushStyle(start: 8.pt)).environment(\.theme, theme.onNote).accessibilityLabel(
                        "Copy \(command)")
                }
                .padding(.init(top: 6.pt, leading: 12.pt, bottom: 6.pt, trailing: 6.pt)).background(
                    theme.note, in: .rect(cornerRadius: 13.pt))
            }
            Button("Check sign-in again", action: check).look(PushStyle(isMain: true)).padding(.top, 2.pt)
        }
        .padding(.init(top: 12.pt, leading: 10.pt, bottom: 8.pt, trailing: 10.pt)).frame(
            maxWidth: .infinity, alignment: .leading)
    }
}

/// One of two icons in the same place.
private struct Swap: ViewModifier {
    var isIn: Bool
    func body(content: Content) -> some View {
        content.opacity(isIn ? 1 : 0).scaleEffect(isIn ? 1 : 0.25).blur(radius: isIn ? 0 : 4)
    }
}

/// How far the list goes on above and below what shows of it.
struct Edges: Equatable { var above: CGFloat = 0, below: CGFloat = 0 }

/// On the content of a scroll view.
struct FindsEdges: ViewModifier {
    @Binding var edges: Edges

    func body(content: Content) -> some View {
        content.onGeometryChange(for: Edges.self) { space in
            guard let shown = space.bounds(of: .scrollView) else { return Edges() }
            // More than this looks the same, so the list is not drawn again for it.
            return Edges(
                above: min(max(shown.minY, 0), Cues.height),
                below: min(max(space.size.height - shown.maxY, 0), Cues.height))
        } action: {
            edges = $0
        }
    }
}

/// On a scroll view: a soft shadow at the end where it goes on.
struct Cues: ViewModifier {
    nonisolated static let height: CGFloat = 9
    /// Not while the list only moves to its new height.
    var scrolls: Bool
    var edges: Edges
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) { cue(edges.above, from: .top) }.overlay(alignment: .bottom) {
            cue(edges.below, from: .bottom)
        }
    }

    private func cue(_ more: CGFloat, from edge: UnitPoint) -> some View {
        LinearGradient(
            colors: [theme.cue, theme.cue.opacity(0)], startPoint: edge, endPoint: edge == .top ? .bottom : .top
        )
        .frame(height: Cues.height).opacity(scrolls ? more / Cues.height : 0).allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Only for the first check: later ones keep the list on screen.
private struct Placeholder: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var isDim = false
    /// What a row has left for its text, next to the face.
    private var room: CGFloat { PanelView.width - 66.pt }

    var body: some View {
        VStack(spacing: 8.pt) {
            ForEach([(0.78, 0.46), (0.62, 0.52), (0.84, 0.40), (0.56, 0.48), (0.70, 0.44)], id: \.0) { wide, short in
                HStack(alignment: .top, spacing: 10.pt) {
                    Circle().frame(width: 24.pt, height: 24.pt)
                    VStack(alignment: .leading, spacing: 8.pt) {
                        Capsule().frame(width: room * wide, height: 10.pt)
                        Capsule().frame(width: room * short, height: 8.pt)
                    }
                    .padding(.top, 4.pt)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10.pt).padding(.vertical, 8.pt)
            }
        }
        .foregroundStyle(theme.bone).padding(.vertical, 8.pt).opacity(isDim ? 0.5 : 1)
        .onAppear { if !isStill { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { isDim = true } } }
        .accessibilityElement().accessibilityLabel("Loading")
    }
}

/// The refresh arrow. It turns while a check runs, and always finishes the turn.
private struct Spinner: View {
    var isOn: Bool
    var size: CGFloat = 16
    var weight = Icon.Weight.regular
    @Environment(\.accessibilityReduceMotion) private var isStill
    @State private var turns = 0.0

    var body: some View {
        Icon(kind: .refresh, size: size, weight: weight).rotationEffect(.degrees(turns * 360))
            .task(id: isOn) {
                // A canceled sleep ends the loop, and the turn that has begun still finishes.
                while isOn, !isStill, !Motion.isReduced, !Task.isCancelled {
                    withAnimation(.linear(duration: 0.7)) { turns += 1 }
                    try? await Task.sleep(for: .milliseconds(700))
                }
            }
    }
}
