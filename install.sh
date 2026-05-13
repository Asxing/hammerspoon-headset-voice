#!/usr/bin/env bash
set -euo pipefail

# 一键安装脚本：安装 Hammerspoon、备份旧配置、部署当前配置并启动。
# One-command installer: install Hammerspoon, back up old config, deploy this config and launch.

APP_NAME="Hammerspoon"
APP_PATH="/Applications/Hammerspoon.app"
HS_CLI="${APP_PATH}/Contents/Frameworks/hs/hs"
REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_INIT="${REPO_ROOT}/init.lua"
TARGET_DIR="${HOME}/.hammerspoon"
TARGET_INIT="${TARGET_DIR}/init.lua"

info() {
  printf '\033[1;34m[INFO]\033[0m %s\n' "$*"
}

warn() {
  printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2
}

fail() {
  printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2
  exit 1
}

if [[ ! -f "${SOURCE_INIT}" ]]; then
  fail "Cannot find ${SOURCE_INIT}. Run this script from the repository checkout."
fi

if [[ ! -d "${APP_PATH}" ]]; then
  if command -v brew >/dev/null 2>&1; then
    info "Hammerspoon not found. Installing with Homebrew..."
    brew install --cask hammerspoon
  else
    fail "Hammerspoon is not installed and Homebrew is unavailable. Install Hammerspoon from https://www.hammerspoon.org/ and rerun this script."
  fi
else
  info "Hammerspoon found at ${APP_PATH}."
fi

mkdir -p "${TARGET_DIR}"

if [[ -f "${TARGET_INIT}" ]]; then
  stamp="$(date +%Y%m%d_%H%M%S)"
  backup="${TARGET_INIT}.bak.${stamp}"
  cp "${TARGET_INIT}" "${backup}"
  info "Existing config backed up to ${backup}."
fi

cp "${SOURCE_INIT}" "${TARGET_INIT}"
info "Installed config to ${TARGET_INIT}."

if open -a "${APP_NAME}"; then
  info "Launched ${APP_NAME}."
else
  warn "Failed to launch ${APP_NAME}. Open it manually from /Applications."
fi

sleep 1

if [[ -x "${HS_CLI}" ]]; then
  if "${HS_CLI}" -c 'hs.reload()' >/dev/null 2>&1; then
    info "Reloaded Hammerspoon config."
  else
    warn "Could not reload through hs CLI. Use the Hammerspoon menu: Reload Config."
  fi
else
  warn "hs CLI not found. Use the Hammerspoon menu: Reload Config."
fi

cat <<'MESSAGE'

Next steps:
1. Grant Hammerspoon Accessibility permission if macOS asks.
   中文：如果系统提示，请在“系统设置 -> 隐私与安全性 -> 辅助功能”中允许 Hammerspoon。
2. Make sure Doubao Input Method is installed and enabled.
   中文：确认豆包输入法已经安装并启用。
3. Press the headset/media PLAY key once to start voice input, and press it again to stop.
   中文：按一次耳机/媒体播放键开始语音输入，再按一次结束。

MESSAGE

