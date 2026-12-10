#!/usr/bin/env bash
# 安装到已配对的 iPhone。默认使用 ross' iPhone 16 Plus。
# 用法: ./install-device.sh [设备UDID]
set -euo pipefail

DEVICE_ID="${1:-00008140-001575AC3C8B001C}"
TEAM_ID="7TBLDHMWJL"
BUNDLE_ID="com.rosswang.openlawyer"

cd "$(dirname "$0")"

xcodebuild \
  -project OpenLawyerIOS.xcodeproj \
  -scheme OpenLawyerIOS \
  -configuration Debug \
  -destination "platform=iOS,id=${DEVICE_ID}" \
  -derivedDataPath build \
  DEVELOPMENT_TEAM="${TEAM_ID}" \
  CODE_SIGN_STYLE=Automatic \
  CODE_SIGN_IDENTITY="Apple Development" \
  CODE_SIGNING_REQUIRED=YES \
  CODE_SIGNING_ALLOWED=YES \
  PRODUCT_BUNDLE_IDENTIFIER="${BUNDLE_ID}" \
  -allowProvisioningUpdates \
  build

APP="build/Build/Products/Debug-iphoneos/OpenLawyerIOS.app"

xcrun devicectl device install app --device "${DEVICE_ID}" "${APP}"
xcrun devicectl device process launch --device "${DEVICE_ID}" "${BUNDLE_ID}" || true
