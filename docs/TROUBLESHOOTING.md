# Troubleshooting / 故障排查

## English

### The media key does nothing

- Confirm Hammerspoon is running.
- Reload the config from the Hammerspoon menu.
- Grant Hammerspoon Accessibility permission.
- Check Hammerspoon Console logs for the `headset` logger.

### The input method does not switch

- Verify `TARGET_INPUT_METHOD.sourceID`.
- Switch to the desired input method manually and run `scripts/print-input-source.sh`.
- Increase `SWITCH_CONFIRM_TIMEOUT` if macOS is slow to switch input sources.

### Voice input does not start

- Confirm the target input method's physical shortcut still works.
- For modifier-only shortcuts, prefer `voiceEventType = "flagsChanged"`.
- If the input method ignores synthetic events, recapture `voiceRawFlagsDown` and `voiceRawFlagsUp` on your keyboard.

### Voice input ends after switching apps or losing focus

This is expected. Doubao usually ends dictation when the active input target changes. The script resets its state in that case so the next media-key press can start a new session.

## 中文

### 媒体键没有反应

- 确认 Hammerspoon 正在运行。
- 从 Hammerspoon 菜单执行 Reload Config。
- 给 Hammerspoon 授予辅助功能权限。
- 在 Hammerspoon Console 中查看 `headset` logger 日志。

### 输入法没有切换

- 确认 `TARGET_INPUT_METHOD.sourceID` 正确。
- 手动切换到目标输入法后运行 `scripts/print-input-source.sh`。
- 如果 macOS 切换输入法较慢，可以适当增大 `SWITCH_CONFIRM_TIMEOUT`。

### 语音输入没有启动

- 先确认目标输入法的物理快捷键可以正常启动语音输入。
- 如果快捷键是纯修饰键，优先使用 `voiceEventType = "flagsChanged"`。
- 如果输入法忽略模拟事件，需要在当前键盘上重新捕获 `voiceRawFlagsDown` 和 `voiceRawFlagsUp`。

### 切换应用或失焦后语音输入结束

这是预期行为。豆包输入法通常会在输入目标变化时自行结束语音输入。脚本会同步重置自身状态，让下一次媒体键可以直接开始新的语音输入。

