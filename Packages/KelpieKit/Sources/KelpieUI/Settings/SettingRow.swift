import AppKit
import KelpieCore
import SwiftUI

struct SettingRow: View {
    let model: SettingsModel
    let setting: SettingDescriptor
    @State private var isHovering = false

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) {
                if setting.kind != .secret {
                    Button("Reset", systemImage: "arrow.uturn.backward") { model.revert(setting.key) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .hoverHighlight()
                        .help(setting.section == .terminal && setting.fallback == nil ? "Use the Ghostty value" : "Use the default value")
                        .opacity(isChanged && isHovering ? 1 : 0)
                        .disabled(!isChanged)
                }
                SettingControl(model: model, setting: setting)
            }
        } label: {
            HStack(spacing: 6) {
                Text(setting.title)
                if isChanged {
                    Circle().fill(.tint).frame(width: 6, height: 6).accessibilityLabel("Changed")
                }
            }
            if setting.kind == .secret {
                SecretCaption(model: model, setting: setting)
            } else if let caption {
                Text(caption).foregroundStyle(failure == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
            }
        }
        .onHover { isHovering = $0 }
    }

    private var isChanged: Bool {
        model.values.effective(setting.key) != nil
    }

    private var failure: String? {
        model.failures[setting.key]
    }

    private var caption: String? {
        if let failure { return failure }
        if !isChanged, model.inherited(setting.key).isFromGhosttyConfig { return "Set in your Ghostty config." }
        return setting.note
    }
}

struct SettingControl: View {
    let model: SettingsModel
    let setting: SettingDescriptor

    var body: some View {
        switch setting.kind {
        case .toggle:
            Toggle(setting.title, isOn: Binding(get: { shown == .bool(true) }, set: { model.edit(setting.key, to: String($0)) }))
                .labelsHidden()
                .toggleStyle(.switch)
        case let .number(range, step, unit):
            HStack(spacing: 4) {
                DraftField(model: model, key: setting.key, width: 56)
                    .multilineTextAlignment(.trailing)
                Text(unit).foregroundStyle(.secondary)
                Stepper(setting.title, onIncrement: { nudge(by: step, in: range) }, onDecrement: { nudge(by: -step, in: range) })
                    .labelsHidden()
            }
        case let .choice(choices):
            picker(choices)
        case let .theme(slot):
            picker(model.themes.choices(for: slot))
        case .fontFamily:
            FontFamilyPicker(model: model, key: setting.key, unset: setting.defaultTitle ?? "Ghostty")
        case .text, .host:
            DraftField(model: model, key: setting.key, width: SecretField.width)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.leading)
        case .secret:
            SecretField(model: model)
        }
    }

    private var shown: SettingValue? {
        model.shown(setting.key)
    }

    private func picker(_ choices: [SettingChoice]) -> some View {
        Picker(setting.title, selection: Binding(get: { shown?.text ?? "" }, set: choose)) {
            if model.inherited(setting.key).value == nil {
                Text("Ghostty").tag("")
                Divider()
            }
            ForEach(choices, id: \.value) { Text($0.title).tag($0.value) }
        }
        .labelsHidden()
        .fixedSize()
    }

    private func choose(_ value: String) {
        if value.isEmpty {
            model.revert(setting.key)
        } else {
            model.edit(setting.key, to: value)
        }
    }

    private func nudge(by delta: Double, in range: ClosedRange<Double>) {
        let current = if case let .number(number) = shown { number } else { range.lowerBound }
        model.edit(setting.key, to: SettingValue.number(min(max(current + delta, range.lowerBound), range.upperBound)).text)
    }
}

/// Commits once typing pauses, on Return and when the field loses the keys. Only the last two empty it to the
/// Ghostty value or spring a refused value back, so neither happens under the user's typing.
struct DraftField: View {
    static let pause = Duration.milliseconds(500)

    let model: SettingsModel
    let key: SettingKey
    let width: CGFloat
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(key.rawValue, text: $draft, prompt: Text(BuiltInSettings.descriptor(key)?.defaultTitle ?? "Ghostty"))
            .labelsHidden()
            .frame(width: width)
            .focused($isFocused)
            .onSubmit(finish)
            .onAppear { draft = shownText }
            .onChange(of: shownText) { draft = shownText }
            .onChange(of: isFocused) { if !isFocused { finish() } }
            .task(id: draft) {
                guard !draft.isEmpty, draft != shownText else { return }
                try? await Task.sleep(for: Self.pause)
                if !Task.isCancelled { model.edit(key, to: draft) }
            }
    }

    private var shownText: String {
        model.shown(key)?.text ?? ""
    }

    private func finish() {
        let change: Task<Void, Never>? = if draft.isEmpty {
            model.revert(key)
        } else if draft != shownText {
            model.edit(key, to: draft)
        } else {
            nil
        }
        Task {
            await change?.value
            draft = shownText
        }
    }
}

struct FontFamilyPicker: View {
    let model: SettingsModel
    let key: SettingKey
    let unset: String

    var body: some View {
        Picker("Font family", selection: Binding(get: { saved ?? "" }, set: choose)) {
            Text(unset).tag("")
            Divider()
            ForEach(families, id: \.self) { Text($0).tag($0) }
        }
        .labelsHidden()
        .fixedSize()
    }

    private var saved: String? {
        model.values.effective(key)?.text
    }

    private var families: [String] {
        guard let saved, !Self.installed.contains(saved) else { return Self.installed }
        return [saved] + Self.installed
    }

    private func choose(_ family: String) {
        if family.isEmpty {
            model.revert(key)
        } else {
            model.edit(key, to: family)
        }
    }

    private static let installed: [String] = Set(
        (NSFontManager.shared.availableFontNames(with: .fixedPitchFontMask) ?? []).compactMap { NSFont(name: $0, size: 12)?.familyName },
    ).sorted()
}
