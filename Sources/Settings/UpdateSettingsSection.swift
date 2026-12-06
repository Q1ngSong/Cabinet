import SwiftUI

struct UpdateSettingsSection: View {
    let updates: AppUpdates

    var body: some View {
        Section(L10n.text("updates.title")) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(updates.startupProblem ?? updates.checkStatus.message)
                        .foregroundStyle(updates.startupProblem != nil || updates.checkStatus.isFailure ? Color.red : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let date = updates.lastUpdateCheckDate {
                        Text(L10n.text("updates.lastChecked", date.formatted(.dateTime.year().month().day().hour().minute()
                            .locale(Locale(identifier: L10n.language)))))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(L10n.text("updates.neverChecked")).foregroundStyle(.secondary)
                    }
                }.font(.caption)
                Spacer(minLength: 8)
                if updates.checkStatus == .checking { ProgressView().controlSize(.small) }
                if let version = updates.availableVersion {
                    Button(L10n.text("updates.install", version), action: updates.checkForUpdates)
                        .disabled(!updates.canCheckForUpdates).fixedSize()
                }
            }.padding(.vertical, 8)
            Picker(L10n.text("updates.policy"), selection: Binding(get: { updates.updateMode }, set: updates.setUpdateMode)) {
                ForEach(AppUpdateMode.allCases) { mode in Text(mode.title).tag(mode) }
            }.disabled(!updates.isConfigured || updates.startupProblem != nil)
            Text(updates.updateMode.detail).font(.caption).foregroundStyle(.secondary)
        }
    }
}
