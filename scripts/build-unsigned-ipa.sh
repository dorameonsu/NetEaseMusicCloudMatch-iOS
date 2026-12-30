#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if ! command -v xcodebuild >/dev/null 2>&1 || ! xcodebuild -version >/dev/null 2>&1; then
  echo "错误：未找到完整 Xcode。" >&2
  echo "请从 App Store 安装 Xcode，并用 xcode-select 指向它后再运行本脚本。" >&2
  exit 1
fi

PROJECT_PATH="$ROOT_DIR/NeteaseMusicCloudMatch.xcodeproj"
if [[ ! -d "$PROJECT_PATH" ]]; then
  echo "错误：未找到 NeteaseMusicCloudMatch.xcodeproj。" >&2
  echo "请先安装 XcodeGen 2.49.1 或更新版本并运行 xcodegen generate。" >&2
  exit 1
fi

echo "==> 运行核心自检"
swift run --package-path "$ROOT_DIR/Packages/NeteaseMusicCore" NeteaseMusicCoreChecks

DERIVED_DATA="$ROOT_DIR/.build-ios"
ARTIFACTS_DIR="$ROOT_DIR/artifacts"
APP_PATH="$DERIVED_DATA/Build/Products/Release-iphoneos/NeteaseMusicCloudMatch.app"
IPA_NAME="NeteaseMusicCloudMatch-unsigned.ipa"
IPA_PATH="$ARTIFACTS_DIR/$IPA_NAME"

rm -rf "$DERIVED_DATA" "$ARTIFACTS_DIR"
mkdir -p "$ARTIFACTS_DIR"

echo "==> 构建未签名 iOS App"
xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme NeteaseMusicCloudMatch \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

if [[ ! -d "$APP_PATH" ]]; then
  echo "错误：构建完成但没有找到 $APP_PATH" >&2
  exit 1
fi

echo "==> 打包 IPA"
mkdir -p "$ARTIFACTS_DIR/Payload"
cp -R "$APP_PATH" "$ARTIFACTS_DIR/Payload/"
(
  cd "$ARTIFACTS_DIR"
  /usr/bin/zip -qry "$IPA_NAME" Payload
  shasum -a 256 "$IPA_NAME" > SHA256SUMS.txt
)

echo "Bundle ID: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PATH/Info.plist")"
/usr/bin/lipo -info "$APP_PATH/NeteaseMusicCloudMatch"
cat "$ARTIFACTS_DIR/SHA256SUMS.txt"

echo ""
echo "完成：$IPA_PATH"
echo "注意：这是未签名 IPA，不能直接安装。请使用你自己的 Apple 开发者账号/免费 Apple ID 重签。"
