import Combine
import Foundation

@MainActor
final class CloudDriveViewModel: ObservableObject {
    static let pageSize = 200

    @Published private(set) var songs: [CloudSong] = []
    @Published var searchText = ""
    @Published private(set) var currentPage = 1
    @Published private(set) var totalPages = 1
    @Published private(set) var totalSongCount: Int?
    @Published private(set) var usedSize: Int64?
    @Published private(set) var maxSize: Int64?
    @Published private(set) var isBusy = false
    @Published private(set) var statusMessage = "登录后加载云盘歌曲。"
    @Published private(set) var isShowingError = false
    @Published private(set) var hasLoadedOnce = false

    private let cloudDriveService: CloudDriveService

    init(cloudDriveService: CloudDriveService) {
        self.cloudDriveService = cloudDriveService
    }

    var filteredSongs: [CloudSong] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return songs
        }

        return songs.filter { song in
            matches(song.name, query: query)
                || matches(song.artists, query: query)
                || matches(song.album, query: query)
                || matches(song.fileName, query: query)
                || matches(song.songID.map(String.init), query: query)
        }
    }

    var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var capacityText: String {
        "\(Formatting.fileSize(usedSize)) / \(Formatting.fileSize(maxSize))"
    }

    var songCountText: String {
        guard let totalSongCount else {
            return "数量未知"
        }
        return "共 \(Formatting.count(totalSongCount)) 首"
    }

    var visibleCountText: String {
        "显示 \(filteredSongs.count) / \(songs.count) 首"
    }

    var canGoPrevious: Bool {
        !isBusy && currentPage > 1
    }

    var canGoNext: Bool {
        !isBusy && currentPage < totalPages
    }

    func loadInitialIfNeeded() async {
        guard !hasLoadedOnce else { return }
        await load(page: 1)
    }

    func refresh() async {
        await load(page: currentPage)
    }

    func goToPreviousPage() async {
        guard currentPage > 1 else { return }
        await load(page: currentPage - 1)
    }

    func goToNextPage() async {
        guard currentPage < totalPages else { return }
        await load(page: currentPage + 1)
    }

    func song(withCloudSongID cloudSongID: Int64) -> CloudSong? {
        songs.first { $0.songID == cloudSongID }
    }

    func applyMatchUpdate(cloudSongID: Int64, updatedSong: CloudSong?) async {
        if let updatedSong,
           let index = songs.firstIndex(where: { $0.songID == cloudSongID }) {
            songs[index] = Self.merge(original: songs[index], updated: updatedSong)
            return
        }

        if !isBusy {
            await load(page: currentPage)
        }
    }

    private func load(page: Int) async {
        guard !isBusy, page >= 1 else { return }

        let previousStatus = statusMessage
        isBusy = true
        isShowingError = false
        statusMessage = "正在加载云盘歌曲…"
        defer { isBusy = false }

        do {
            let cloudPage = try await cloudDriveService.getPage(
                page: page,
                limit: Self.pageSize
            )
            guard !Task.isCancelled else {
                statusMessage = previousStatus
                return
            }

            songs = cloudPage.songs
            currentPage = page
            totalSongCount = cloudPage.totalCount
            usedSize = cloudPage.usedSize
            maxSize = cloudPage.maxSize
            let count = cloudPage.totalCount ?? cloudPage.songs.count
            totalPages = max(
                1,
                Int(ceil(Double(count) / Double(Self.pageSize)))
            )
            hasLoadedOnce = true
            let countText = cloudPage.totalCount.map(String.init) ?? "—"
            statusMessage = "已加载第 \(currentPage) / \(totalPages) 页，共 \(countText) 首。"
        } catch is CancellationError {
            statusMessage = previousStatus
        } catch {
            isShowingError = true
            statusMessage = ErrorMessageFormatter.format(error)
        }
    }

    private func matches(_ value: String?, query: String) -> Bool {
        guard let value, !value.isEmpty else { return false }
        return value.localizedCaseInsensitiveContains(query)
    }

    private static func merge(original: CloudSong, updated: CloudSong) -> CloudSong {
        CloudSong(
            sourceIndex: original.sourceIndex,
            songID: updated.songID ?? original.songID,
            currentMatchedSongID: updated.currentMatchedSongID ?? original.currentMatchedSongID,
            name: updated.name ?? original.name,
            artists: updated.artists ?? original.artists,
            album: updated.album ?? original.album,
            fileName: updated.fileName ?? original.fileName,
            fileSize: updated.fileSize ?? original.fileSize,
            bitrate: updated.bitrate ?? original.bitrate,
            uploadedAt: updated.uploadedAt ?? original.uploadedAt,
            artworkURL: updated.artworkURL ?? original.artworkURL,
            durationMilliseconds: updated.durationMilliseconds ?? original.durationMilliseconds
        )
    }
}
