local Scene = require("scene")
local scene, physicsError, probeError
local paused, accumulator = false, 0
local saveStatus, saveCount = "B: test save", 0
local updateMs = 0
local joystick
local frames, drewTop, drewBottom = 0, false, false
local colors = {{0.25, 0.7, 1}, {0.35, 0.85, 0.45}, {1, 0.75, 0.25},
                {0.8, 0.4, 1}, {1, 0.4, 0.4}, {0.4, 0.85, 0.85}}

local function writeStatus(stage)
    local report = table.concat({stage, "physics=" .. (scene and "OK" or tostring(physicsError)),
        "frames=" .. frames, "top=" .. tostring(drewTop), "bottom=" .. tostring(drewBottom),
        "bounces=" .. (scene and scene.bounces or 0), "hits=" .. (scene and scene.hits or 0)}, "\n")
    pcall(love.filesystem.write, "runtime-status.txt", report .. "\n")
end

local function restart()
    if scene then scene:destroy(); scene = nil end
    local ok, result = pcall(Scene.new)
    if ok then scene, physicsError = result, nil
    else physicsError = tostring(result) end
    accumulator, paused = 0, false
end

local function saveProbe()
    local ok, result = pcall(function()
        local value = tostring(saveCount + 1)
        local written, reason = love.filesystem.write("probe.txt", value)
        assert(written, reason)
        assert(love.filesystem.read("probe.txt") == value, "read-back mismatch")
        return tonumber(value)
    end)
    if ok then
        saveCount, saveStatus = result, "Save OK #" .. result
    else
        saveStatus, probeError = "Save FAILED", tostring(result)
    end
end

function love.load()
    if love.graphics.set3D then love.graphics.set3D(false) end
    love.graphics.setFont(love.graphics.newFont(12))
    love.graphics.setBackgroundColor(0.045, 0.05, 0.065)
    local sticks = love.joystick.getJoysticks()
    joystick = sticks[1]
    restart()
    -- No temporary Canvas: releasing one during LOVE Potion's open frame
    -- causes a native citro3d panic, which Lua pcall cannot catch.
    local readOK, saved = pcall(love.filesystem.read, "probe.txt")
    if readOK and tonumber(saved) then
        saveCount = tonumber(saved)
        saveStatus = "Loaded save #" .. saveCount
    end
    writeStatus("loaded")
end

local function steering()
    if joystick and joystick:isConnected() then
        if joystick:isGamepadDown("dpleft") then return -1 end
        if joystick:isGamepadDown("dpright") then return 1 end
        local axis = joystick:getGamepadAxis("leftx")
        if math.abs(axis) > 0.2 then return axis end
    end
    -- Allows the same prototype to run in desktop LÖVE.
    if love.keyboard and love.keyboard.isDown then
        if love.keyboard.isDown("left", "f") then return -1 end
        if love.keyboard.isDown("right", "h") then return 1 end
    end
    return 0
end

function love.update(dt)
    local started = love.timer.getTime()
    if scene and not paused then
        accumulator = accumulator + math.min(dt, 0.25)
        local turn = steering()
        while accumulator >= Scene.step do
            scene:update(turn)
            accumulator = accumulator - Scene.step
        end
    end
    updateMs = updateMs * 0.9 + (love.timer.getTime() - started) * 1000 * 0.1
    frames = frames + 1
    if frames == 120 or frames == 600 then writeStatus("running") end
end

function love.gamepadpressed(_, button)
    if button == "a" then paused = not paused end
    if button == "b" then saveProbe() end
    if button == "start" then restart() end
    if button == "back" then love.event.quit() end
end

function love.keypressed(key)
    if key == "a" or key == "space" then paused = not paused end
    if key == "s" then saveProbe() end
    if key == "m" or key == "r" then restart() end
    if key == "n" or key == "escape" then love.event.quit() end
end

function love.touchpressed(_, x, y)
    if y >= 200 and y <= 228 then
        if x >= 12 and x <= 152 then paused = not paused end
        if x >= 168 and x <= 308 then restart() end
    end
end

function love.mousepressed(x, y, button)
    if button == 1 and not love._console and y >= 260 then
        love.touchpressed(0, x, y - 260)
    end
end

local function border(width, color)
    love.graphics.setColor(color[1], color[2], color[3])
    love.graphics.rectangle("fill", 0, 0, width, 3)
    love.graphics.rectangle("fill", 0, 237, width, 3)
    love.graphics.rectangle("fill", 0, 0, 3, 240)
    love.graphics.rectangle("fill", width - 3, 0, 3, 240)
end

local function unit(x, y, angle, size, color)
    love.graphics.push()
    love.graphics.translate(x, y)
    love.graphics.rotate(angle)
    love.graphics.setColor(color[1], color[2], color[3])
    love.graphics.rectangle("fill", -size / 2, -size / 2, size, size)
    love.graphics.pop()
end

local function drawTop()
    border(400, {0.2, 0.85, 1})
    love.graphics.push()
    love.graphics.translate(0, 7.5)
    love.graphics.scale(5 / 6, 5 / 6)
    love.graphics.setColor(0.9, 0.92, 0.95)
    love.graphics.print("SNKRX - LUA / BOX2D PROTOTYPE", 16, 7)
    local area = Scene.arena
    love.graphics.setColor(0.09, 0.1, 0.13)
    love.graphics.rectangle("fill", area.x, area.y, area.w, area.h)
    love.graphics.setColor(0.22, 0.25, 0.3)
    love.graphics.rectangle("line", area.x, area.y, area.w, area.h)
    if scene then
        for _, target in ipairs(scene.targets) do
            if target.touched then love.graphics.setColor(0.35, 0.85, 0.45)
            else love.graphics.setColor(0.7, 0.25, 0.25) end
            love.graphics.circle("line", target.x, target.y, 9)
        end
        for i = #scene.followers, 1, -1 do
            local follower = scene.followers[i]
            unit(follower.x, follower.y, follower.angle, 8, colors[i])
        end
        local x, y = scene.head:getPosition()
        unit(x, y, scene.angle, 10, {0.96, 0.97, 1})
        if paused then
            love.graphics.setColor(1, 0.8, 0.2)
            love.graphics.print("PAUSED", 208, 118)
        end
    else
        love.graphics.setColor(1, 0.4, 0.4)
        love.graphics.printf("Physics failed:\n" .. (physicsError or "unknown"), 28, 65, 420)
    end
    love.graphics.pop()
end

local function drawBottom()
    border(320, {1, 0.8, 0.2})
    love.graphics.setColor(0.95, 0.96, 1)
    love.graphics.print("LUA COMPATIBILITY TEST", 12, 10)
    love.graphics.print("Physics: " .. (scene and "Box2D OK" or "FAILED"), 12, 30)
    love.graphics.print("Targets: " .. (scene and scene.hits or 0) .. "/6   Bounces: " ..
        (scene and scene.bounces or 0), 12, 48)
    love.graphics.print(string.format("FPS: %d   Update: %.2f ms", love.timer.getFPS(), updateMs), 12, 66)
    love.graphics.print(string.format("Lua heap: %.0f KB", collectgarbage("count")), 12, 84)
    love.graphics.print(saveStatus, 12, 102)
    love.graphics.setColor(0.65, 0.72, 0.8)
    love.graphics.print("Turn: D-pad / Circle Pad (F/H, arrows)", 12, 124)
    love.graphics.print("A: pause   B: save probe", 12, 142)
    love.graphics.print("START: reset   SELECT: exit", 12, 160)
    if probeError then
        love.graphics.setColor(1, 0.45, 0.4)
        love.graphics.printf(probeError, 12, 178, 296)
    end
    love.graphics.setColor(0.15, 0.2, 0.27)
    love.graphics.rectangle("fill", 12, 200, 140, 28)
    love.graphics.rectangle("fill", 168, 200, 140, 28)
    love.graphics.setColor(1, 1, 1)
    love.graphics.print(paused and "RESUME" or "PAUSE", 44, 206)
    love.graphics.print("RESET", 210, 206)
end

function love.draw(screen)
    if screen == "bottom" then
        drawBottom()
        drewBottom = true
    elseif screen then
        drawTop()
        drewTop = true
    else
        -- Desktop preview: native screen sizes stacked in one window.
        drawTop()
        love.graphics.push()
        love.graphics.translate(0, 260)
        drawBottom()
        love.graphics.pop()
        drewTop, drewBottom = true, true
    end
end
