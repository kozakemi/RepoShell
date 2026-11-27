import SwiftUI

struct CommitHistoryLabel<References: View>: View {
    let row: CommitGraph.Row
    let minimumHeight: CGFloat
    @ViewBuilder var references: () -> References

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(row.commit.summary)
                .font(.body)
                .lineLimit(2)
                .truncationMode(.tail)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(row.commit.author) · \(Self.when(row.commit.date))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(String(row.commit.id.prefix(7)))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
                    .fixedSize()
            }
            references()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 7)
        .padding(.leading, showsGraph ? CommitGraphMark.drawingWidth(columnCount: row.columnCount) + 8 : 0)
        .frame(minHeight: minimumHeight, alignment: .leading)
        .background(alignment: .leading) {
            if showsGraph {
                GeometryReader { geometry in
                    CommitGraphMark(row: row).frame(height: geometry.size.height)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// One lane is a straight line of dots with nothing to read, so linear history drops the graph.
    private var showsGraph: Bool { row.columnCount > 1 }

    /// Recent commits read as "3 hr. ago"; older ones keep a calendar date.
    static func when(_ date: Date, now: Date = .now) -> String {
        if abs(now.timeIntervalSince(date)) < 7 * 24 * 3600 {
            return date.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated))
        }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}
