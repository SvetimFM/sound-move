import HomerData
import SwiftUI

/// The small sync-status indicator on the "Move home" screen: iCloud off, syncing, synced (or an
/// error), per docs/briefs/phase-1a-household-log-and-sync.md. The simulator has no iCloud
/// account, so `.iCloudOff` is the state this is mostly seen in - the app works fully offline
/// rather than failing because of it.
struct SyncStatusBadge: View {
    let status: SyncStatus
    var blockedFiles = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if blockedFiles == 0 || (status != .synced && status != .syncing) {
                HStack(spacing: 6) {
                    icon
                    Text(label)
                }
            }
            if blockedFiles > 0 {
                Label(blockedFiles == 1 ? "1 file couldn’t upload" : "\(blockedFiles) files couldn’t upload",
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(HomerTheme.warning)
                    .accessibilityIdentifier("offline.uploadWarning")
            }
        }
        .font(.caption)
        .foregroundStyle(HomerTheme.secondaryInk)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var icon: some View {
        switch status {
        case .iCloudOff:
            Image(systemName: "icloud.slash")
        case .syncing:
            Image(systemName: "arrow.triangle.2.circlepath")
        case .synced:
            Image(systemName: "checkmark.icloud")
        case .error:
            Image(systemName: "exclamationmark.icloud")
        case .quotaExceeded:
            Image(systemName: "icloud.and.arrow.up.fill")
        case .differentAccount:
            Image(systemName: "person.crop.circle.badge.exclamationmark")
        }
    }

    private var label: String {
        switch status {
        case .iCloudOff: return "iCloud off"
        case .syncing: return "Syncing\u{2026}"
        case .synced: return "Changes synced"
        case .error: return "Sync paused \u{2013} will retry"
        case .quotaExceeded: return "iCloud storage full"
        // Fix round 2 item 7: shown instead of a generic sync error so the owner understands
        // *why* nothing is syncing - signing back into the original account resumes it.
        case .differentAccount: return "Sync paused. Return to the original Apple Account in Settings."
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        SyncStatusBadge(status: .iCloudOff)
        SyncStatusBadge(status: .syncing)
        SyncStatusBadge(status: .synced)
        SyncStatusBadge(status: .error)
        SyncStatusBadge(status: .quotaExceeded)
        SyncStatusBadge(status: .differentAccount)
    }
    .padding()
}
