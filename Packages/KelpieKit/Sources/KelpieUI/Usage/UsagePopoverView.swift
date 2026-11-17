import KelpieCore
import SwiftUI

struct UsagePopoverView: View {
    struct Actions {
        let refresh: @MainActor @Sendable () -> Void
        let select: @MainActor @Sendable (UsageTab) -> Void
    }

    let tasks: ClaudeUsageTasks
    let actions: Actions

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 14) {
                header
                Picker("Show", selection: Binding(get: { tasks.tab }, set: actions.select)) {
                    ForEach(UsageTab.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                content(now: context.date)
                if let error = tasks.refresh.error {
                    Label(error.description, systemImage: error.isLogin ? "person.crop.circle.badge.exclamationmark" : "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                footer(now: context.date)
            }
            .padding(16)
            .frame(width: 340)
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        switch tasks.tab {
        case .now:
            if let usage = tasks.usage {
                UsageNowTab(usage: usage, now: now)
            } else {
                ContentUnavailableView(
                    "No Usage Yet",
                    systemImage: "gauge.with.dots.needle.33percent",
                    description: Text("It shows once Kelpie reads it from Claude."),
                )
            }
        case .history:
            UsageHistoryTab(usage: tasks.usage, history: tasks.history, now: now)
        case .activity:
            UsageActivityTab(activity: tasks.activity, isReading: tasks.isReadingActivity)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Claude Usage")
                .font(.headline)
            Spacer()
            if let plan = tasks.usage?.plan?.title {
                Text(plan)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
            }
        }
    }

    private func footer(now: Date) -> some View {
        HStack {
            Text(tasks.refresh.updatedAt.map { "Updated \($0.formatted(.relative(presentation: .named, unitsStyle: .wide)))" } ?? "Not updated yet")
                .font(.caption)
                .foregroundStyle(.secondary)
                .id(now)
            Spacer()
            if tasks.isAsking {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button(action: actions.refresh) {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Refresh Claude usage")
            }
        }
        .frame(height: 16)
    }
}
