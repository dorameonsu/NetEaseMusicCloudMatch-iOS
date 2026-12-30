import SwiftUI

@MainActor
struct MatchView: View {
    @StateObject private var model: MatchViewModel
    @Environment(\.colorScheme) private var colorScheme

    init(song: CloudSong, cloudDrive: CloudDriveViewModel, app: AppModel) {
        _model = StateObject(
            wrappedValue: MatchViewModel(
                song: song,
                cloudDrive: cloudDrive,
                authService: app.authService,
                cloudDriveService: app.cloudDriveService,
                songService: app.songService,
                cloudMatchService: app.cloudMatchService
            )
        )
    }

    private var palette: AppPalette {
        AppPalette(scheme: colorScheme)
    }

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    selectedSongCard
                    targetCard
                    targetPreviewCard
                    statusRow
                    actionCard
                    footnote
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("匹配歌曲")
        .alert(item: $model.presentedAlert) { alert in
            switch alert.kind {
            case .confirmMatch:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    primaryButton: .default(Text("确认匹配")) {
                        Task { @MainActor in
                            await model.performMatch()
                        }
                    },
                    secondaryButton: .cancel(Text("取消"))
                )
            case .confirmCancel:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    primaryButton: .destructive(Text("确认取消")) {
                        Task { @MainActor in
                            await model.performCancel()
                        }
                    },
                    secondaryButton: .cancel(Text("取消"))
                )
            case .success, .error, .info:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    dismissButton: .default(Text("好"))
                )
            }
        }
    }

    private var selectedSongCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("当前云盘歌曲")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.secondaryText)

            HStack(alignment: .center, spacing: 14) {
                RemoteImageView(
                    url: model.song.artworkURL,
                    size: 68,
                    palette: palette
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(model.song.displayName)
                        .font(.system(.headline, design: .rounded).weight(.semibold))
                        .lineLimit(2)

                    Text(model.song.displayArtists)
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(2)

                    Text(model.song.displayAlbum)
                        .font(.caption)
                        .foregroundStyle(palette.tertiaryText)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 10) {
                infoPill(
                    title: "云盘 ID",
                    value: model.song.displaySongID,
                    highlight: false
                )
                infoPill(
                    title: "当前关联",
                    value: model.song.displayCurrentMatch,
                    highlight: model.song.hasCurrentMatch
                )
            }

            if model.song.songID == nil {
                Label(
                    "缺少有效的云盘 ID，无法执行匹配。",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(palette.danger)
            }
        }
        .appCard(palette)
    }

    private var targetCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("目标歌曲")
                .font(.headline)

            Text("网易云歌曲 ID 或单曲链接")
                .font(.caption)
                .foregroundStyle(palette.secondaryText)

            HStack(spacing: 10) {
                TextField(
                    "例如 186137 或 music.163.com/song?id=186137",
                    text: $model.targetInput
                )
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(
                    palette.altSurface,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
                .disabled(model.isBusy)
                .onSubmit {
                    Task { @MainActor in
                        await model.previewTarget()
                    }
                }

                Button("预览") {
                    Task { @MainActor in
                        await model.previewTarget()
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(!model.canPreview)
            }
        }
        .appCard(palette)
    }

    @ViewBuilder
    private var targetPreviewCard: some View {
        if let preview = model.targetPreview {
            VStack(alignment: .leading, spacing: 12) {
                Text("目标歌曲预览")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.brand)

                HStack(alignment: .center, spacing: 12) {
                    RemoteImageView(
                        url: preview.artworkURL,
                        size: 56,
                        palette: palette
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        Text(preview.displayName)
                            .font(.system(.headline, design: .rounded).weight(.semibold))
                            .lineLimit(2)
                        Text(preview.displayArtists)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(2)
                        Text("\(preview.displayAlbum) · ID \(preview.songID)")
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(1)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                palette.brandSoft,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(palette.brand.opacity(0.22), lineWidth: 1)
            )
        } else {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "music.note.list")
                    .font(.title2)
                    .foregroundStyle(palette.tertiaryText)

                VStack(alignment: .leading, spacing: 3) {
                    Text("还没有预览")
                        .font(.subheadline.weight(.medium))
                    Text("输入歌曲 ID 或单曲链接，点击“预览”核对信息。")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .appCard(palette)
        }
    }

    private var statusRow: some View {
        HStack(alignment: .top, spacing: 10) {
            if model.isBusy {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: "info.circle")
                    .font(.caption)
            }

            Text(model.statusMessage)
                .font(.footnote)
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    private var actionCard: some View {
        VStack(spacing: 10) {
            Button {
                model.requestMatch()
            } label: {
                Text("确认匹配")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!model.canConfirm)

            Button(role: .destructive) {
                model.requestCancel()
            } label: {
                Text("取消当前关联")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(palette.danger)
            .disabled(!model.canCancel)
        }
        .appCard(palette, padding: 14)
    }

    private var footnote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .font(.caption2)
            Text("匹配前会先校验当前云盘歌曲。写请求不会自动重试；如果结果不确定，请返回刷新云盘后核对。")
                .font(.caption2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(palette.tertiaryText)
        .padding(.horizontal, 4)
    }

    private func infoPill(
        title: String,
        value: String,
        highlight: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(palette.secondaryText)
            Text(value)
                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                .foregroundStyle(highlight ? palette.brand : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            palette.altSurface,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }
}
