import Combine
import Foundation

enum MatchAlertKind {
    case confirmMatch
    case confirmCancel
    case success
    case error
    case info
}

struct MatchAlert: Identifiable {
    let id = UUID()
    let kind: MatchAlertKind
    let title: String
    let message: String
}

@MainActor
final class MatchViewModel: ObservableObject {
    @Published private(set) var song: CloudSong
    @Published var targetInput = "" {
        didSet {
            if oldValue != targetInput {
                targetPreview = nil
            }
        }
    }
    @Published private(set) var targetPreview: SongDetails?
    @Published private(set) var isBusy = false
    @Published private(set) var statusMessage: String
    @Published var presentedAlert: MatchAlert?

    private let cloudDrive: CloudDriveViewModel
    private let authService: AuthService
    private let cloudDriveService: CloudDriveService
    private let songService: SongService
    private let cloudMatchService: CloudMatchService

    init(
        song: CloudSong,
        cloudDrive: CloudDriveViewModel,
        authService: AuthService,
        cloudDriveService: CloudDriveService,
        songService: SongService,
        cloudMatchService: CloudMatchService
    ) {
        self.song = song
        self.cloudDrive = cloudDrive
        self.authService = authService
        self.cloudDriveService = cloudDriveService
        self.songService = songService
        self.cloudMatchService = cloudMatchService
        self.statusMessage = song.songID == nil
            ? "这首云盘歌曲缺少有效的云盘 ID，暂时无法匹配。"
            : "请输入目标歌曲 ID 或单曲链接并预览。"
    }

    var canPreview: Bool {
        !isBusy
            && (song.songID ?? 0) > 0
            && !targetInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canConfirm: Bool {
        !isBusy && (song.songID ?? 0) > 0 && targetPreview != nil
    }

    var canCancel: Bool {
        !isBusy && (song.songID ?? 0) > 0
    }

    func previewTarget() async {
        guard canPreview else { return }

        let parsed = SongIDParser.parse(targetInput)
        guard let targetSongID = parsed.songID else {
            statusMessage = parsed.error ?? "无法解析歌曲 ID。"
            return
        }

        isBusy = true
        statusMessage = "正在查询目标歌曲…"
        defer { isBusy = false }

        do {
            let details = try await songService.getDetails(targetSongID: targetSongID)
            guard !Task.isCancelled else { return }
            targetPreview = details
            statusMessage = "请核对歌曲信息，确认无误后再匹配。"
        } catch is CancellationError {
            return
        } catch {
            targetPreview = nil
            statusMessage = ErrorMessageFormatter.format(error)
        }
    }

    func requestMatch() {
        guard canConfirm, let target = targetPreview else { return }

        if song.currentMatchedSongID == target.songID {
            statusMessage = "当前云盘歌曲已经关联到这个目标歌曲。"
            return
        }

        presentedAlert = MatchAlert(
            kind: .confirmMatch,
            title: "确认匹配",
            message: "确定要把《\(song.displayName)》关联到《\(target.name ?? "未知歌曲")》（ID \(target.songID)）吗？"
        )
    }

    func requestCancel() {
        guard canCancel else { return }
        presentedAlert = MatchAlert(
            kind: .confirmCancel,
            title: "取消匹配",
            message: "确定要取消这首云盘歌曲当前的网易云曲库关联吗？"
        )
    }

    func performMatch() async {
        guard !isBusy, let cloudSongID = song.songID, let target = targetPreview else {
            return
        }

        isBusy = true
        statusMessage = "正在执行匹配，请勿重复点击…"
        defer { isBusy = false }

        do {
            _ = try await cloudDriveService.getByID(cloudSongID: cloudSongID)
            guard let user = await authService.currentUser else {
                throw LocalOperationError.notLoggedIn
            }

            let result = try await cloudMatchService.match(
                userID: user.userID,
                cloudSongID: cloudSongID,
                targetSongID: target.songID
            )
            statusMessage = "匹配成功。"
            await cloudDrive.applyMatchUpdate(
                cloudSongID: cloudSongID,
                updatedSong: result.updatedSong
            )
            syncSong(withCloudSongID: cloudSongID)
            presentedAlert = MatchAlert(
                kind: .success,
                title: "匹配成功",
                message: "关联信息已更新，可以继续处理下一首歌曲。"
            )
        } catch is CancellationError {
            return
        } catch {
            let message = ErrorMessageFormatter.format(error)
            statusMessage = message
            presentedAlert = MatchAlert(
                kind: .error,
                title: "操作失败",
                message: message
            )
        }
    }

    func performCancel() async {
        guard !isBusy, let cloudSongID = song.songID else { return }

        isBusy = true
        statusMessage = "正在取消匹配，请勿重复点击…"
        defer { isBusy = false }

        do {
            _ = try await cloudDriveService.getByID(cloudSongID: cloudSongID)
            guard let user = await authService.currentUser else {
                throw LocalOperationError.notLoggedIn
            }

            let result = try await cloudMatchService.cancel(
                userID: user.userID,
                cloudSongID: cloudSongID
            )
            targetInput = ""
            targetPreview = nil
            statusMessage = "已取消匹配。"
            await cloudDrive.applyMatchUpdate(
                cloudSongID: cloudSongID,
                updatedSong: result.updatedSong
            )
            syncSong(withCloudSongID: cloudSongID)
            presentedAlert = MatchAlert(
                kind: .success,
                title: "已取消匹配",
                message: "这首云盘歌曲已恢复为未关联状态。"
            )
        } catch is CancellationError {
            return
        } catch {
            let message = ErrorMessageFormatter.format(error)
            statusMessage = message
            presentedAlert = MatchAlert(
                kind: .error,
                title: "操作失败",
                message: message
            )
        }
    }

    private func syncSong(withCloudSongID cloudSongID: Int64) {
        if let refreshed = cloudDrive.song(withCloudSongID: cloudSongID) {
            song = refreshed
        }
    }
}
