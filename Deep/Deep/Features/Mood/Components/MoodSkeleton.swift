import SwiftUI

/// Never a spinner or a shimmer sweep: the whole subtree breathes as one
/// (`PlaylistSkeleton`'s recipe).
struct MoodSkeleton: View {
  var body: some View {
    VStack(alignment: .leading, spacing: .rhythm) {
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 8) {
          SkeletonTextLine(width: 48)
          SkeletonTextLine(width: 150)
          SkeletonTextLine()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        SkeletonBlock(cornerRadius: .chip)
          .frame(width: MoodTodayHalo.diameter, height: MoodTodayHalo.diameter)
      }
      .padding(20)
      .frostedCard()

      VStack(alignment: .leading, spacing: 12) {
        SkeletonTextLine(width: 96)
        VStack(spacing: 18) {
          SkeletonTextLine(width: 130)
          VStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { _ in
              HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { _ in
                  SkeletonBlock(cornerRadius: .chip)
                    .frame(width: MoodDayCell.orbDiameter, height: MoodDayCell.orbDiameter)
                    .frame(maxWidth: .infinity)
                    .frame(height: MoodDayCell.height)
                }
              }
            }
          }
        }
        .padding(20)
        .frostedCard()
      }
    }
    .padding(.horizontal, .edge)
    .skeletonBreath()
  }
}

#Preview("Mood skeleton") {
  ZStack {
    AtmosphereBackground()
    MoodSkeleton()
  }
}
