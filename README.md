# Hammerspoon Headset Voice Input

[中文说明](./README.zh-CN.md)

Use a headset/media `PLAY` key to start and stop voice input in a target macOS input method. The default configuration is tuned for Doubao Input Method and triggers its voice dictation shortcut by simulating Right Option.

## Features

- Maps the media `PLAY` key to voice input start/stop.
- Switches to the configured input method before triggering voice input.
- Uses a small state machine (`idle` / `pending` / `active`) to avoid duplicate or stale events.
- Automatically resets script state when the focused app, window, or input field changes.
- Adds debounce, input-source confirmation, timeout cleanup, and Hammerspoon shutdown cleanup.
- Includes a one-command installer that installs Hammerspoon when Homebrew is available, backs up the existing config, installs this config, and launches Hammerspoon.

## Requirements

- macOS.
- [Hammerspoon](https://www.hammerspoon.org/).
- Homebrew is optional but recommended for automatic Hammerspoon installation.
- Doubao Input Method installed and enabled, unless you change `TARGET_INPUT_METHOD` in `init.lua`.
- Hammerspoon needs Accessibility permission. If macOS blocks synthetic key events, grant permission in `System Settings -> Privacy & Security -> Accessibility`.

## Quick Start

```bash
git clone <your-repo-url> hammerspoon-headset-voice
cd hammerspoon-headset-voice
./install.sh
```

The installer will:

- Install Hammerspoon via Homebrew when `/Applications/Hammerspoon.app` is missing.
- Back up an existing `~/.hammerspoon/init.lua` to `~/.hammerspoon/init.lua.bak.<timestamp>`.
- Copy this repository's `init.lua` to `~/.hammerspoon/init.lua`.
- Open Hammerspoon and try to reload the config.

## Main Configuration

Edit this block at the top of `init.lua` when switching to another input method:

```lua
local TARGET_INPUT_METHOD = {
    name = "豆包",
    sourceID = "com.bytedance.inputmethod.doubaoime.pinyin",
    voiceKeyCode = keycodes.map.rightalt or 61,
    voiceKeyName = "Right Option",
    voiceEventType = "flagsChanged",
    voiceFlags = { alt = true },
    voiceRawFlagsDown = 524608,
    voiceRawFlagsUp = 256,
    triggerMode = "hold",
}
```

Find the active input-source ID from Hammerspoon Console:

```lua
hs.keycodes.currentSourceID()
```

## How It Works

1. When the media `PLAY` key is pressed in `idle`, the script snapshots the current app/window/focused element and requests the target input method.
2. After a short delay, it confirms the target input method is active.
3. It posts a Right Option down event to start voice input and enters `active`.
4. A second `PLAY` press posts Right Option up and returns to `idle`.
5. If the app/window/focused element changes during recording, the script assumes the input method has already ended voice input and resets its own state, so the next `PLAY` press starts a new session instead of trying to stop an already-ended session.

## Documentation

- [Architecture](./docs/ARCHITECTURE.md)
- [Configuration](./docs/CONFIGURATION.md)
- [Troubleshooting](./docs/TROUBLESHOOTING.md)

## License

MIT

