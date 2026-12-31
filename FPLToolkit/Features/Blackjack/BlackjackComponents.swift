import SwiftUI

/// The four players of a hand before the season starts.
struct BlackjackPickLines: View {
    let picks: [Blackjack.Pick]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(picks) { pick in
                HStack(alignment: .firstTextBaseline, spacing: ToolkitSpace.sm) {
                    Text(pick.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ToolkitColor.primaryText)
                    Text(pick.team)
                        .font(.caption)
                        .foregroundStyle(ToolkitColor.secondaryText)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
