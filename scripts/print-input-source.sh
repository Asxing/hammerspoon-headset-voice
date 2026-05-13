#!/usr/bin/env bash
set -euo pipefail

# 打印当前 macOS 输入法 sourceID，方便配置 TARGET_INPUT_METHOD.sourceID。
# Print the current macOS input-source ID for TARGET_INPUT_METHOD.sourceID.

HS_CLI="/Applications/Hammerspoon.app/Contents/Frameworks/hs/hs"

if [[ ! -x "${HS_CLI}" ]]; then
  echo "hs CLI not found at ${HS_CLI}" >&2
  echo "Open Hammerspoon Console and run: hs.keycodes.currentSourceID()" >&2
  exit 1
fi

"${HS_CLI}" -c 'print(hs.keycodes.currentSourceID())'

