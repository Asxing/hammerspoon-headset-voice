-- Hammerspoon Headset Voice Input
-- Hammerspoon 耳机媒体键语音输入

local eventtap = hs.eventtap
local eventTypes = hs.eventtap.event.types
local event = hs.eventtap.event
local keycodes = hs.keycodes
local axuielement = hs.axuielement
local appWatcherEvents = hs.application.watcher
local uiWatcherEvents = hs.uielement.watcher

local log = hs.logger.new("headset", "info")

-- 输入法配置入口：换输入法时优先只改这里。
-- Input method configuration: change this block first when switching IMEs.
--
-- 可在 Hammerspoon Console 中运行 hs.keycodes.currentSourceID() 查看当前输入法 ID。
-- Run hs.keycodes.currentSourceID() in Hammerspoon Console to inspect the active source ID.
local TARGET_INPUT_METHOD = {
    name = "豆包",
    sourceID = "com.bytedance.inputmethod.doubaoime.pinyin",
    voiceKeyCode = keycodes.map.rightalt or 61,
    voiceKeyName = "Right Option",
    voiceEventType = "flagsChanged", -- 纯修饰键用 flagsChanged，更接近物理按下右 Option。Use flagsChanged for pure modifier keys.
    voiceFlags = { alt = true },
    voiceRawFlagsDown = 524608, -- 物理右 Option 按下时捕获到的 rawFlags。Captured rawFlags for physical Right Option down.
    voiceRawFlagsUp = 256, -- 物理右 Option 松开时捕获到的 rawFlags。Captured rawFlags for physical Right Option up.
    triggerMode = "hold", -- 当前状态机支持 hold：按下开始，松开结束。Hold mode: down starts, up ends.
}

-- 媒体键和稳定性参数。
-- Media key and stability parameters.
local MEDIA_KEY = "PLAY"
local SWITCH_DELAY = 0.05
local SWITCH_CHECK_INTERVAL = 0.05
local SWITCH_CONFIRM_TIMEOUT = 1.0
local MAX_ACTIVE_SECS = 60
local DEBOUNCE_SECS = 0.1 -- 两次媒体键事件最小间隔，过滤耳机按键抖动。Minimum gap between media key events.
local FOCUS_WATCH_DELAY = 1.0 -- 给语音面板一点启动时间，避免把启动过程误判为失焦。Wait for the voice UI to settle.
local MOUSE_FOCUS_CHECK_DELAY = 0.08 -- 鼠标点下后等焦点稳定，再判断是否真的失焦。Check focus after mouse focus settles.
local ALERT_PREFIX = TARGET_INPUT_METHOD.name .. "语音"

-- 状态机只有三个值：idle / pending / active。
-- State machine values: idle / pending / active.
local state = "idle"
local lastPlayTime = 0 -- 上次处理媒体键 down 的时间戳。Timestamp of the last handled media-key down.
local activeAppPid = nil
local activeContext = nil
local focusWatcher = nil

-- generation 单调递增，每次启动录音 +1。
-- 所有异步回调捕获发起时的 generation，执行时对比当前值，不一致说明已过期直接丢弃。
-- generation is a monotonic guard. Async callbacks compare their captured generation
-- with the current one and silently exit when they are stale.
local generation = 0

local function triggerMode()
    return TARGET_INPUT_METHOD.triggerMode or "hold"
end

local function showStatus(message)
    hs.alert.show(ALERT_PREFIX .. " " .. message)
end

-- 停止焦点监听器，避免旧 watcher 继续结束新的录音会话。
-- Stop the focus watcher so an old watcher cannot end a newer recording session.
local function stopFocusWatcher()
    if not focusWatcher then return end

    local watcher = focusWatcher
    focusWatcher = nil
    local ok, err = pcall(function()
        watcher:stop()
    end)
    if not ok then
        log.w("FOCUS: failed to stop watcher: " .. tostring(err))
    end
end

local function clearActiveSessionContext()
    stopFocusWatcher()
    activeAppPid = nil
    activeContext = nil
end

local function safeAppPid(app)
    if not app then return nil end

    local ok, pid = pcall(function()
        return app:pid()
    end)
    if ok then return pid end
    return nil
end

-- 生成当前焦点元素的稳定标识，用于判断“是否仍在同一个输入位置”。
-- Build a stable-ish token for the focused UI element, used to detect whether
-- the user is still typing in the same target.
local function focusedElementToken(app)
    if not app then return nil end

    local okElement, appElement = pcall(function()
        return axuielement.applicationElement(app)
    end)
    if not okElement or not appElement then return nil end

    local okFocused, focusedElement = pcall(function()
        return appElement:attributeValue("AXFocusedUIElement")
    end)
    if not okFocused or not focusedElement then return nil end

    local parts = {}
    for _, attrName in ipairs({ "AXRole", "AXSubrole", "AXIdentifier", "AXTitle", "AXDescription", "AXPosition", "AXSize" }) do
        local okAttr, attrValue = pcall(function()
            return focusedElement:attributeValue(attrName)
        end)
        if okAttr and attrValue ~= nil then
            if type(attrValue) == "table" then
                if attrValue.x and attrValue.y then
                    table.insert(parts, attrName .. "=" .. tostring(attrValue.x) .. "," .. tostring(attrValue.y))
                elseif attrValue.w and attrValue.h then
                    table.insert(parts, attrName .. "=" .. tostring(attrValue.w) .. "," .. tostring(attrValue.h))
                end
            else
                table.insert(parts, attrName .. "=" .. tostring(attrValue))
            end
        end
    end

    if #parts > 0 then
        return table.concat(parts, "|")
    end

    return tostring(focusedElement)
end

-- 捕获当前前台 App、窗口和焦点元素。
-- Snapshot the frontmost app, focused window and focused element.
local function snapshotFrontContext()
    local context = {
        pid = nil,
        windowID = nil,
        focusedElement = nil,
    }

    local okApp, app = pcall(hs.application.frontmostApplication)
    if okApp and app then
        context.pid = safeAppPid(app)
        context.focusedElement = focusedElementToken(app)
    end

    local okWindow, win = pcall(hs.window.focusedWindow)
    if okWindow and win then
        local okID, windowID = pcall(function()
            return win:id()
        end)
        if okID then
            context.windowID = windowID
        end
    end

    return context
end

local function setActiveContext()
    activeContext = snapshotFrontContext()
    activeAppPid = activeContext.pid
end

-- 判断录音期间的输入上下文是否变化。
-- Detect whether the input context changed while recording.
local function activeContextChanged()
    if not activeContext then return false end

    local current = snapshotFrontContext()
    if activeContext.pid and current.pid and activeContext.pid ~= current.pid then
        return true
    end
    if activeContext.windowID and current.windowID and activeContext.windowID ~= current.windowID then
        return true
    end
    if activeContext.focusedElement and current.focusedElement and activeContext.focusedElement ~= current.focusedElement then
        return true
    end
    if activeContext.pid and not current.pid then
        return true
    end
    if activeContext.windowID and not current.windowID then
        return true
    end
    if activeContext.focusedElement and not current.focusedElement then
        return true
    end

    return false
end

local function isTargetInputMethodActive()
    return hs.keycodes.currentSourceID() == TARGET_INPUT_METHOD.sourceID
end

-- 切换到目标输入法；切换请求可能不是同步完成，后面会轮询确认。
-- Request the target input source. macOS may complete the switch asynchronously,
-- so a later polling step confirms it.
local function requestTargetInputMethod()
    local current = hs.keycodes.currentSourceID()
    if current == TARGET_INPUT_METHOD.sourceID then return true end

    log.i("INPUT SOURCE: switching from " .. tostring(current) .. " to " .. TARGET_INPUT_METHOD.sourceID)
    hs.keycodes.currentSourceID(TARGET_INPUT_METHOD.sourceID)
    return isTargetInputMethodActive()
end

-- 模拟输入法语音触发键。
-- Post the IME voice shortcut. For Right Option this uses flagsChanged + rawFlags
-- so the synthetic event is closer to the physical key event.
local function postVoiceKey(isDown)
    if triggerMode() ~= "hold" then
        log.e("CONFIG: unsupported triggerMode=" .. tostring(triggerMode()))
        return false
    end

    local direction = isDown and "DOWN" or "UP"
    log.i("POST: " .. TARGET_INPUT_METHOD.voiceKeyName .. " " .. direction)

    local ok, err = pcall(function()
        if TARGET_INPUT_METHOD.voiceEventType == "flagsChanged" then
            local keyEvent = event.newEvent()
            keyEvent:setType(eventTypes.flagsChanged)
            keyEvent:setKeyCode(TARGET_INPUT_METHOD.voiceKeyCode)
            if TARGET_INPUT_METHOD.voiceRawFlagsDown and TARGET_INPUT_METHOD.voiceRawFlagsUp then
                keyEvent:rawFlags(isDown and TARGET_INPUT_METHOD.voiceRawFlagsDown or TARGET_INPUT_METHOD.voiceRawFlagsUp)
            else
                keyEvent:setFlags(isDown and TARGET_INPUT_METHOD.voiceFlags or {})
            end
            keyEvent:post()
        else
            event.newKeyEvent(TARGET_INPUT_METHOD.voiceKeyCode, isDown):post()
        end
    end)
    if not ok then
        log.e("POST: failed to send " .. TARGET_INPUT_METHOD.voiceKeyName .. " " .. direction .. ": " .. tostring(err))
        return false
    end

    return true
end

-- 主动结束录音：发送松开事件并清理状态。
-- End recording explicitly: post the key-up event and reset session state.
local function doRelease(alertText)
    stopFocusWatcher()
    postVoiceKey(false)
    state = "idle"
    activeAppPid = nil
    activeContext = nil
    showStatus(alertText or "结束")
end

-- pending 阶段取消：常见于输入法切换失败或用户第二次按媒体键。
-- Cancel while pending, usually due to input-source failure or a second media-key press.
local function cancelPending(reason, alertText)
    if state ~= "pending" then return false end

    log.i("AUTO-CANCEL: pending, reason=" .. tostring(reason))
    generation = generation + 1
    state = "idle"
    clearActiveSessionContext()
    showStatus(alertText or "已取消")
    return true
end

local function finishBecauseContextChanged(reason, alertText)
    if cancelPending(reason, alertText) then return true end
    if state ~= "active" then return false end

    log.i("AUTO-END: active, reason=" .. tostring(reason))
    -- generation +1 让超时回调、延迟 watcher 启动等旧异步任务失效。
    -- Increment generation to invalidate timeout and delayed watcher callbacks.
    generation = generation + 1
    doRelease(alertText or "自动结束")
    return true
end

-- 录音开始后监听应用失焦、窗口变化和焦点元素变化。
-- Once recording starts, watch application/window/focused-element changes.
local function startFocusWatcher(gen)
    local okApp, app = pcall(hs.application.frontmostApplication)
    if not okApp then
        log.w("FOCUS: failed to get frontmost application: " .. tostring(app))
        return
    end

    local appPid = safeAppPid(app)
    if not app or not appPid then
        log.w("FOCUS: no frontmost application, watcher skipped")
        return
    end
    if activeAppPid and appPid ~= activeAppPid then
        finishBecauseContextChanged("frontmost app changed before focus watcher start", "切换应用自动结束")
        return
    end

    local okNew, newWatcher = pcall(function()
        return app:newWatcher(function(_, focusEvent)
            if state ~= "active" or generation ~= gen then return end
            finishBecauseContextChanged("focus event " .. tostring(focusEvent), "焦点变化自动结束")
        end)
    end)
    if not okNew or not newWatcher then
        log.w("FOCUS: failed to create watcher: " .. tostring(newWatcher))
        return
    end

    local okStart, startErr = pcall(function()
        newWatcher:start({
            uiWatcherEvents.applicationDeactivated,
            uiWatcherEvents.focusedWindowChanged,
            uiWatcherEvents.focusedElementChanged,
        })
    end)
    if not okStart then
        log.w("FOCUS: failed to start watcher: " .. tostring(startErr))
        pcall(function()
            newWatcher:stop()
        end)
        return
    end

    stopFocusWatcher()
    focusWatcher = newWatcher
    activeAppPid = appPid
    if not activeContext then
        activeContext = snapshotFrontContext()
    end
    log.i("FOCUS: watcher started for pid=" .. tostring(activeAppPid))
end

-- 输入法切换确认后进入 active，并发送 Right Option down 开始语音输入。
-- After the target input source is confirmed, enter active state and post
-- Right Option down to start voice input.
local function startActiveSession(gen)
    if state ~= "pending" or generation ~= gen then
        log.i("startActiveSession: stale gen=" .. tostring(gen) .. ", skip")
        return
    end
    if not isTargetInputMethodActive() then
        cancelPending("input source not active before voice key", "输入法切换失败")
        return
    end
    if not postVoiceKey(true) then
        cancelPending("voice key down failed", "按键触发失败")
        return
    end

    state = "active"
    if not activeContext then
        setActiveContext()
    end
    showStatus("开始")

    hs.timer.doAfter(FOCUS_WATCH_DELAY, function()
        if state == "active" and generation == gen then
            startFocusWatcher(gen)
        end
    end)

    -- 超时保护，防止异常情况下修饰键一直保持“按下”。
    -- Timeout guard to prevent the modifier key from staying logically down.
    hs.timer.doAfter(MAX_ACTIVE_SECS, function()
        if state ~= "active" or generation ~= gen then return end
        log.w("TIMEOUT: auto-releasing (gen=" .. gen .. ")")
        doRelease("超时自动结束")
    end)
end

-- 轮询确认输入法已切换，避免刚切换就发快捷键导致输入法未接收到事件。
-- Poll until the input source is active before posting the voice shortcut.
local function waitForTargetInputMethod(gen, deadline)
    if state ~= "pending" or generation ~= gen then return end

    if isTargetInputMethodActive() then
        startActiveSession(gen)
        return
    end

    if hs.timer.secondsSinceEpoch() >= deadline then
        log.w("INPUT SOURCE: switch timeout, current=" .. tostring(hs.keycodes.currentSourceID()))
        cancelPending("input source switch timeout", "输入法切换失败")
        return
    end

    hs.timer.doAfter(SWITCH_CHECK_INTERVAL, function()
        waitForTargetInputMethod(gen, deadline)
    end)
end

-- 鼠标点击后延迟检查焦点，避免在焦点还没稳定时误判。
-- After a mouse click, wait briefly for focus to settle before evaluating context.
local function scheduleMouseFocusCheck(gen)
    hs.timer.doAfter(MOUSE_FOCUS_CHECK_DELAY, function()
        if generation ~= gen then return end
        if state ~= "active" and state ~= "pending" then return end

        if activeContextChanged() then
            finishBecauseContextChanged("mouse changed focus context", "焦点变化自动结束")
        else
            log.i("MOUSE: focus context unchanged, keep state=" .. state)
        end
    end)
end

-- 启动前做必要配置校验，避免半启动状态。
-- Validate config at startup to avoid partially enabled behavior.
local function validateConfig()
    if not TARGET_INPUT_METHOD.sourceID or TARGET_INPUT_METHOD.sourceID == "" then
        log.e("CONFIG: TARGET_INPUT_METHOD.sourceID is empty")
        showStatus("配置错误")
        return false
    end
    if not TARGET_INPUT_METHOD.voiceKeyCode then
        log.e("CONFIG: TARGET_INPUT_METHOD.voiceKeyCode is empty")
        showStatus("配置错误")
        return false
    end
    if triggerMode() ~= "hold" then
        log.e("CONFIG: unsupported triggerMode=" .. tostring(triggerMode()))
        showStatus("触发模式不支持")
        return false
    end

    return true
end

-- 监听耳机/媒体播放键，用状态机把一次按键映射为开始或结束语音录入。
-- Listen to the headset/media Play key and map it to start/stop voice input.
mediaTap = eventtap.new({ eventTypes.systemDefined }, function(e)
    local sys = e:systemKey()
    if not sys or sys.key ~= MEDIA_KEY then return false end
    if sys.down ~= true then return true, {} end

    local now = hs.timer.secondsSinceEpoch()
    if now - lastPlayTime < DEBOUNCE_SECS then
        log.i(MEDIA_KEY .. ": debounced (gap=" .. string.format("%.3f", now - lastPlayTime) .. "s)")
        return true, {}
    end
    lastPlayTime = now

    hs.alert.show(MEDIA_KEY .. " state=" .. state)
    log.i(MEDIA_KEY .. " down, state=" .. state)

    if state == "idle" then
        generation = generation + 1
        local gen = generation
        state = "pending"
        setActiveContext()
        requestTargetInputMethod()

        local deadline = hs.timer.secondsSinceEpoch() + SWITCH_CONFIRM_TIMEOUT
        hs.timer.doAfter(SWITCH_DELAY, function()
            waitForTargetInputMethod(gen, deadline)
        end)

    elseif state == "pending" then
        log.i(MEDIA_KEY .. ": pending -> cancelled")
        cancelPending("media key pressed while pending")

    elseif state == "active" then
        log.i(MEDIA_KEY .. ": active -> idle")
        -- generation +1 让超时回调、延迟 watcher 启动等旧异步任务失效。
        -- Increment generation to invalidate timeout and delayed watcher callbacks.
        generation = generation + 1
        doRelease()
    end

    return true, {}
end)

-- 应用切换保护：如果录音期间切到其他 App，则豆包通常已经自行结束语音输入。
-- App-switch guard: when focus leaves the original app, Doubao normally ends
-- voice input by itself, so we only reset script state and avoid requiring a
-- second media-key press.
appSwitchWatcher = appWatcherEvents.new(function(appName, appEvent, app)
    if state ~= "active" and state ~= "pending" then return end
    if not activeAppPid or not app then return end

    local appPid = safeAppPid(app)
    if not appPid then return end

    if appEvent == appWatcherEvents.deactivated and appPid == activeAppPid then
        finishBecauseContextChanged("application deactivated: " .. tostring(appName), "切换应用自动结束")
    elseif appEvent == appWatcherEvents.activated and appPid ~= activeAppPid then
        finishBecauseContextChanged("application activated: " .. tostring(appName), "切换应用自动结束")
    end
end)

-- 鼠标导致的焦点变化保护。
-- Mouse-driven focus-change guard.
focusLossTap = eventtap.new({
    eventTypes.leftMouseDown,
    eventTypes.rightMouseDown,
    eventTypes.otherMouseDown,
}, function()
    if state == "active" or state == "pending" then
        scheduleMouseFocusCheck(generation)
    end
    return false
end)

-- Hammerspoon 退出/重载时做清理，避免留下卡住的 Right Option 状态。
-- Cleanup on Hammerspoon shutdown/reload to avoid a stuck Right Option state.
hs.shutdownCallback = function()
    if state == "active" then
        log.i("CLEANUP: releasing stuck " .. TARGET_INPUT_METHOD.voiceKeyName)
        postVoiceKey(false)
    end
    generation = generation + 1
    state = "idle"
    clearActiveSessionContext()
end

if validateConfig() then
    mediaTap:start()
    appSwitchWatcher:start()
    focusLossTap:start()
    log.i("Headset " .. MEDIA_KEY .. " -> " .. ALERT_PREFIX .. " mapper started")
    showStatus("快捷键已启动")
end
