#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET="$DIR/douyin-comment-cli"

if [ -f "$TARGET/cli.js" ]; then
  echo "douyin-comment-cli already installed at $TARGET"
  exit 0
fi

TMP="$(mktemp -d)"
echo "downloading CipherNoct/douyin-cli ..."
curl -sL --max-time 120 \
  "https://codeload.github.com/CipherNoct/douyin-cli/tar.gz/refs/heads/main" \
  -o "$TMP/douyin-cli.tar.gz"

mkdir -p "$TARGET"
tar -xzf "$TMP/douyin-cli.tar.gz" -C "$TARGET" --strip-components=1
rm -rf "$TMP"

cd "$TARGET"
npm install

echo
echo "installed at $TARGET"
echo "下一步："
echo "  1. cp config.example.json config.json，填写 bridge.token 与 llm"
echo "  2. node server.js"
echo "  3. Chrome 安装 Tampermonkey，导入 scripts/douyin.user.js"
echo "  4. 打开 douyin.com 并登录，运行 node cli.js my 验证"
