import SwiftUI

@MainActor
struct CloudDriveView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject var drive: CloudDriveViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: AppPalette {
        AppPalette(scheme: colorScheme)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.background.ignoresSafeArea()

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        summaryCard
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .refreshable {
                    await drive.refresh()
                }

                if !drive.hasLoadedOnce && drive.isBusy {
                    loadingOverlay
                }
            }
            .navigationTitle("音乐云盘")
            .searchable(text: $drive.searchText, prompt: "搜索当前页")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await drive.refresh() }
                    } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }
                    .disabled(drive.isBusy)
                }
            }
            .onAppear {
                Task { await drive.loadInitialIfNeeded() }
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                RemoteImageView(
                    url: app.currentUser?.avatarURL,
                    size: 46,
                    cornerRadius: 23,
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

                Text(drive.songCountText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.brand)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(palette.brandSoft, in: Capsule())
            }

            Divider()

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("云盘容量")
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryText)
                    Text(drive.capacityText)
                        .font(.system(.footnote, design: .rounded).weight(.semibold))
                }

                Spacer()

                if drive.isSearching {
                    Text(drive.visibleCountText)
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryText)
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: drive.isShowingError
                    ? "exclamationmark.triangle.fill"
                    : "info.circle")
                    .font(.caption)
                Text(drive.statusMessage)
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(drive.isShowingError ? palette.danger : palette.secondaryText)
        }
        .appCard(palette, padding: 16)
    }

    @ViewBuilder
    private var content: some View {
        if drive.songs.isEmpty {
            if drive.hasLoadedOnce {
                emptyCard(
                    symbol: "cloud",
                    title: "云盘里还没有歌曲",
                    message: "上传歌曲到网易云音乐云盘后，再回来刷新。",
                    actionTitle: "刷新"
                )
            } else if drive.isShowingError {
                emptyCard(
                    symbol: "wifi.exclamationmark",
                    title: "加载失败",
                    message: drive.statusMessage,
                    actionTitle: "重试"
                )
            } else if !drive.isBusy {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("正在加载云盘歌曲…")
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryText)
                }
                .appCard(palette, padding: 20)
            }
        } else if drive.filteredSongs.isEmpty && drive.isSearching {
            emptyCard(
                symbol: "magnifyingglass",
                title: "没有匹配的歌曲",
                message: "试试歌曲名、歌手、专辑或文件名关键词。",
                actionTitle: nil
            )
        } else {
            ForEach(drive.filteredSongs) { song in
                NavigationLink {
                    MatchView(song: song, cloudDrive: drive, app: app)
                } label: {
                    CloudSongCard(song: song, palette: palette)
                }
                .buttonStyle(.plain)
            }

            paginationCard
        }
    }

    private func emptyCard(
        symbol: String,
        title: String,
        message: String,
        actionTitle: String?
    ) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(palette.brand)

            Text(title)
                .font(.system(.headline, design: .rounded).weight(.semibold))

            Text(message)
                .font(.subheadline)
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let actionTitle {
                Button(actionTitle) {
                    Task { await drive.refresh() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .appCard(palette, padding: 24)
    }

    private var paginationCard: some View {
        HStack(spacing: 10) {
            Button {
                Task { await drive.goToPreviousPage() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left")
                    Text("上一页")
                }
            }
            .buttonStyle(.bordered)
            .disabled(!drive.canGoPrevious)

            Spacer()

            Text("第 \(drive.currentPage) / \(drive.totalPages) 页")
                .font(.system(.caption, design: .rounded).weight(.semibold))
                .foregroundStyle(palette.secondaryText)

            Spacer()

            Button {
                Task { await drive.goToNextPage() }
            } label: {
                HStack(spacing: 5) {
                    Text("下一页")
                    Image(systemName: "chevron.right")
                }
            }
            .buttonStyle(.bordered)
            .disabled(!drive.canGoNext)
        }
        .appCard(palette, padding: 12)
    }

    private var loadingOverlay: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text("正在加载云盘歌曲…")
                .font(.subheadline)
                .foregroundStyle(palette.secondaryText)
        }
        .padding(24)
        .background(
            palette.card,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .shadow(color: palette.shadow, radius: 16, x: 0, y: 6)
    }
}

private struct CloudSongCard: View {
    let song: CloudSong
    let palette: AppPalette

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            RemoteImageView(
                url: song.artworkURL,
                size: 56,
                palette: palette
            )

            VStack(alignment: .leading, spacing: 5) {
                Text(song.displayName)
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .lineLimit(2)

                Text(song.displayArtists)
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)

                Text(song.displayAlbum)
                    .font(.caption)
                    .foregroundStyle(palette.tertiaryText)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    pill("ID \(song.displaySongID)")
                    if song.fileSize != nil {
                        pill(Formatting.fileSize(song.fileSize))
                    }
                }

                HStack(spacing: 5) {
                    Image(systemName: song.hasCurrentMatch ? "link" : "minus.circle")
                        .font(.caption2)
                    Text(song.displayCurrentMatch)
                        .font(.caption.weight(.medium))
                }
                .foregroundStyle(song.hasCurrentMatch ? palette.brand : palette.tertiaryText)
                .padding(.top, 1)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.tertiaryText)
        }
        .appCard(palette, padding: 14)
    }

    private func pill(_ text: String) -> some View {
        Text(text)
            .font(.system(.caption2, design: .monospaced))
            .foregroundStyle(palette.secondaryText)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(palette.altSurface, in: Capsule())
    }
}
