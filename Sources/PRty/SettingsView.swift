import PRtyCore
import SwiftUI

struct SettingsPage: View {
    var model: AppModel
    var maxHeight: CGFloat
    @Environment(\.theme) private var theme
    @State private var contentHeight: CGFloat
    @State private var edges = Edges()
    @FocusState private var isWriting: Bool
    /// The header and the footer.
    private static var frame: CGFloat { 50.pt + 40.pt + 1 }

    init(model: AppModel, maxHeight: CGFloat) {
        (self.model, self.maxHeight) = (model, maxHeight)
        // It goes on from the height of the list.
        _contentHeight = State(initialValue: max(0, model.height - SettingsPage.frame))
    }

    var body: some View {
        HStack {
            Button {
                model.turn(to: .list)
            } label: {
                HStack(spacing: 5.pt) {
                    Icon(kind: .back, size: 15, weight: .large)
                    Text("Settings")
                }
                .font(.system(size: 14.pt, weight: .bold)).padding(.leading, 5.pt).padding(.trailing, 9.pt).frame(
                    height: 32.pt)
            }
            .look(QuietStyle.icon).accessibilityLabel("Settings, back to the list")
            Spacer()
            Keys("esc")
            Text("back").font(.system(size: 12.pt)).foregroundStyle(theme.muted)
            if model.isPinned { CloseButton(model: model) }
        }
        .padding(.leading, 8.pt).padding(.trailing, model.isPinned ? 8.pt : 16.pt).frame(height: 50.pt)
        .modifier(Handle(model: model))

        // As tall as it is, until the screen ends.
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 0) { groups }.onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: { new in
                    withAnimation(model.motion?.animation) { contentHeight = new }
                }
                .modifier(FindsEdges(edges: $edges)).modifier(
                    Arrives(x: 8, animation: model.motion == nil ? nil : Motion.glide(0.18)))
            }
            .scrollBounceBehavior(.basedOnSize).frame(height: min(contentHeight, maxHeight - SettingsPage.frame))
            .modifier(Cues(scrolls: contentHeight > maxHeight - SettingsPage.frame + 1, edges: edges))
            .onChange(of: model.isAtFeedback, initial: true) { _, isAt in
                guard isAt else { return }
                scroll.scrollTo("feedback", anchor: .top)
                // The field takes the keys once it is in the window.
                DispatchQueue.main.async { isWriting = true }
            }
            .onChange(of: isWriting) { _, writes in model.isAtFeedback = writes }
            .onChange(of: model.showsKeyList) { _, shows in
                // They open below the edge, so go there once they have their place.
                if shows {
                    DispatchQueue.main.async {
                        withAnimation(model.motion?.animation) { scroll.scrollTo("keys", anchor: .top) }
                    }
                }
            }
        }

        HStack {
            Brand()
            Spacer()
            QuitButton()
        }
        .font(.system(size: 12.pt)).padding(.horizontal, 16.pt).frame(height: 40.pt).padding(.top, 1)
        .overlay(alignment: .top) { theme.line.frame(height: 1) }
    }

    @ViewBuilder private var groups: some View {
        @Bindable var model = model
        group("Feedback") { feedback.padding(.horizontal, 16.pt).padding(.vertical, 9.pt) }.id("feedback")
        group("General") {
            Toggle(isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) })) {
                name(
                    "Open at login", model.loginNeedsApproval ? "Allow it in System Settings, under Login Items." : nil)
            }
            .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
            shortcut.padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
            HStack(spacing: 16.pt) {
                name("Theme", model.theme == .system ? "Light or dark, and high contrast, like your Mac." : nil).frame(
                    maxWidth: .infinity, alignment: .leading)
                choice("Theme", model.theme.name) {
                    Picker("Theme", selection: $model.theme) {
                        Text(ThemeChoice.system.name).tag(ThemeChoice.system)
                        Divider()
                        ForEach(ThemeChoice.themes, id: \.self) { Text($0.name) }
                    }.pickerStyle(.inline).labelsHidden()
                }
            }
            .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
            HStack(spacing: 16.pt) {
                name("Text size", "The window grows with it.").frame(maxWidth: .infinity, alignment: .leading)
                choice("Text size", model.textSize.name) {
                    Picker("Text size", selection: $model.textSize) {
                        ForEach(TextSize.allCases, id: \.self) { Text($0.name) }
                    }.pickerStyle(.inline).labelsHidden()
                }
            }
            .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
            HStack(spacing: 16.pt) {
                name("Check GitHub every", "Slower while GitHub’s limit runs low.").frame(
                    maxWidth: .infinity, alignment: .leading)
                choice("Check GitHub every", model.interval.name) {
                    Picker("Check GitHub every", selection: $model.interval) {
                        ForEach(Interval.allCases, id: \.self) { Text($0.name) }
                    }.pickerStyle(.inline).labelsHidden()
                }
            }
            .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
            HStack(spacing: 16.pt) {
                name("Snooze for", "Then the PR comes back, with a dot if it waits on you.").frame(
                    maxWidth: .infinity, alignment: .leading)
                choice("Snooze for", model.nap.name) {
                    Picker("Snooze for", selection: $model.nap) { ForEach(Nap.allCases, id: \.self) { Text($0.name) } }
                        .pickerStyle(.inline).labelsHidden()
                }
            }
            .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
            HStack(spacing: 16.pt) {
                name("Show merged PRs for", "Your own, at the bottom of Mine.").frame(
                    maxWidth: .infinity, alignment: .leading)
                choice("Show merged PRs for", model.mergedFor.name) {
                    Picker("Show merged PRs for", selection: $model.mergedFor) {
                        ForEach(MergedFor.allCases, id: \.self) { Text($0.name) }
                    }.pickerStyle(.inline).labelsHidden()
                }
            }
            .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
            HStack(spacing: 16.pt) {
                name("GitHub", account).frame(maxWidth: .infinity, alignment: .leading)
                if model.isSignedOut { Button("Sign in to GitHub") { model.turn(to: .list) }.look(PushStyle()) }
            }
            .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
        }
        // All of it is about the notch. Without one the menu bar shows the count, and the choices stay for a screen that has one.
        // VoiceOver says what arrives, so then there is something to turn off without a notch too.
        if model.hasNotch || model.hasVoiceOver {
            group("Indicator") { indicator }
        }
        group("Chat") {
            HStack(spacing: 16.pt) {
                name("Chat command", "Gets the link of the PR, and the number of its stack.").frame(
                    maxWidth: .infinity, alignment: .leading)
                field("Chat command", text: $model.chatCommand, hint: ChatCommand.standard).frame(width: 132.pt)
            }
            .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
            terminal
            checkouts
        }
        keys.id("keys")
    }

    /// Every key of the list, folded: `?` shows them there too.
    private var keys: some View {
        VStack(spacing: 0) {
            Button {
                model.toggleKeyList()
            } label: {
                HStack(spacing: 6.pt) {
                    Mark(kind: .caret).fill().frame(width: 10.pt, height: 10.pt).rotationEffect(
                        .degrees(model.showsKeyList ? 90 : 0))
                    Text("Keyboard shortcuts").font(.system(size: 12.pt, weight: .bold))
                    Spacer()
                }
                .foregroundStyle(theme.muted).padding(.horizontal, 10.pt).frame(height: 32.pt)
            }
            .look(QuietStyle(radius: 8.pt, reach: Reach(y: 4.pt), givesWay: false)).padding(.horizontal, 6.pt)
            .accessibilityValue(model.showsKeyList ? "Open" : "Closed").accessibilityAddTraits(.isHeader)
            if model.showsKeyList {
                Grid(horizontalSpacing: 28.pt, verticalSpacing: 4.pt) {
                    GridRow {
                        pair("Move", "↑", "↓", "J", "K")
                        pair("Refresh", "⌘ R")
                    }
                    GridRow {
                        pair("Open on GitHub", "↵")
                        pair("Settings", "⌘ ,")
                    }
                    GridRow {
                        pair("Open the stack", "⇧ ↵")
                        pair("Copy the link", "⌘ C")
                    }
                    GridRow {
                        pair("Chat", "⌘ ↵")
                        pair("Snooze", "⌘ ⌫")
                    }
                    GridRow {
                        pair("Clear the news", "⌫")
                        pair("Reviewed, merged", "Space")
                    }
                    GridRow {
                        pair("Reviews", "⌘ 1")
                        pair("Mine", "⌘ 2")
                    }
                    GridRow {
                        pair("Fold, unfold", "Space", "←", "→")
                        pair("Show shortcuts", "?")
                    }
                    GridRow {
                        pair("Open the menu", "⌘ .")
                        pair("Pin, unpin", "⌘ P")
                    }
                    GridRow {
                        pair("Select", "⇧ ↑", "⇧ ↓")
                        pair("Select, unselect", "⌘ →", "⌘ ←")
                    }
                    GridRow {
                        if !model.isPinned { pair("Close", "esc", "⌘ W") }
                        pair("Undo", "⌘ Z")
                        if model.isPinned { pair("Feedback", "⇧ ⌘ F") }
                    }
                    if !model.isPinned { GridRow { pair("Feedback", "⇧ ⌘ F") } }
                }
                .padding(.init(top: 2.pt, leading: 16.pt, bottom: 6.pt, trailing: 16.pt)).transition(Soft.row)
            }
        }
        .padding(.vertical, 4.pt).overlay(alignment: .top) { theme.line.frame(height: 1) }
    }

    /// PRty only reads from GitHub, so you send the issue yourself, in the browser.
    private var feedback: some View {
        @Bindable var model = model
        let isTooLong = model.feedbackURL == nil && !model.feedback.allSatisfy(\.isWhitespace)
        return VStack(alignment: .leading, spacing: 8.pt) {
            name(
                "Report a problem or an idea",
                "Opens a new issue on GitHub, filled in. You check it and send it there. Others can read it, so report a security problem on the Security tab instead."
            )
            TextField(
                "Feedback", text: $model.feedback,
                prompt: Text(verbatim: ""), axis: .vertical
            ).textFieldStyle(.plain).labelsHidden().accessibilityLabel("Feedback")
                .modifier(Hint(text: "What happened, or what is missing?", isShown: model.feedback.isEmpty))
                .focused($isWriting).onSubmit { model.sendFeedback() }
                .lineLimit(2...8).font(.system(size: 12.pt)).padding(.horizontal, 9.pt).padding(.vertical, 7.pt)
                .background(theme.button, in: .rect(cornerRadius: 7.pt)).overlay {
                    RoundedRectangle(cornerRadius: 7.pt).strokeBorder(theme.keyLine, lineWidth: 1.5)
                }
            HStack(spacing: 16.pt) {
                Text(isTooLong ? "Too long to pass on. Shorten it, or add the rest on GitHub." : "").font(
                    .system(size: 11.pt)
                ).foregroundStyle(theme.bad)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    model.sendFeedback()
                } label: {
                    HStack(spacing: 6.pt) {
                        Text("Continue on GitHub")
                        Keys(["↵"], isSmall: true, isStrong: true)
                    }
                }
                .look(PushStyle(end: 8.pt)).disabled(model.feedbackURL == nil)
            }
        }
    }

    @ViewBuilder private var indicator: some View {
        @Bindable var model = model
        if model.hasNotch {
            Toggle(isOn: $model.atNotch) {
                name("Show the count at the notch", "When off, an icon in the menu bar shows it.")
            }
            .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
        }
        Toggle(isOn: $model.glows) {
            name(
                model.hasVoiceOver && !model.usesNotch
                    ? "Say when something new arrives" : "Glow when something new arrives",
                model.atNotch || model.hasVoiceOver
                    ? "For review requests, comments, mentions, and news on your own PRs. Never for commits."
                    : "Needs the count at the notch.")
        }
        .disabled(!model.atNotch && !model.hasVoiceOver).padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
        if model.usesNotch {
            HStack(spacing: 16.pt) {
                name("See the glow", "Lights up the notch for 7 seconds.").frame(
                    maxWidth: .infinity, alignment: .leading)
                Button("Show the glow") { model.tryGlow() }.look(PushStyle())
            }
            .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
        }
    }

    @ViewBuilder private var terminal: some View {
        @Bindable var model = model
        let standard = Terminal.standard.map(Terminal.name)
        let (button, text) =
            switch model.terminal {
            case .automatic:
                (
                    "Automatic",
                    standard.map { "Your Mac opens scripts with \($0)." } ?? "No terminal was found on this Mac."
                )
            case .app(let app): (Terminal.name(app), "Every chat opens here.")
            case .own: ("My command", "Write {chat} where the chat goes, or it goes at the end.")
            }
        VStack(spacing: 8.pt) {
            HStack(spacing: 16.pt) {
                name("Terminal", text).frame(maxWidth: .infinity, alignment: .leading)
                choice("Terminal", button) {
                    let use = Binding {
                        model.terminal
                    } set: {
                        model.use($0)
                    }
                    Toggle(isOn: checks(.automatic, use)) { Text(standard.map { "Automatic (\($0))" } ?? "Automatic") }
                    Section {
                        var apps = Terminal.installed
                        let _ = { if case .app(let app) = model.terminal, !apps.contains(app) { apps.append(app) } }()
                        ForEach(apps, id: \.self) { app in Toggle(Terminal.name(app), isOn: checks(.app(app), use)) }
                    }
                    Section {
                        Button("Choose an app…") { model.chooseTerminal() }
                        Toggle("Use my own command", isOn: checks(.own, use))
                    }
                }
            }
            if model.terminal == .own {
                field("Terminal command", text: $model.ownTerminal, hint: "wezterm start -- {chat}")
            }
        }
        .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
    }

    /// The folder and the command of chats about each repository.
    private var checkouts: some View {
        VStack(alignment: .leading, spacing: 8.pt) {
            HStack(spacing: 16.pt) {
                name(
                    "Checkouts",
                    "A chat starts in the folder of its repository. The first chat about one asks where it is. Each can have its own command."
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Add…") { model.addCheckout() }.look(PushStyle())
            }
            let repos = model.checkouts
            if !repos.isEmpty {
                VStack(spacing: 0) {
                    ForEach(repos, id: \.self) { repo in
                        let folder = model.folders[repo]
                        let place =
                            folder.map { ($0 as NSString).abbreviatingWithTildeInPath }
                            ?? "The next chat asks where it is."
                        let spoken = Spoken.name(repo, among: repos)
                        HStack(spacing: 8.pt) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(repo).font(.system(size: 12.pt, weight: .semibold)).fixedSize(
                                    horizontal: false, vertical: true)
                                Text(place).font(.system(size: 11.pt)).foregroundStyle(theme.muted)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).help(folder ?? place)
                            .accessibilityElement(children: .ignore).accessibilityLabel("\(spoken). \(place)")
                            .accessibilityAddTraits(.isStaticText)
                            field(
                                "Chat command for \(spoken)",
                                text: Binding(
                                    get: { model.commands[repo] ?? "" }, set: { model.setCommand($0, for: repo) }),
                                hint: ChatCommand(model.chatCommand).text
                            )
                            // A long command does not fit, so the pointer shows it whole.
                            .help(model.command(for: repo).text)
                            .accessibilityHint("Leave it empty to use the general chat command.")
                            .frame(width: 132.pt)
                            Button {
                                model.removeCheckout(repo)
                            } label: {
                                Icon(kind: .cross, size: 12).frame(width: 24.pt, height: 24.pt)
                            }
                            .look(QuietStyle.icon).help("Remove the folder and the command. The next chat asks again.")
                            .accessibilityLabel("Remove \(spoken)")
                        }
                        .padding(.leading, 10.pt).padding(.trailing, 4.pt).padding(.vertical, 5.pt)
                        .overlay(alignment: .top) {
                            if repo != repos.first { theme.rail.frame(height: 1) }
                        }
                    }
                }
                .background(theme.button, in: .rect(cornerRadius: 7.pt))
            }
        }
        .padding(.horizontal, 16.pt).padding(.vertical, 9.pt)
    }

    /// A check mark in a menu.
    private func checks(_ choice: TerminalChoice, _ chosen: Binding<TerminalChoice>) -> Binding<Bool> {
        Binding {
            chosen.wrappedValue == choice
        } set: {
            if $0 { chosen.wrappedValue = choice }
        }
    }

    private func choice(_ title: String, _ value: String, @ViewBuilder _ items: () -> some View) -> some View {
        Menu(content: items) {
            HStack(spacing: 6.pt) {
                Text(value)
                Icon(kind: .choose, size: 11)
            }
        }
        .menuStyle(.button).menuIndicator(.hidden).look(PushStyle(end: 8.pt)).fixedSize().accessibilityLabel(
            "\(title), \(value)")
    }

    private func field(_ title: String, text: Binding<String>, hint: String) -> some View {
        TextField(title, text: text, prompt: Text(verbatim: "")).textFieldStyle(.plain)
            .labelsHidden().autocorrectionDisabled().accessibilityLabel(title)
            .modifier(Hint(text: hint, isShown: text.wrappedValue.isEmpty))
            .font(.system(size: 12.pt, design: .monospaced)).padding(.horizontal, 9.pt).frame(height: 28.pt)
            .background(theme.button, in: .rect(cornerRadius: 7.pt)).overlay {
                RoundedRectangle(cornerRadius: 7.pt).strokeBorder(theme.keyLine, lineWidth: 1.5)
            }
    }

    private var account: String {
        if model.trouble == .noCLI { return "GitHub CLI is missing, so the list has stopped." }
        if model.isSignedOut { return "GitHub CLI is signed out, so the list has stopped." }
        return "\(model.login ?? "Signing in"), through GitHub CLI. Checks every \(model.interval.name)."
    }

    @ViewBuilder private var shortcut: some View {
        HStack(spacing: 10.pt) {
            switch model.recording {
            case .off:
                name(
                    "Open the list",
                    model.hasVoiceOver && model.shortcut.isForVoiceOver
                        ? "VoiceOver uses **⌃⌥** itself, so these keys do nothing while it is on."
                        : "Works in any app."
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore).accessibilityLabel(model.spokenShortcut)
                .accessibilityAddTraits(.isStaticText)
                Keys(model.shortcut.keys)
                Button("Change shortcut") { model.startRecording() }.look(PushStyle())
            case .waiting:
                name("Open the list", "Press the new keys, or **esc** to cancel.").frame(
                    maxWidth: .infinity, alignment: .leading)
                Text("Waiting for keys…").font(.system(size: 12.pt, weight: .semibold)).padding(.horizontal, 10.pt)
                    .frame(
                        height: 28.pt
                    )
                    .background(theme.button, in: .rect(cornerRadius: 7.pt)).overlay {
                        RoundedRectangle(cornerRadius: 7.pt).strokeBorder(theme.ink, lineWidth: 2)
                    }
            case .refused(let why):
                name("Open the list", why).frame(maxWidth: .infinity, alignment: .leading)
                Button("Try again") { model.startRecording() }.look(PushStyle())
                Button("Cancel") { model.stopRecording() }.look(PushStyle())
            }
        }
    }

    private func name(_ title: String, _ text: String?) -> some View {
        VStack(alignment: .leading, spacing: 2.pt) {
            Text(title).fontWeight(.semibold)
            if let text {
                Text(LocalizedStringKey(text)).font(.system(size: 12.pt)).foregroundStyle(theme.muted).fixedSize(
                    horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func pair(_ word: String, _ keys: String...) -> some View {
        HStack(spacing: 8.pt) {
            Text(word).font(.system(size: 12.pt)).lineLimit(1).fixedSize()
            Spacer(minLength: 0)
            Keys(keys)
        }.frame(height: 24.pt)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(word). \(Spoken.keys(keys))")
            .accessibilityAddTraits(.isStaticText)
    }

    private func group(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 12.pt, weight: .bold)).foregroundStyle(theme.muted).padding(
                .horizontal, 16.pt
            )
            .padding(.bottom, 2.pt)
            .accessibilityAddTraits(.isHeader)
            content()
        }
        .toggleStyle(SwitchStyle())
        .padding(.top, 10.pt).padding(.bottom, 6.pt).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { theme.line.frame(height: 1) }
    }
}

/// What an empty field says. macOS draws the prompt of a field in its own gray, whatever color it is given.
private struct Hint: ViewModifier {
    var text: String
    var isShown: Bool
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.accessibilityHint(text).overlay(alignment: .topLeading) {
            if isShown {
                Text(verbatim: text).foregroundStyle(theme.hint).lineLimit(1).allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
