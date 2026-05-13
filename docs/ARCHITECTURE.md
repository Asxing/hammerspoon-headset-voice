# Architecture / 架构说明

## English

The script has four core layers:

1. Input-method configuration: `TARGET_INPUT_METHOD` defines the target source ID and the voice shortcut event shape.
2. State machine: `idle`, `pending`, and `active` prevent duplicate operations and make asynchronous timers safe.
3. Event posting: `postVoiceKey()` sends a Right Option `flagsChanged` event with captured `rawFlags`, which is closer to a physical Right Option press than a generic key event.
4. Stability guards: app switch, focused window changes, focused element changes, mouse focus checks, debounce, timeout cleanup, and shutdown cleanup.

The most important stability decision is how focus loss is handled. During voice input, Doubao usually stops dictation as soon as the input field or frontmost app changes. The script therefore resets its own state when that happens instead of sending another key-up event later. This prevents the next media-key press from being interpreted as "stop" when the input method has already stopped.

## 中文

脚本分为四层核心逻辑：

1. 输入法配置：`TARGET_INPUT_METHOD` 定义目标输入法 ID 和语音快捷键事件形态。
2. 状态机：`idle`、`pending`、`active` 防止重复操作，并让异步 timer 可控。
3. 事件模拟：`postVoiceKey()` 使用 `flagsChanged` 加捕获到的 `rawFlags` 发送右 Option 事件，比普通 key event 更接近真实物理按键。
4. 稳定性保护：应用切换、窗口变化、焦点元素变化、鼠标焦点检查、防抖、超时清理、Hammerspoon 退出清理。

最关键的稳定性处理是失焦逻辑。语音输入过程中，如果输入框或前台 App 变化，豆包输入法通常已经自行结束语音录入。因此脚本会同步重置自身状态，而不是等下一次媒体键再发送停止事件。这样可以避免下一次按键被误判成“停止一个已经结束的录音”。

