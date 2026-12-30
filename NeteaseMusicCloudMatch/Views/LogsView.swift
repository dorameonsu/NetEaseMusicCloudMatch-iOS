import SwiftUI

@MainActor
struct LogsView: View {
    @ObservedObject var model: LogsViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var showClearConfirmation = false

    private var palette: AppPalette {
        AppPalette(scheme: colorScheme)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.background.ignoresSafeArea()

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        header

                        if model.entries.isEmpty {
                            if !model.isBusy {
                                emptyCard
                            }
                        } else {
                            ForEach(model.entries) { entry in
                                LogEntryCard(entry: entry, palette: palette)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .refreshable {
                    await model.refresh()
                }

                if model.isBusy && model.entries.isEmpty {
                    ProgressView("正在读取日志…")
                        .padding(22)
                        .background(
                            palette.card,
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                        )
                }
            }
            .navigationTitle("操作日志")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            Task { await model.refresh() }
                        } label: {
                            Label("刷新", systemImage: "arrow.clockwise")
                        }
                        .disabled(model.isBusy)

                        Button(role: .destructive) {
                            showClearConfirmation = true
                        } label: {
                            Label("清除日志", systemImage: "trash")
                        }
                        .disabled(model.isBusy || model.entries.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("日志操作")
                }
            }
            .alert("清除日志", isPresented: $showClearConfirmation) {
                Button("清除", role: .destructive) {
                    Task { await model.clear() }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("确定要清除本机保存的应用日志吗？此操作不会删除登录状态或修改云盘歌曲。")
            }
            .onAppear {
                Task { await model.refresh() }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(model.statusMessage)
                .font(.footnote)
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text("日志已脱敏，超长数组和深层对象会被截断。")
                .font(.caption2)
                .foregroundStyle(palette.tertiaryText)
        }
        .padding(.horizontal, 4)
    }

    private var emptyCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "list.bullet.rectangle")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(palette.brand)
            Text("还没有可显示的操作记录")
                .font(.system(.headline, design: .rounded).weight(.semibold))
            Text("完成 Cookie 登录或刷新云盘后，脱敏后的操作记录会出现在这里。")
                .font(.subheadline)
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .appCard(palette, padding: 24)
    }
}

private struct LogEntryCard: View {
    let entry: LogEntry
    let palette: AppPalette
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                Text("技术详情")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryText)

                Text(entry.technicalDetails)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(palette.secondaryText)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        palette.altSurface,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                if entry.hasResponseJSON, let response = entry.responseJSON {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("接口响应 JSON")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.secondaryText)
                            Spacer(minLength: 4)
                            Text("已脱敏 · 超长数组会省略")
                                .font(.caption2)
                                .foregroundStyle(palette.tertiaryText)
                        }

                        Text(DiagnosticSanitizer.prettyPrintedJSON(response) ?? response)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(palette.secondaryText)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                palette.altSurface,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                    }
                }
            }
            .padding(.top, 10)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(severityBackground)
                        .frame(width: 32, height: 32)
                    Image(systemName: severitySymbol)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(severityColor)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.title)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))

                    Text(entry.summary)
                        .font(.caption)
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(isExpanded ? nil : 2)
                        .fixedSize(horizontal: false, vertical: isExpanded ? true : false)

                    Text(Formatting.logTime(entry.timestamp))
                        .font(.caption2)
                        .foregroundStyle(palette.tertiaryText)
                }
            }
        }
        .tint(palette.secondaryText)
        .appCard(palette, padding: 14)
    }

    private var severityColor: Color {
        switch entry.severity {
        case .information:
            return palette.success
        case .warning:
            return palette.warning
        case .error:
            return palette.danger
        }
    }

    private var severityBackground: Color {
        switch entry.severity {
        case .information:
            return palette.successBackground
        case .warning:
            return palette.warningBackground
        case .error:
            return palette.dangerBackground
        }
    }

    private var severitySymbol: String {
        switch entry.severity {
        case .information:
            return "checkmark"
        case .warning:
            return "exclamationmark"
        case .error:
            return "xmark"
        }
    }
}
