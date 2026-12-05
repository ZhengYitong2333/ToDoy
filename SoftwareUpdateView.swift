import SwiftUI

enum SettingsSection: String, CaseIterable {
    case appearance = "外观"
    case about = "关于与更新"

    var icon: String {
        switch self {
        case .appearance: "photo"
        case .about: "info.circle"
        }
    }
}

struct ToDoySettingsView: View {
    @ObservedObject var app: Controller
    @ObservedObject var updates: UpdateService

    var body: some View {
        HStack(spacing: 0) {
            List(selection: $app.settingsSection) {
                ForEach(SettingsSection.allCases, id: \.self) { section in
                    Label {
                        HStack(spacing: 8) {
                            Text(section.rawValue)
                            if section == .about && updates.hasUpdate {
                                Circle().fill(.red).frame(width: 7, height: 7).accessibilityHidden(true)
                            }
                        }
                    } icon: {
                        Image(systemName: section.icon)
                    }
                    .accessibilityLabel(section == .about && updates.hasUpdate ? "关于与更新，有新版本" : section.rawValue)
                    .tag(section)
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .frame(width: 164)
            .background(.regularMaterial)
            Divider()
            Group {
                switch app.settingsSection {
                case .appearance:
                    BackgroundPreferences(settings: app.background)
                case .about:
                    SoftwareUpdateView(updates: updates, install: app.installUpdate)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .tint(.teal)
    }
}

private struct SoftwareUpdateView: View {
    @ObservedObject var updates: UpdateService
    let install: () -> Void
    @State private var confirmingUpdate = false

    private var busy: Bool { updates.checking || updates.phase != nil }

    private var status: String {
        switch updates.phase {
        case .downloading: return "正在下载更新"
        case .verifying: return "正在校验安装包"
        case .restarting: return "正在安装并重新启动"
        case nil: break
        }
        if updates.checking { return "正在检查更新" }
        if updates.ready != nil { return "更新已准备就绪" }
        if let release = updates.available { return "ToDoy \(release.version) 可用" }
        if updates.error != nil { return "更新遇到问题" }
        if updates.hasSkippedUpdate { return "已跳过本次更新" }
        return updates.lastChecked == nil ? "尚未检查更新" : "已是最新版本"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                VStack(alignment: .leading, spacing: 0) {
                    updateRow.padding(14)
                    if let error = updates.error {
                        Divider().padding(.horizontal, 14)
                        Label(error, systemImage: "exclamationmark.circle")
                            .font(.callout).foregroundStyle(.orange)
                            .textSelection(.enabled).padding(14)
                    }
                    if let release = updates.available, !release.notesPreview.isEmpty {
                        Divider().padding(.horizontal, 14)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("更新摘要").font(.subheadline.weight(.semibold))
                                Spacer()
                                Link("完整说明", destination: UpdateService.releasesURL.appending(path: "tag/\(release.tag_name)"))
                                    .font(.callout)
                            }
                            Text(.init(release.notesPreview)).font(.callout).textSelection(.enabled)
                                .lineLimit(4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(14)
                    }
                }
                .background(settingsCard)
                preferences
                Link(destination: UpdateService.releasesURL) {
                    Label("查看 GitHub 版本记录", systemImage: "arrow.up.right")
                        .font(.callout)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .alert("更新到 ToDoy \(updates.available?.version ?? "")？", isPresented: $confirmingUpdate, presenting: updates.available) { release in
            Button("稍后", role: .cancel) {}
            Button("跳过此版本") { updates.skip(release) }
            Button("立即更新") { updates.download(release, then: install) }
        } message: { _ in
            Text("下载和校验完成后，ToDoy 会安装更新并重新启动。任务和设置会保留。")
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 56, height: 56)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("ToDoy").font(.title2.bold())
                Text("版本 \(updates.currentVersion)")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .background(.teal.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
    }

    private var updateRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if updates.checking || updates.phase == .verifying || updates.phase == .restarting {
                    ProgressView().controlSize(.small).frame(width: 22)
                } else {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 20, weight: .medium)).foregroundStyle(.teal).frame(width: 22)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("软件更新").font(.body.weight(.semibold))
                    Text(status).font(.callout).foregroundStyle(.secondary)
                    if let date = updates.lastChecked, !busy {
                        Text("上次检查 \(date.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                updateAction
            }
            if updates.phase == .downloading {
                ProgressView(value: updates.progress) {
                    Text(updates.progress, format: .percent.precision(.fractionLength(0)))
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                .accessibilityLabel("下载进度")
            }
        }
    }

    @ViewBuilder private var updateAction: some View {
        if updates.phase == .downloading {
            Button("取消下载", action: updates.cancelDownload)
        } else if updates.phase == nil {
            if updates.ready != nil {
                Button("安装并重启", action: install).buttonStyle(.borderedProminent)
            } else if updates.available != nil && !updates.checking {
                Button("立即更新…") { confirmingUpdate = true }.buttonStyle(.borderedProminent)
            } else {
                Button("检查更新") { updates.check() }.disabled(updates.checking)
            }
        }
    }

    private var preferences: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("自动检查更新").font(.body.weight(.medium))
                    Text("发现新版本时，通过菜单上的红点提示。")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("自动检查更新", isOn: $updates.automatic)
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            Divider()
            DisclosureGroup("更新代理") {
                VStack(alignment: .leading, spacing: 5) {
                    TextField("代理地址", text: $updates.proxy, prompt: Text("socks5://127.0.0.1:7897"))
                        .textFieldStyle(.roundedBorder).disabled(busy)
                    Text("支持 HTTP / SOCKS5。留空时使用系统代理。")
                        .font(.callout).foregroundStyle(.secondary)
                }
                .padding(.top, 7)
            }
        }
        .padding(14)
        .background(settingsCard)
    }

    private var settingsCard: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(.primary.opacity(0.035))
    }
}
