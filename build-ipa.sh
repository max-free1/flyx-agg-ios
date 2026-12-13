#!/usr/bin/env bash
# 在 macOS 上生成未签名 IPA（之后用 Sideloadly / AltStore 自签安装）
set -euo pipefail
cd "$(dirname "$0")"

command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate
rm -rf build Payload FlyxAgg-unsigned.ipa
xcodebuild -project FlyxAgg.xcodeproj -scheme FlyxAgg \
  -sdk iphoneos -configuration Release \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CONFIGURATION_BUILD_DIR="$PWD/build" build
mkdir -p Payload
cp -R build/FlyxAgg.app Payload/
zip -qry FlyxAgg-unsigned.ipa Payload
echo "生成：$(pwd)/FlyxAgg-unsigned.ipa"
