-- Small compatibility experiment inspired by SNKRX's leader/follower movement.
-- Original game code and its MIT license are in upstream/SNKRX.
local Scene = {}
Scene.__index = Scene

Scene.width, Scene.height = 480, 270
Scene.step = 1 / 60
Scene.speed = 100
Scene.turnRate = 1.66 * math.pi
Scene.spacing = 10.4
Scene.followerCount = 6
Scene.arena = {x = 16, y = 30, w = 448, h = 224}

local function fixture(world, x, y, shapeType, width, height, bodyType, data)
    local body = love.physics.newBody(world, x, y, bodyType)
    local constructor = shapeType == "circle" and love.physics.newCircleShape or love.physics.newRectangleShape
    local result
    if love.physics.newFixture then
        -- LÖVE 11.x: separate Shape and Fixture.
        local shape = shapeType == "circle" and constructor(width) or constructor(width, height)
        result = love.physics.newFixture(body, shape, 1)
    else
        -- LÖVE 12 / LOVE Potion 3: Shape also owns the fixture properties.
        result = shapeType == "circle" and constructor(body, width) or constructor(body, width, height)
        result:setDensity(1)
    end
    local setData = result.setUserData or result.setUserdata
    setData(result, data)
    return body, result
end

local function userdata(collider)
    local getData = collider.getUserData or collider.getUserdata
    return getData(collider)
end

function Scene.new()
    local self = setmetatable({angle = 0, hits = 0, bounces = 0, history = {},
        targets = {}, followers = {}, elapsed = 0}, Scene)
    love.physics.setMeter(192)
    self.world = love.physics.newWorld(0, 0, true)
    local area = Scene.arena
    local walls = {
        {area.x - 4, area.y + area.h / 2, 8, area.h + 16, "x"},
        {area.x + area.w + 4, area.y + area.h / 2, 8, area.h + 16, "x"},
        {area.x + area.w / 2, area.y - 4, area.w, 8, "y"},
        {area.x + area.w / 2, area.y + area.h + 4, area.w, 8, "y"}
    }
    for _, wall in ipairs(walls) do
        fixture(self.world, wall[1], wall[2],
            "rectangle", wall[3], wall[4], "static", {kind = "wall", axis = wall[5]})
    end
    self.head, self.headFixture = fixture(self.world, 180, 135,
        "circle", 5, nil, "dynamic", {kind = "head"})
    self.head:setFixedRotation(true)
    self.head:setBullet(true)
    self.headFixture:setRestitution(1)
    self.headFixture:setFriction(0)

    local positions = {{240, 135}, {330, 85}, {380, 190}, {140, 200}, {85, 80}, {260, 215}}
    for _, point in ipairs(positions) do
        local target = {kind = "target", x = point[1], y = point[2], touched = false}
        target.body, target.fixture = fixture(self.world, target.x, target.y,
            "circle", 9, nil, "static", target)
        target.fixture:setSensor(true)
        self.targets[#self.targets + 1] = target
    end
    self.world:setCallbacks(function(a, b)
        local first, second = userdata(a), userdata(b)
        local other
        if first.kind == "head" then other = second end
        if second.kind == "head" then other = first end
        if not other then return end
        if other.kind == "wall" then
            self.bounces = self.bounces + 1
            -- Explicit reflection also works below Box2D's restitution threshold.
            self.angle = other.axis == "x" and math.pi - self.angle or -self.angle
            self.reflected = true
        end
        if other.kind == "target" and not other.touched then
            other.touched = true
            self.hits = self.hits + 1
        end
    end)
    for i = 1, 160 do
        self.history[i] = {x = 180 - (i - 1) * Scene.speed * Scene.step, y = 135, angle = 0}
    end
    self:updateFollowers()
    return self
end

function Scene:updateFollowers()
    local traveled, nextFollower = 0, 1
    for i = 2, #self.history do
        local a, b = self.history[i - 1], self.history[i]
        local dx, dy = b.x - a.x, b.y - a.y
        local distance = math.sqrt(dx * dx + dy * dy)
        while distance > 0 and nextFollower <= Scene.followerCount and
              traveled + distance >= nextFollower * Scene.spacing do
            local fraction = (nextFollower * Scene.spacing - traveled) / distance
            self.followers[nextFollower] = {
                x = a.x + dx * fraction, y = a.y + dy * fraction, angle = b.angle
            }
            nextFollower = nextFollower + 1
        end
        traveled = traveled + distance
        if nextFollower > Scene.followerCount then break end
    end
end

function Scene:update(turn)
    self.angle = self.angle + turn * Scene.turnRate * Scene.step
    self.head:setLinearVelocity(Scene.speed * math.cos(self.angle), Scene.speed * math.sin(self.angle))
    self.reflected = false
    self.world:update(Scene.step)
    local vx, vy = self.head:getLinearVelocity()
    if self.reflected then
        self.head:setLinearVelocity(Scene.speed * math.cos(self.angle), Scene.speed * math.sin(self.angle))
    elseif vx * vx + vy * vy > 0.01 then
        self.angle = math.atan2(vy, vx)
    end
    local x, y = self.head:getPosition()
    table.insert(self.history, 1, {x = x, y = y, angle = self.angle})
    if #self.history > 256 then self.history[257] = nil end
    self:updateFollowers()
    self.elapsed = self.elapsed + Scene.step
end

function Scene:destroy()
    self.world:destroy()
end

return Scene
