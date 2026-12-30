import SwiftUI

@MainActor
struct LoginView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    @State private var cookieText = ""
    @State private var rememberLogin = false
    @State private var isBusy = false
    @State private var statusMessage = "请从网易云音乐网页版复制完整 Cookie。"

    private var palette: AppPalette {
        AppPalette(scheme: colorScheme)
    }

    private var canLogin: Bool {
        !isBusy && !cookieText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 22) {
                    header
                    cookieCard
                    guideCard
                    footer
                }
                .frame(maxWidth: 640)
                .padding(.horizontal, 20)
                .padding(.top, 34)
                .padding(.bottom, 30)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            if let notice = app.loginNotice {
                statusMessage = notice
            }
        }
        .onChange(of: app.loginNotice) { notice in
            if let notice {
                statusMessage = notice
            }
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            BrandIconView(size: 86)

            Text("连接网易云音乐")
                .font(.system(size: 30, weight: .bold, design: .rounded))

            Text("登录后即可查看并纠正你自己的云盘歌曲信息")
                .font(.subheadline)
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 6)
    }

    private var cookieCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("粘贴完整 Cookie")
                        .font(.headline)
                    Text("从网页版请求标头中复制")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                }

                Spacer(minLength: 8)

                Button {
                    if let url = URL(string: "https://music.163.com/") {
                        openURL(url)
                    }
                } label: {
                    Label("网页版", systemImage: "safari")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            ZStack(alignment: .topLeading) {
                if cookieText.isEmpty {
                    Text("MUSIC_U=...; __csrf=...")
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(palette.tertiaryText)
                        .padding(.top, 10)
                        .padding(.leading, 8)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $cookieText)
                    .font(.system(.footnote, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .frame(minHeight: 132, maxHeight: 170)
                    .padding(4)
            }
            .padding(6)
            .background(
                palette.altSurface,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
            .disabled(isBusy)

            HStack(spacing: 10) {
                PasteButton(payloadType: String.self) { strings in
                    guard let pasted = strings.first else { return }
                    cookieText = pasted
                    statusMessage = "已从剪贴板粘贴 Cookie。"
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isBusy)

                Button("清空") {
                    cookieText = ""
                    statusMessage = "Cookie 已从输入框清空。"
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(cookieText.isEmpty || isBusy)

                Spacer()
            }

            Toggle(isOn: $rememberLogin) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("记住登录状态")
                        .font(.subheadline.weight(.medium))
                    Text("使用 iOS Keychain 加密保存")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                }
            }
            .tint(palette.brand)
            .disabled(isBusy)

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lock.shield")
                    .font(.caption)
                    .foregroundStyle(palette.brand)
                Text("凭证仅发送到配置允许的网易云官方域名，不会写入日志。")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                palette.altSurface,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )

            statusRow

            Button {
                performLogin()
            } label: {
                HStack(spacing: 8) {
                    if isBusy {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(isBusy ? "正在登录…" : "Cookie 登录")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canLogin)
        }
        .appCard(palette, padding: 20)
    }

    private var guideCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 12) {
                    guideStep(
                        number: "1",
                        text: "在浏览器中打开并登录网易云音乐网页版。"
                    )
                    guideStep(
                        number: "2",
                        text: "按 F12 打开开发者工具，进入 Network（网络）并刷新页面。"
                    )
                    guideStep(
                        number: "3",
                        text: "选一个发往 music.163.com 的已登录请求，打开 Headers（标头）。"
                    )
                    guideStep(
                        number: "4",
                        text: "复制 Request Headers 中 Cookie 冒号后的完整值，不要包含 Cookie: 字样。"
                    )
                    guideStep(
                        number: "5",
                        text: "回到这里粘贴并登录。Cookie 等同于账号登录凭证，请勿分享。"
                    )
                }
                .padding(.top, 14)
            } label: {
                Label("如何获取 Cookie", systemImage: "questionmark.circle")
                    .font(.subheadline.weight(.semibold))
            }
            .tint(palette.brand)
        }
        .appCard(palette, padding: 16)
    }

    private var statusRow: some View {
        HStack(alignment: .top, spacing: 8) {
            if isBusy {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: "info.circle")
                    .font(.caption)
            }
            Text(statusMessage)
                .font(.footnote)
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footer: some View {
        Text("非官方工具 · 仅用于管理自己的云盘歌曲关联")
            .font(.caption2)
            .foregroundStyle(palette.tertiaryText)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
    }

    private func guideStep(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption2.weight(.bold))
                .foregroundStyle(palette.brand)
                .frame(width: 22, height: 22)
                .background(palette.brandSoft, in: Circle())

            Text(text)
                .font(.footnote)
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func performLogin() {
        guard canLogin else { return }

        let submittedCookie = cookieText
        let shouldRemember = rememberLogin
        isBusy = true
        statusMessage = "正在验证 Cookie…"

        Task { @MainActor in
            do {
                _ = try await app.login(
                    rawCookie: submittedCookie,
                    rememberLogin: shouldRemember
                )
                cookieText = ""
                statusMessage = "登录成功。"
            } catch is CancellationError {
                statusMessage = "操作已取消。"
            } catch {
                statusMessage = ErrorMessageFormatter.format(error)
            }
            isBusy = false
        }
    }
}
