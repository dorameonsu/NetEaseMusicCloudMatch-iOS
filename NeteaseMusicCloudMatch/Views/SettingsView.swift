import SwiftUI

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var app: AppModel
    @AppStorage(ThemeMode.storageKey) private var themeRaw = ThemeMode.system.rawValue
    @Environment(\.colorScheme) private var colorScheme
    @State private var showLogoutConfirmation = false

    private var palette: AppPalette {
        AppPalette(scheme: colorScheme)
    }

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "版本 \(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    profileRow

                    Button(role: .destructive) {
                        showLogoutConfirmation = true
                    } label: {
                        Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } header: {
                    sectionHeader("账户")
                } footer: {
                    Text("退出登录会删除本机钥匙串中保存的登录状态。")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                }

                Section {
                    Picker("外观", selection: $themeRaw) {
                        ForEach(ThemeMode.allCases) { mode in
                            Text(mode.title)
                                .tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    sectionHeader("外观")
                } footer: {
                    Text("选择后立即应用，并在下次启动时恢复。")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                }

                Section {
                    endpointRow(
                        title: "读取接口",
                        value: "https://music.163.com"
                    )
                    endpointRow(
                        title: "匹配接口",
                        value: "https://interface.music.163.com"
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text("日志位置")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryText)
                        Text("文件 App › 我的 iPhone › 云盘匹配 › Logs")
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 2)
                } header: {
                    sectionHeader("连接与诊断")
                } footer: {
                    Text("接口地址由网络层集中管理；应用不会在失败后随机切换 Host。日志可在文件 App 中查看。")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Cookie 安全", systemImage: "lock.shield")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.brand)

                        Text("Cookie 只会发送到允许的网易云官方域名。只有勾选记住登录时才存入 iOS Keychain，不写入日志，也不通过 iCloud 同步；退出登录会删除。")
                            .font(.footnote)
                            .foregroundStyle(palette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 2)
                } header: {
                    sectionHeader("隐私与安全")
                }

                Section {
                    HStack(spacing: 14) {
                        BrandIconView(size: 54)

                        VStack(alignment: .leading, spacing: 3) {
                            Text("NeteaseMusicCloudMatch")
                                .font(.system(.headline, design: .rounded).weight(.semibold))
                            Text(versionText)
                                .font(.caption)
                                .foregroundStyle(palette.secondaryText)
                        }
                    }
                    .padding(.vertical, 4)

                    Text("用于纠正当前用户自己网易云音乐云盘歌曲与网易云曲库歌曲 ID 的关联。")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("非网易云音乐官方软件，不提供音乐下载、VIP 破解或版权限制绕过功能。")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    Link(destination: URL(string: "https://github.com/LuckyJie3/NetEaseMusicCloudMatch")!) {
                        creditRow("Windows 上游 · LuckyJie3/NetEaseMusicCloudMatch")
                    }
                    Link(destination: URL(string: "https://github.com/wuhenge/NeteaseMusicCloudMatch")!) {
                        creditRow("原始 Windows 项目 · wuhenge/NeteaseMusicCloudMatch")
                    }
                    Link(destination: URL(string: "https://github.com/joeyee233/NetEaseMusicCloudMatch")!) {
                        creditRow("macOS 参考实现 · joeyee233/NetEaseMusicCloudMatch")
                    }

                    Text("此 iOS 版为独立原生 SwiftUI 移植，不由上游作者官方发布。")
                        .font(.caption2)
                        .foregroundStyle(palette.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    sectionHeader("关于")
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("设置")
            .alert("退出登录", isPresented: $showLogoutConfirmation) {
                Button("退出登录", role: .destructive) {
                    Task { await app.logout() }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("确定要退出登录并删除本机保存的登录状态吗？")
            }
        }
    }

    private var profileRow: some View {
        HStack(spacing: 14) {
            RemoteImageView(
                url: app.currentUser?.avatarURL,
                size: 54,
                cornerRadius: 27,
                placeholderSymbol: "person.fill",
                palette: palette
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(app.currentUser?.displayName ?? "网易云用户")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                Text(app.currentUser?.displayUserID ?? "UID —")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryText)
            }

            Spacer(minLength: 8)

            Text("已登录")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.success)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(palette.successBackground, in: Capsule())
        }
        .padding(.vertical, 4)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.secondaryText)
    }

    private func endpointRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(palette.secondaryText)
            Text(value)
                .font(.system(.footnote, design: .monospaced))
                .textSelection(.enabled)
        }
        .padding(.vertical, 2)
    }

    private func creditRow(_ title: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.footnote)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Image(systemName: "arrow.up.right.square")
                .font(.caption)
                .foregroundStyle(palette.secondaryText)
        }
    }
}
