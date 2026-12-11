import AppKit
import SwiftUI

struct DiagnosticsPage: View {
    @Bindable var model: CabinetModel
    @ViewState private var copied = false
    @Environment(\.settingsCompactLayout) private var compact

    var body: some View {
        Form {
            Section(L10n.text("diagnostics.result")) {
                SettingsPreview(L10n.text("diagnostics.checkStatus"), maxWidth: 560, height: 208,
                                isActive: model.windowVisible && model.page == .diagnostics) {
                    VStack(spacing: 10) {
                        Image(nsImage: AppIdentity.brandImage).resizable().frame(width: 48, height: 48)
                            .frame(width: 68, height: 68)
                            .settingsPreviewSurface(cornerRadius: 18)
                        VStack(spacing: 6) {
                            Text(AppIdentity.brandName).fontWeight(.medium)
                            Text("v\(CabinetApp.version)")
                                .font(SettingsTypography.caption).foregroundStyle(.secondary)
                            Label(checkStatus, systemImage: checking ? "clock" : ready && !hasDetails ? "checkmark.circle.fill" : "exclamationmark.circle")
                                .font(SettingsTypography.caption)
                                .foregroundStyle(checking ? Color.secondary : ready && !hasDetails ? .green : .orange)
                            if let date = model.diagnosticsCheckedAt {
                                Text(L10n.text("diagnostics.lastChecked", date.formatted(.dateTime.hour().minute().locale(L10n.locale))))
                                    .font(SettingsTypography.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(16).frame(maxWidth: 310)
                    .settingsPreviewSurface(cornerRadius: 22)
                    .padding(.horizontal, 16)
                }
                if !checking, let issue = model.diagnosticsIssue {
                    Text(issue).font(SettingsTypography.caption).foregroundStyle(.orange).textSelection(.enabled)
                }
                HStack {
                    Button(model.checkingDiagnostics || model.updates.checkStatus == .checking
                           ? L10n.text("diagnostics.checking") : L10n.text("diagnostics.checkAgain")) {
                        Task { await model.checkDiagnostics() }
                        model.updates.checkForUpdates()
                    }.disabled(model.checkingDiagnostics || model.updates.isConfigured && !model.updates.canCheckForUpdates)
                    Button(copied ? L10n.text("diagnostics.copied") : L10n.text("diagnostics.copy")) {
                        copied = model.copyDiagnostics()
                    }.disabled(model.checkingDiagnostics || model.diagnosticsCheckedAt == nil)
                }
            }
            UpdateSettingsSection(updates: model.updates)
            Section {
                (compact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 16))) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: model.accessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.circle")
                            .foregroundStyle(model.accessibilityGranted ? .green : .orange).frame(width: 18).padding(.top, 3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L10n.text("diagnostics.accessibility")).font(SettingsTypography.body)
                            Text(L10n.text("diagnostics.accessDescription"))
                                .font(SettingsTypography.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 2)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if !model.accessibilityGranted {
                        Button(L10n.text("diagnostics.openSettings"), action: model.requestAccess).fixedSize()
                    }
                }
                if !model.accessibilityGranted {
                    Text(L10n.text("diagnostics.enableAccess"))
                        .font(.caption).foregroundStyle(.secondary)
                    DisclosureGroup(L10n.text("diagnostics.accessTrouble")) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L10n.text("diagnostics.readdApp"))
                                .font(.caption).foregroundStyle(.secondary)
                            Button(L10n.text("diagnostics.showInFinder")) {
                                NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                            }.controlSize(.small)
                        }.padding(.vertical, 4)
                    }
                }
            } header: {
                Text(L10n.text("diagnostics.permissions"))
            } footer: {
                Text(L10n.text("diagnostics.recheckHint"))
            }
            Section(L10n.text("diagnostics.serviceStatus")) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(ready ? .green : .orange).frame(width: 18).padding(.top, 3)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.text("diagnostics.menuBarService")).font(SettingsTypography.body)
                        Text(model.diagnosticServiceStatus).font(SettingsTypography.caption).foregroundStyle(.secondary)
                    }.padding(.vertical, 2)
                }.accessibilityElement(children: .combine)
                LabeledContent(L10n.text("diagnostics.discoveredItems"), value: "\(model.editor.discoveredItemCount)")
                LabeledContent(L10n.text("diagnostics.currentRow"), value: "\(model.service.currentRow + 1) / \(model.service.rowConfiguration.rows.count)")
                LabeledContent(L10n.text("diagnostics.hiding"), value: visibilityStatus)
                if hasDetails {
                    DisclosureGroup(L10n.text("diagnostics.details")) {
                        VStack(alignment: .leading, spacing: 8) {
                            if ready {
                                Text(L10n.text("diagnostics.partialHint")).foregroundStyle(.secondary)
                            }
                            ForEach(model.diagnosticsDetails, id: \.self) { detail in
                                Text(detail).textSelection(.enabled)
                            }
                        }.font(SettingsTypography.caption).padding(.vertical, 4)
                    }
                }
            }
            Section {
                LabeledContent(L10n.text("diagnostics.version"), value: "\(AppIdentity.displayName) \(CabinetApp.version)")
                LabeledContent("macOS", value: ProcessInfo.processInfo.operatingSystemVersionString)
            }
        }
        .settingsFormStyle()
        .task(id: model.page == .diagnostics) { if model.page == .diagnostics { await model.checkDiagnostics() } }
        .onChange(of: model.diagnosticsCheckedAt) { copied = false }
    }

    private var checking: Bool { model.checkingDiagnostics || model.diagnosticsCheckedAt == nil }
    private var ready: Bool { model.accessibilityGranted && model.editor.available && model.diagnosticsIssue == nil }
    private var hasDetails: Bool { !model.diagnosticsDetails.isEmpty }
    private var checkStatus: String {
        if checking { return L10n.text("diagnostics.checking") }
        if !model.accessibilityGranted { return L10n.text("diagnostics.waiting") }
        if ready && hasDetails { return L10n.text("diagnostics.partial") }
        return ready ? L10n.text("diagnostics.ready") : L10n.text("diagnostics.attention")
    }

    private var visibilityStatus: String {
        if !model.accessibilityGranted || !model.editor.available { return L10n.text("diagnostics.inactive") }
        return model.editor.visibilityIsSuspended ? L10n.text("diagnostics.paused") : L10n.text("diagnostics.showingByRow")
    }
}
