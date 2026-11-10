import Charts
import KelpieCore
import SwiftUI

struct UsageActivityTab: View {
    let activity: ClaudeActivity?
    let isReading: Bool

    var body: some View {
        if let activity, activity.total > 0 || activity.cells.contains(where: { $0.tokens > 0 }) {
            VStack(alignment: .leading, spacing: 18) {
                UsageChartSection(title: "Projects", caption: "\(UsageText.tokens(activity.total)) tokens this week") {
                    ProjectList(projects: activity.projects, total: activity.total)
                }
                UsageChartSection(title: "Models", caption: "This week") {
                    ModelChart(shares: activity.models, total: activity.total)
                }
                UsageChartSection(title: "When", caption: "Last 4 weeks, by hour") {
                    HourChart(cells: activity.cells)
                }
            }
        } else if isReading || activity == nil {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, minHeight: 80)
        } else {
            Text("No Claude Code replies in the last 4 weeks.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 80)
        }
    }
}

private func share(_ tokens: Int, of total: Int) -> String {
    guard total > 0 else { return "" }
    return (Double(tokens) / Double(total)).formatted(.percent.precision(.fractionLength(0)))
}

private struct ProjectList: View {
    let projects: [ClaudeActivity.Project]
    let total: Int

    @State private var expanded: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(projects) { project in
                ProjectRow(project: project, total: total, isExpanded: Binding(
                    get: { expanded.contains(project.name) },
                    set: { isOn in
                        if isOn { expanded.insert(project.name) } else { expanded.remove(project.name) }
                    },
                ))
            }
        }
    }
}

private struct ProjectRow: View {
    let project: ClaudeActivity.Project
    let total: Int
    @Binding var isExpanded: Bool

    private var fraction: Double {
        total > 0 ? Double(project.tokens) / Double(total) : 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                isExpanded.toggle()
            } label: {
                header
            }
            .buttonStyle(.plain)
            .disabled(project.branches.isEmpty)
            if isExpanded {
                ForEach(project.branches) { branch in
                    BranchRow(branch: branch, projectTokens: project.tokens)
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .opacity(project.branches.isEmpty ? 0 : 1)
                Text(project.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(project.name)
                Spacer(minLength: 8)
                Text(share(project.tokens, of: total))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .font(.callout)
            GeometryReader { proxy in
                Capsule()
                    .fill(Color.accentColor.gradient)
                    .frame(width: max(proxy.size.width * fraction, 3))
            }
            .frame(height: 4)
        }
        .contentShape(Rectangle())
    }
}

private struct BranchRow: View {
    let branch: ClaudeActivity.Share
    let projectTokens: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "arrow.triangle.branch")
                .imageScale(.small)
                .foregroundStyle(.tertiary)
            Text(branch.name)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(branch.name)
            Spacer(minLength: 8)
            Text(share(branch.tokens, of: projectTokens))
                .monospacedDigit()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.leading, 16)
    }
}

private struct ModelChart: View {
    let shares: [ClaudeActivity.Share]
    let total: Int

    private static let palette: [Color] = [.accentColor, .purple, .teal, .orange, .gray]

    private func color(_ index: Int) -> Color {
        Self.palette[index % Self.palette.count]
    }

    var body: some View {
        HStack(spacing: 16) {
            Chart(Array(shares.enumerated()), id: \.element.name) { index, item in
                SectorMark(angle: .value("Tokens", item.tokens), innerRadius: .ratio(0.62), angularInset: 1.5)
                    .cornerRadius(2)
                    .foregroundStyle(color(index))
            }
            .frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(shares.enumerated()), id: \.element.name) { index, item in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(color(index))
                            .frame(width: 7, height: 7)
                        Text(item.name)
                            .font(.caption)
                        Spacer()
                        Text(share(item.tokens, of: total))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

/// Darker cells are the hours with more tokens. The square root keeps a quiet hour visible next to a busy one.
private struct HourChart: View {
    let cells: [ClaudeActivity.Cell]

    private static let labelWidth: CGFloat = 30
    private static let gap: CGFloat = 2

    private var days: [String] {
        let calendar = Calendar.current
        let symbols = calendar.shortWeekdaySymbols
        return (0 ..< 7).map { symbols[($0 + calendar.firstWeekday - 1) % 7] }
    }

    private var grid: [[Int]] {
        var grid = Array(repeating: Array(repeating: 0, count: 24), count: 7)
        for cell in cells where grid.indices.contains(cell.day) && grid[cell.day].indices.contains(cell.hour) {
            grid[cell.day][cell.hour] = cell.tokens
        }
        return grid
    }

    private func fill(_ tokens: Int, busiest: Int) -> Color {
        guard tokens > 0, busiest > 0 else { return Color.secondary.opacity(0.08) }
        return Color.accentColor.opacity(0.2 + 0.8 * (Double(tokens) / Double(busiest)).squareRoot())
    }

    var body: some View {
        let grid = grid
        let busiest = grid.joined().max() ?? 0
        VStack(alignment: .leading, spacing: Self.gap) {
            ForEach(days.indices, id: \.self) { day in
                HStack(spacing: 0) {
                    Text(days[day])
                        .frame(width: Self.labelWidth, alignment: .leading)
                    HStack(spacing: Self.gap) {
                        ForEach(0 ..< 24, id: \.self) { hour in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(fill(grid[day][hour], busiest: busiest))
                                .frame(height: 11)
                        }
                    }
                }
            }
            HStack(spacing: 0) {
                Color.clear.frame(width: Self.labelWidth, height: 1)
                HStack(spacing: Self.gap) {
                    ForEach(0 ..< 24, id: \.self) { hour in
                        Text(hour % 6 == 0 ? String(hour) : "")
                            .fixedSize()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.top, 2)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Claude use by weekday and hour")
    }
}
