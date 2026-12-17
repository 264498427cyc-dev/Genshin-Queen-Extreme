-- 罗技 G102 | 六命女皇 113 双 3AS 收尾版 | 每组 1200 ms
-- 4  长 E → Q → 公共段        28 次左键，14.830 秒
-- 5  长 E → E3 → Q → 公共段   28 次左键，16.560 秒
-- 两套均为 12 次右键冲刺和两组 W 连点，末次右键按住 100 ms，松开后等 100 ms。
-- 侧键 5 运行 ee3q，侧键 4 运行 eq。两键共用下方模式。
-- 如需对调两键，只交换下行的两个名称。每次只启用一份脚本。
local BINDINGS = { [5] = "ee3q", [4] = "eq" }

-- "hold"   按住运行，松开停止。
-- "toggle" 按一次启动，再按同一侧键停止。
-- 两种模式都只执行一遍。中断后再启动，从第 1 步开始。
local TRIGGER_MODE = "hold"

-- 收尾两组 3AS 专用。首击按住 105 ms，松开等待 120 ms 为提速版，205 ms 为 XML 版。
local FIRST_RELEASE_MS = 120

-- 测试参数，单位为毫秒。两个 AS 参数只影响 10 次单击接冲刺。
local AS_A_TO_DASH_MS = 75
local AS_DASH_TO_A_MS = 280
local W_TAPS = 7             -- 每个 3AW 结束时点按 W 的次数
local W_INTERVAL_MS = 20     -- 每次 W 后都等 20 ms，包括第七次
local E2_WAIT_MS = 400       -- 二段 E 后接三次 AS，第一组 AS 在此等待结束时开始

-- toggle 模式松开确认时间（毫秒）。0 可识别快速再次按下。
local TOGGLE_RELEASE_STABLE_MS = 0

-- 启动时等待侧键状态同步的上限（毫秒）。
local TRIGGER_SYNC_TIMEOUT_MS = 50

-- ========================================================================

-- 两套共用 Q 后的全部动作，侧键 5 在 Q 前释放一次三级 E。
local openings = {
    eq = {"longE", "Q"},
    ee3q = {"longE", "E3", "Q"}
}
local followUp = {
    "AS", "AS", "3AW",
    "AS", "AS", "3AE1",
    "AS", "AS", "3AE2",
    "AS", "AS", "AS", "3AW",  -- 第四组多一次 AS
    "AS", "3AS", "3AS"  -- 收尾：A闪 → AAA闪 → AAA闪
}

-- 每项为 {动作, 动作后等待毫秒数}。+ 表示按下，- 表示松开。
-- AS 为左键接右键。3AW 保留原来的 250 / 380 / 600，随后连续点按 W。
-- 3A、3AE1、3AE2 保留 225 / 420 / 410 的三击节奏。
local parts = {
    -- 女皇3段e.xml 中的三级 E。按下 30 ms，松开后等待 1700 ms 再放 Q。
    ["E3"] = {{"+e", 30}, {"-e", 1700}},
    ["AS"] = {{"LMB", AS_A_TO_DASH_MS}, {"RMB", AS_DASH_TO_A_MS}},
    ["3AW"] = {{"LMB", 250}, {"LMB", 380}, {"LMB", 600}},
    ["longE"] = {{"+e", 310}, {"-e", 610}},
    ["Q"] = {{"q", 2010}},
    ["3A"] = {{"LMB", 225}, {"LMB", 420}, {"LMB", 410}},
    -- 每组 3AS 均显式按下和松开。每对数值依次表示按住和松开后的等待。
    ["3AS"] = {
        {"LD", 105}, {"LU", FIRST_RELEASE_MS},
        {"LD", 105}, {"LU", 300},
        {"LD", 245}, {"LU", 125},
        {"RD", 100}, {"RU", 100}
    },
    ["3AE1"] = {{"LMB", 225}, {"LMB", 420}, {"LMB", 410}, {"e", 700}},
    ["3AE2"] = {{"LMB", 225}, {"LMB", 420}, {"LMB", 410}, {"e", E2_WAIT_MS}},
}

for i = 1, W_TAPS do
    local part = parts["3AW"]
    part[#part + 1] = {"w", W_INTERVAL_MS}
end

-- 在加载时把组件展开成单步动作，组件之间不插入等待。
local function expand(opening)
    local steps = {}
    local function append(combo)
        for i = 1, #combo do
            local part = parts[combo[i]]
            for j = 1, #part do steps[#steps + 1] = part[j] end
        end
    end
    append(opening)
    append(followUp)
    return steps
end
local sequences = {eq = expand(openings.eq), ee3q = expand(openings.ee3q)}
local running = false
local currentStep = 0
local heldKey = nil
local heldMouse = nil
local POLL_MS = 5

-- 停止、正常结束、捕获异常或配置停用时，释放脚本尚未松开的键。
local function releaseMouse()
    if heldMouse then
        ReleaseMouseButton(heldMouse)
        heldMouse = nil
    end
end

local function releaseHeldInputs()
    releaseMouse()
    if heldKey then
        ReleaseKey(heldKey)
        heldKey = nil
    end
end

local function sendAction(action)
    if action == "LD" or action == "RD" then
        heldMouse = action == "LD" and 1 or 3
        PressMouseButton(heldMouse)
    elseif action == "LU" or action == "RU" then
        releaseMouse()
    elseif action == "LMB" then
        PressAndReleaseMouseButton(1)
    elseif action == "RMB" then
        PressAndReleaseMouseButton(3)
    elseif action == "+e" then
        heldKey = "e"
        PressKey(heldKey)
    elseif action == "-e" then
        releaseHeldInputs()
    else
        PressAndReleaseKey(action)
    end
end

-- 侧键事件与物理键状态可能有短暂时间差，最多等 50 ms 确认启动。
local function syncButton(button)
    local start = GetRunningTime()
    while not IsMouseButtonPressed(button) do
        if GetRunningTime() - start >= TRIGGER_SYNC_TIMEOUT_MS then
            return false
        end
        Sleep(1)
    end
    return true
end

local function runOnce(button, steps)
    local armed = false
    local releasedAt = nil

    -- 在每个动作前和等待期间读取侧键，长按启动键不会被当成第二次按下。
    local function shouldStop(now)
        local down = IsMouseButtonPressed(button)
        if TRIGGER_MODE == "hold" then return not down end
        if armed then return down end
        if down then
            releasedAt = nil
        else
            releasedAt = releasedAt or now
            if now - releasedAt >= TOGGLE_RELEASE_STABLE_MS then
                armed = true
            end
        end
        return false
    end

    -- 每次 WAITMS 从上一个动作发出后单独计时，不用前一步的耗时抵扣。
    -- 分段等待只用于检查侧键。原宏中连续的动作之间不调用 Sleep。
    for i = 1, #steps do
        if shouldStop(GetRunningTime()) then return false end
        currentStep = i
        sendAction(steps[i][1])
        local ms = steps[i][2]
        if ms > 0 then
            local start = GetRunningTime()
            while true do
                local now = GetRunningTime()
                if shouldStop(now) then return false end
                local remaining = ms - (now - start)
                if remaining <= 0 then break end
                Sleep(remaining < POLL_MS and remaining or POLL_MS)
            end
        end
    end
    return true
end

-- 只响应绑定的侧键。运行中由 runOnce 检查原启动键，不并行执行两套。
function OnEvent(event, arg)
    if event == "PROFILE_DEACTIVATED" then
        releaseHeldInputs()
        return
    end
    if event == "PROFILE_ACTIVATED" then
        OutputLogMessage("[六命女皇 113] 5 = %s, 4 = %s, %s\n", BINDINGS[5], BINDINGS[4], TRIGGER_MODE)
        return
    end
    if running or event ~= "MOUSE_BUTTON_PRESSED" then return end
    local name = BINDINGS[arg]
    if not name then return end
    if TRIGGER_MODE ~= "hold" and TRIGGER_MODE ~= "toggle" then
        OutputLogMessage("[六命女皇 113] TRIGGER_MODE 只能填写 hold 或 toggle。\n")
        return
    end
    if not syncButton(arg) then return end

    running = true
    currentStep = 0
    OutputLogMessage("[113-1200 %s] 侧键 %d 启动。\n", name, arg)
    local started = GetRunningTime()
    local ok, completed
    if pcall then
        ok, completed = pcall(runOnce, arg, sequences[name])
    else
        ok, completed = true, runOnce(arg, sequences[name])
    end
    releaseHeldInputs()
    if not ok then
        OutputLogMessage("[113-1200 %s] 第 %d 步出错，%s\n", name, currentStep, tostring(completed))
    elseif completed then
        OutputLogMessage("[113-1200 %s] 完成，脚本耗时 %d ms。\n", name, GetRunningTime() - started)
    else
        OutputLogMessage("[113-1200 %s] 第 %d 步停止。\n", name, currentStep)
        if TRIGGER_MODE == "toggle" then
            while IsMouseButtonPressed(arg) do Sleep(POLL_MS) end
        end
    end
    running = false
end
