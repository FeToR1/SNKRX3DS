package.path = "experiments/lua/?.lua;" .. package.path
local Scene = require("scene")

function love.run()
    local ok, result = pcall(function()
        -- Verify actual Box2D contacts, reflection and containment over many frames.
        local scene = Scene.new()
        local area = Scene.arena
        for _ = 1, 1200 do
            scene:update(0)
            local x, y = scene.head:getPosition()
            assert(x >= area.x + 4 and x <= area.x + area.w - 4, "head escaped horizontal walls")
            assert(y >= area.y + 4 and y <= area.y + area.h - 4, "head escaped vertical walls")
        end
        assert(scene.hits >= 1, "head never triggered a target sensor")
        assert(scene.bounces >= 4, "wall contacts did not reflect the head")
        assert(#scene.followers == Scene.followerCount, "followers were lost")
        scene:destroy()

        for _, turn in ipairs({-1, 1}) do
            scene = Scene.new()
            for _ = 1, 600 do scene:update(turn) end
            local vx, vy = scene.head:getLinearVelocity()
            assert(math.abs(math.sqrt(vx * vx + vy * vy) - Scene.speed) < 0.1, "steering changed speed")
            assert(#scene.followers == Scene.followerCount, "turning lost followers")
            scene:destroy()
        end
        return "PASS: Box2D walls, sensor callbacks, containment, steering and followers"
    end)
    local report = assert(io.open("build/lua-test-result.txt", "w"))
    report:write(ok and result or ("FAIL: " .. tostring(result)))
    report:close()
    return function() return ok and 0 or 1 end
end
