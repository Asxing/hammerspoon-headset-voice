# Configuration / 配置说明

## English

Most users only need to edit `TARGET_INPUT_METHOD` at the top of `init.lua`.

- `name`: Display name used in alerts.
- `sourceID`: macOS input-source ID. Use `scripts/print-input-source.sh` or Hammerspoon Console with `hs.keycodes.currentSourceID()`.
- `voiceKeyCode`: Key code used by the target input method's voice shortcut.
- `voiceEventType`: Use `flagsChanged` for pure modifier keys such as Right Option.
- `voiceRawFlagsDown` / `voiceRawFlagsUp`: Captured raw modifier flags. These make synthetic modifier events more reliable for some input methods.
- `triggerMode`: Currently only `hold` is supported.

Timing knobs:

- `SWITCH_DELAY`: Delay before checking whether the requested input method became active.
- `SWITCH_CHECK_INTERVAL`: Polling interval while waiting for the input method switch.
- `SWITCH_CONFIRM_TIMEOUT`: Maximum wait time for input method switching.
- `MAX_ACTIVE_SECS`: Safety timeout that releases the voice key and resets state.
- `DEBOUNCE_SECS`: Minimum interval between handled media-key down events.
- `FOCUS_WATCH_DELAY`: Delay before enabling focus watchers after voice input starts.
- `MOUSE_FOCUS_CHECK_DELAY`: Delay after mouse down before checking whether focus changed.

## 中文

大多数情况下只需要修改 `init.lua` 顶部的 `TARGET_INPUT_METHOD`。

- `name`：弹窗中显示的输入法名称。
- `sourceID`：macOS 输入法 ID。可运行 `scripts/print-input-source.sh`，也可在 Hammerspoon Console 中执行 `hs.keycodes.currentSourceID()`。
- `voiceKeyCode`：目标输入法语音快捷键对应的 key code。
- `voiceEventType`：纯修饰键建议使用 `flagsChanged`，例如右 Option。
- `voiceRawFlagsDown` / `voiceRawFlagsUp`：捕获到的原始修饰键 flags。部分输入法对这种事件更敏感，比普通模拟按键更稳定。
- `triggerMode`：当前只支持 `hold`，即按下开始、松开结束。

时间参数：

- `SWITCH_DELAY`：请求切换输入法后，首次确认输入法是否生效前的延迟。
- `SWITCH_CHECK_INTERVAL`：等待输入法切换时的轮询间隔。
- `SWITCH_CONFIRM_TIMEOUT`：输入法切换最长等待时间。
- `MAX_ACTIVE_SECS`：最大录音时长保护，超时后释放按键并重置状态。
- `DEBOUNCE_SECS`：媒体键 down 事件的最小处理间隔，用于过滤抖动。
- `FOCUS_WATCH_DELAY`：语音输入开始后延迟启用焦点监听，避免启动过程误判。
- `MOUSE_FOCUS_CHECK_DELAY`：鼠标按下后等待焦点稳定，再判断是否失焦。

