import KelpieCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: SettingsModel

    var body: some View {
        NavigationSplitView {
            List(sections, id: \.self, selection: selection) { section in
                Label(section.title, systemImage: section.symbol)
                    .badge(matchCount(in: section))
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            if let results = model.results {
                ResultsPage(model: model, results: results, query: model.query)
            } else if model.section == .extensions {
                ExtensionsPage(model: model)
            } else {
                SectionPage(model: model, section: model.section)
            }
        }
        .searchable(text: $model.query, placement: .sidebar, prompt: "Search")
    }

    private var sections: [SettingSection] {
        model.results?.map(\.section) ?? SettingSection.allCases
    }

    private var selection: Binding<SettingSection?> {
        Binding(
            get: { model.results == nil ? model.section : nil },
            set: { section in
                if let section { model.show(section) }
            },
        )
    }

    private func matchCount(in section: SettingSection) -> Int {
        model.results?.first { $0.section == section }?.settings.count ?? 0
    }
}

struct SectionPage: View {
    let model: SettingsModel
    let section: SettingSection

    var body: some View {
        Form {
            ForEach(groups, id: \.name) { group in
                Section(group.name) {
                    ForEach(group.settings, id: \.key) { SettingRow(model: model, setting: $0) }
                    if section == .editor, group.name == "Colors" { ThemeImportRows(model: model) }
                }
            }
            if section == .orchestrator { WorkflowsSection(model: model) }
        }
        .formStyle(.grouped)
        .navigationTitle(section.title)
    }

    private var groups: [(name: String, settings: [SettingDescriptor])] {
        BuiltInSettings.all.filter { $0.section == section }.reduce(into: []) { groups, setting in
            if groups.last?.name == setting.group {
                groups[groups.count - 1].settings.append(setting)
            } else {
                groups.append((setting.group, [setting]))
            }
        }
    }
}

struct ResultsPage: View {
    let model: SettingsModel
    let results: [SectionMatches]
    let query: String

    var body: some View {
        if results.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            Form {
                ForEach(results, id: \.section) { matches in
                    Section(matches.section.title) {
                        ForEach(matches.settings, id: \.key) { SettingRow(model: model, setting: $0) }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Search")
        }
    }
}
