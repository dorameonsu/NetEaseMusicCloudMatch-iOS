<img src="NeteaseMusicCloudMatch/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="96" height="96" alt="云盘匹配 App 图标" />

# NetEaseMusicCloudMatch · iOS 原生移植版

这是将 [LuckyJie3/NetEaseMusicCloudMatch](https://github.com/LuckyJie3/NetEaseMusicCloudMatch)（Windows WPF 桌面工具）移植为原生 SwiftUI iOS 应用的独立非官方项目。它用于纠正当前登录用户自己的网易云音乐云盘歌曲与网易云曲库歌曲 ID 的关联。

它不是音乐下载器，不下载歌曲，不破解 VIP，也不绕过付费或版权限制。应用只调用网易云音乐网页使用过的私有接口；这些接口没有稳定性承诺，未来可能变化。

> **重要**：本仓库包含完整源码、构建配置和 GitHub Releases 中的**未签名 IPA**，但**不包含签名证书、描述文件或任何真实 Cookie**。Release 中的 IPA 未签名，不能直接安装，需要你自己的 Apple 账号重签。

## 项目状态

- 移植基线：[`Reference/UPSTREAM.txt`](Reference/UPSTREAM.txt) 记录了 Windows 上游仓库与提交。
- 未签名 IPA 下载：[GitHub Releases](https://github.com/dorameonsu/NetEaseMusicCloudMatch-iOS/releases/latest)（包含 IPA 与 SHA-256 校验文件）。
- iOS 技术栈：Swift 5、SwiftUI、Combine、URLSession、Security（Keychain），最低支持 iOS 16。
- 无第三方运行时依赖，不包含分析 SDK、广告 SDK 或第三方 API Server。
- iOS 版是独立原生实现，不由上游作者官方发布。

## 已移植功能

- 使用从网易云音乐网页版手工复制的完整 Cookie 登录；
- 显示昵称、UID、头像、云盘歌曲数量与容量；
- 云盘分页（每页 200 首）及当前页搜索，支持歌曲名、歌手、专辑、文件名和云盘 ID；
- 目标歌曲仅接受纯数字歌曲 ID 或明确的网易云单曲链接；
- 匹配前查询并显示目标歌曲封面、名称、歌手、专辑和 ID；
- 单曲二次确认匹配，以及明确的取消关联按钮和二次确认；
- “记住登录状态”使用 iOS Keychain 加密保存；
- 最新操作在前的日志时间线，可展开 Endpoint、HTTP 状态、业务 code、CorrelationId 和脱敏后的响应 JSON；
- 在二次确认后清除本机日志；
- 浅色、深色、跟随系统三种外观，选择立即生效并持久化。

## 网络与安全规则

- 读取接口使用 `https://music.163.com`，匹配/取消接口使用 `https://interface.music.163.com`；
- API Host 只允许配置文件中的 HTTPS 官方域名；
- Cookie 只通过 `Cookie` 请求头发送到允许的 Host，不写入日志；
- URLSession 使用临时配置，关闭自动 Cookie 存储，并阻止 HTTP 重定向，避免凭证被跨 Host 转发；
- 读取请求遇到 429、502、503、504 或网络错误时最多尝试 3 次；
- Match/Cancel 属于写操作，**应用层的请求循环只会发送一次，不会因超时或 5xx 自动重试**；
- Cookie 只在勾选“记住登录状态”时写入 Keychain，使用 `AfterFirstUnlockThisDeviceOnly`，不通过 iCloud 同步，退出登录会删除；
- 日志在写入前脱敏，超长字符串、深层对象和大型数组会被截断；日志目录排除 iCloud 备份；
- 展示封面和头像时若遇到 `http://` 图片地址，会升级为 HTTPS 后再加载。

## 与 Windows 版的差异

| Windows 上游 | 本 iOS 移植 |
| --- | --- |
| WPF + WPF-UI + Fluent 控件 | 原生 SwiftUI，iPhone/iPad 自适应 |
| 左右双栏桌面布局 | 标签页 + 导航栈的移动端布局 |
| Windows DPAPI（CurrentUser）保存登录 | iOS Keychain，仅本机，不 iCloud 同步 |
| Serilog 文本日志 | JSON Lines 日志，存放在 `Documents/Logs`，可在“文件”App 查看 |
| 日志每日滚动，最多保留 14 天 | 每日日志文件，单文件上限 5 MB，最多保留 14 个文件 |
| “打开日志文件夹”按钮 | 通过“文件”App 的“我的 iPhone › 云盘匹配 › Logs”访问 |
| Windows 10/11 x64 | iOS 16+（iPhone 与 iPad） |

网络接口路径、请求方法、参数含义、解析字段、错误分类、重试策略和日志脱敏规则与上游实现保持一致。

## 环境要求

- macOS，完整安装的 **Xcode 15 或更高版本**（仅安装 Command Line Tools 不足以编译 iOS App）；
- iPhone 或 iPad，系统版本 iOS 16 或更高；
- 安装到真机需要 Apple ID 对应的签名团队；免费个人开发者账号也可运行，但签名通常 7 天后失效；
- 可选：[XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.49.1 或更新版本（仓库已包含生成好的 `NeteaseMusicCloudMatch.xcodeproj`，修改 `project.yml` 或文件结构后再重新生成）；工程格式固定为 Xcode 15 兼容格式。

如果 Xcode 已安装但 `xcodebuild -version` 仍提示只需要 Command Line Tools，请选择完整 Xcode：

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
xcodebuild -version
```

## 用 Xcode 直接安装到自己的设备（推荐）

1. 生成或打开工程：

   ```bash
   # 可选：如果已安装 XcodeGen
   xcodegen generate
   open NeteaseMusicCloudMatch.xcodeproj
   ```

2. 在 Xcode 中选择 `NeteaseMusicCloudMatch` target，打开 **Signing & Capabilities**：
   - 把 **Bundle Identifier** 改成你自己的唯一标识，例如 `com.yourname.neteasemusiccloudmatch`。仓库默认的 `com.example.neteasemusiccloudmatch` 只是占位值；
   - 在 **Team** 中选择你的个人团队或开发者团队。
3. 用数据线连接 iPhone/iPad，选择该设备并运行。首次安装可能需要在系统设置中信任开发者，并在 iOS 16 及以上开启“开发者模式”。

Team 和 Bundle Identifier 会写入 Xcode 工程。如果之后重新运行 `xcodegen generate`，这两项会恢复为 `project.yml` 中的值，需要重新设置；构建脚本本身不会再重生成工程。

免费 Apple ID 签名可以用于自己的设备，但应用需要定期重新签名。请只在你自己拥有或获准使用的设备上安装自签名构建，并遵守 Apple 的相关条款。

## 生成未签名 IPA

安装完整 Xcode。脚本直接使用仓库中已生成的工程，不会自动重生成，因此不会覆盖你在 Xcode 中填写的 Team 和 Bundle Identifier：

```bash
bash scripts/build-unsigned-ipa.sh
```

如果你修改了 `project.yml` 或增删了源文件，请先安装 XcodeGen 2.49.1 或更新版本并运行 `xcodegen generate`，再执行构建脚本。

脚本会：

1. 运行 `NeteaseMusicCoreChecks` 核心自检；
2. 以 Release 配置构建通用的 `iphoneos`（arm64）App；
3. 关闭代码签名并打包为 `artifacts/NeteaseMusicCloudMatch-unsigned.ipa`；
4. 生成 `artifacts/SHA256SUMS.txt`。

输出示例：

```text
完成：.../artifacts/NeteaseMusicCloudMatch-unsigned.ipa
```

**未签名 IPA 不能直接安装到普通 iOS 设备。** 它需要用你自己的 Apple 开发者身份重新签名；签名工具、证书和描述文件由你自行提供。若只想在自己的手机上使用，直接用 Xcode 运行是更简单的路径。

不要使用来源不明的签名服务，也不要把真实 Cookie、Apple ID 密码或双重认证验证码交给第三方。

## GitHub Actions 构建 IPA

仓库附带 [`.github/workflows/ios-unsigned-ipa.yml`](.github/workflows/ios-unsigned-ipa.yml)：

- 推送到 `main` 分支、发起 Pull Request，或手动触发 `workflow_dispatch` 时运行；
- 在 GitHub 的 `macos-15` runner 上安装 XcodeGen、重新生成 Xcode 工程、运行核心自检并构建未签名 IPA；
- 不需要任何 Secrets；
- 在 Actions 页面下载名为 `NeteaseMusicCloudMatch-unsigned-ipa` 的 artifact，解压后得到 `.ipa` 与 `SHA256SUMS.txt`。

如果默认分支不是 `main`，请修改 workflow 的 `push.branches` 或直接使用手动触发。GitHub 在没有证书的情况下只能产出未签名包，安装前仍然需要你自己的签名。

## 关于 App Store

本项目使用网页 Cookie 和未公开接口，不建议提交 App Store；它没有按上架审核要求设计。更现实的用途是在自己的设备上通过 Xcode 或自签名方式使用。

## Cookie 登录说明

1. 启动应用后打开网易云音乐网页版并自行登录。
2. 在浏览器中按 `F12` 打开开发者工具，进入 **Network（网络）**，刷新页面或点击页面内容。
3. 在请求列表中选择一个发往 `music.163.com` 的已登录请求，打开 **Headers（标头）**。
4. 在 **Request Headers（请求标头）** 中找到 `Cookie`，复制冒号后的完整值，不要包含 `Cookie:` 字样。
5. 回到应用粘贴 Cookie，按需勾选“记住登录状态”，然后点击“Cookie 登录”。

应用内的“如何获取 Cookie”折叠区域也包含上述步骤。

> **警告**：Cookie 等同于账号登录凭证。不要把 Cookie 发给任何人，也不要把真实 Cookie 写入 Issue、日志、截图、源码或提交记录。如果怀疑 Cookie 泄露，请立即在网易云音乐退出登录并重新登录以刷新会话。

## 隐私与诊断

- Cookie 不会写入日志，也不会被发送到非允许域名；
- 网络日志记录 Endpoint、HTTP 状态、业务 code、耗时、关联编号和脱敏响应；请求 Cookie 和凭证字段不会落盘；
- 日志位于应用沙盒的 `Documents/Logs`。由于 Info.plist 开启了文件共享，你可以在系统“文件”App 中查看和导出；
- 日志可能包含歌曲元数据和接口响应；分享日志或设备前建议在“操作日志”页清除日志；
- “清除日志”只删除日志文件，不会删除 Keychain 中的登录状态，也不会修改云盘歌曲。

## 目录结构

```text
NetEaseMusicCloudMatch-iOS/
├─ project.yml                              XcodeGen 工程定义
├─ NeteaseMusicCloudMatch.xcodeproj         生成后的 Xcode 工程
├─ NeteaseMusicCloudMatch/
│  ├─ App/                                  入口、AppModel、主题、错误格式化
│  ├─ ViewModels/                           云盘、匹配、日志状态管理
│  ├─ Views/                                登录、云盘、匹配、日志、设置界面
│  ├─ Resources/                            App 图标、品牌图、PrivacyInfo.xcprivacy
│  └─ Info.plist
├─ Packages/NeteaseMusicCore/
│  ├─ Sources/NeteaseMusicCore/             模型、网络客户端、Keychain、日志、服务（同时被 App target 直接编译）
│  └─ Checks/                               可执行的自检套件
├─ scripts/build-unsigned-ipa.sh
├─ .github/workflows/ios-unsigned-ipa.yml
├─ Reference/UPSTREAM.txt
├─ LICENSE
└─ NOTICE.md
```

## 验证与测试

在当前 macOS 上可以直接运行核心自检：

```bash
swift run --package-path Packages/NeteaseMusicCore NeteaseMusicCoreChecks
```

自检不访问真实网易云账号，使用本地 `URLProtocol` 模拟响应，当前包含 13 项检查，覆盖：

- Cookie 规范化与错误处理；
- 歌曲 ID 与网易云单曲链接解析；
- 日志脱敏、JSON 截断与非法 JSON 回退；
- 账号、云盘、歌曲详情和匹配接口的解析；
- 请求方法、Host、路径、查询参数、表单和 Cookie 请求头；
- HTTP/业务错误映射；
- 读取重试与**写请求不重试**；
- 日志落盘、脱敏、读取和清除；
- 登录、记住登录、恢复、退出、Cookie 失效后的会话清理，以及旧请求的失效事件不会清除新登录会话。

App target 直接编译 `Packages/NeteaseMusicCore/Sources/NeteaseMusicCore` 下的共享源码，不依赖 Xcode 解析本地 Swift Package；同一个 Swift 包仍独立用于上面的命令行自检。

完整的 iOS 编译、产物打包和 IPv6/真机行为必须在安装完整 Xcode 的环境中验证；仓库中的 GitHub Actions 工作流就是为此准备的。

## 已知限制与上游验证状态

- 依赖网易云私有接口，接口变更可能导致应用失效；
- 上游文档截至 2026-09-15 仍将 Match/Cancel 的真实账号成功验证标为“待人工复测”；本 iOS 移植保留了相同 Host、路径、参数与安全规则，但没有额外声称已经完成真实账号写操作验证；
- 自动化测试不会调用真实账号的写接口。首次真机使用时，请先用只读功能确认登录和云盘读取，再自行决定是否执行匹配或取消；
- Match/Cancel 接口使用 GET 方法；应用层不会重试，但系统网络栈是否会在极少数连接故障下透明重发幂等 GET 请求，尚未通过真机故障注入确认；
- 这是移动端移植，不包含桌面端窗口、托盘等 Windows 特性；
- 目前界面仅提供简体中文。

## 许可与致谢

本项目沿用上游的 MIT License，见 [`LICENSE`](LICENSE) 与 [`NOTICE.md`](NOTICE.md)。

- Windows 上游：[`LuckyJie3/NetEaseMusicCloudMatch`](https://github.com/LuckyJie3/NetEaseMusicCloudMatch)
- 原始 Windows 项目：[`wuhenge/NeteaseMusicCloudMatch`](https://github.com/wuhenge/NeteaseMusicCloudMatch)
- macOS 参考实现：[`joeyee233/NetEaseMusicCloudMatch`](https://github.com/joeyee233/NetEaseMusicCloudMatch)

项目名称和文档提到网易云音乐仅用于说明互操作对象。网易、网易云音乐及其相关标识归其权利人所有；本项目与网易云音乐没有任何关联、授权或背书关系。
