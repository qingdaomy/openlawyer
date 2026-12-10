#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET="$DIR/douyin-open-cli"

if [ -d "$TARGET/bin" ]; then
  echo "douyin-open-cli already installed at $TARGET"
  exit 0
fi

git clone --depth 1 https://github.com/xqe-bkflda/douyinopencli-reimplement.git "$TARGET"
echo "installed at $TARGET"
echo "下一步：在 OpenLawyer 设置 → 自动化 → 抖音 → 扫码登录"
