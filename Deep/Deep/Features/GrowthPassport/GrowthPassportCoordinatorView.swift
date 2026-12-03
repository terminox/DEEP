import SwiftUI

struct GrowthPassportCoordinatorView: View {
  @Environment(\.passportStore) private var store
  @State private var exporting: ExportRequest?

  /// The record the sheet was opened for. The sheet keeps it whatever the
  /// store does while it is up.
  private struct ExportRequest: Identifiable {
    let id = UUID()
    let snapshot: PassportSnapshot
  }

  var body: some View {
    GrowthPassportView()
      .sheet(item: $exporting) { request in
        PassportExportSheet(snapshot: request.snapshot)
      }
      .environment(\.openPassportExport, {
        guard let snapshot = store.snapshot else { return }
        exporting = ExportRequest(snapshot: snapshot)
      })
  }
}

#if DEBUG
#Preview("Growth Passport") {
  GrowthPassportCoordinatorView()
    .environment(\.passportStore, .loaded(.twoYears, latestIssue: .sample))
}
#endif
