# Hammerspoon 耳机媒体键语音输入

[English](./README.md)

用耳机/键盘的媒体 `PLAY` 键启动和结束 macOS 输入法的语音输入。当前默认配置面向豆包输入法：先切换到豆包输入法，再模拟按下/松开右 Option 键触发语音录入。

## 功能

- 将媒体 `PLAY` 键映射为语音输入开始/结束。
- 触发前自动切换到配置的输入法。
- 使用 `idle` / `pending` / `active` 状态机，避免重复触发和过期异步回调。
- 录音期间应用、窗口或输入焦点变化时自动重置脚本状态。
- 包含按键防抖、输入法切换确认、超时释放、Hammerspoon 退出清理等稳定性保护。
- 提供一键安装脚本：可在有 Homebrew 的机器上安装 Hammerspoon，备份现有配置，安装当前配置并启动 Hammerspoon。

## 环境要求

- macOS。
- [Hammerspoon](https://www.hammerspoon.org/)。
- Homebrew 可选；如果未安装 Hammerspoon，安装脚本会优先用 Homebrew 自动安装。
- 默认需要已安装并启用豆包输入法；如果换其他输入法，请修改 `init.lua` 顶部的 `TARGET_INPUT_METHOD`。
- Hammerspoon 需要辅助功能权限。如果模拟按键无效，请到 `系统设置 -> 隐私与安全性 -> 辅助功能` 给 Hammerspoon 授权。

## 快速开始

```bash
git clone <your-repo-url> hammerspoon-headset-voice
cd hammerspoon-headset-voice
./install.sh
```

安装脚本会执行：

- 如果 `/Applications/Hammerspoon.app` 不存在，并且本机有 Homebrew，则安装 Hammerspoon。
- 将已有 `~/.hammerspoon/init.lua` 备份为 `~/.hammerspoon/init.lua.bak.<timestamp>`。
- 将本仓库的 `init.lua` 复制到 `~/.hammerspoon/init.lua`。
- 打开 Hammerspoon，并尝试 reload 当前配置。

## 核心配置

如果未来切换到其他输入法，优先修改 `init.lua` 顶部这段：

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

可以在 Hammerspoon Console 中运行下面命令查看当前输入法 ID：

```lua
hs.keycodes.currentSourceID()
```

## 工作原理

1. 在 `idle` 状态按下媒体 `PLAY` 键时，脚本记录当前 App、窗口和焦点元素，并请求切换到目标输入法。
2. 短暂延迟后，脚本轮询确认目标输入法已经生效。
3. 确认后发送右 Option 按下事件，启动语音输入，并进入 `active` 状态。
4. 再次按 `PLAY` 时发送右 Option 松开事件，并回到 `idle`。
5. 如果录音期间发生应用切换、窗口变化或输入焦点变化，豆包输入法通常已经自行结束语音输入；此时脚本只重置自己的状态，不再要求用户多按一次停止键。

## 文档

- [架构说明](./docs/ARCHITECTURE.md)
- [配置说明](./docs/CONFIGURATION.md)
- [故障排查](./docs/TROUBLESHOOTING.md)

## 许可证

MIT

