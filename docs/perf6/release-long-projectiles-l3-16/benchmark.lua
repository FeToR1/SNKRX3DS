-- Test build only: use its own save identity and keep the first hero alive so
-- enemy timings aren't cut short by a game-over screen.
local B = {stage = 'menu', draws = 0, samples = {}, enemyFrames = 0, enemyTarget = 16, sampleFrames = 6000, heroTarget = 4}
function B.report(status)
  local lines = {status, 'stage=' .. B.stage, 'draws=' .. B.draws,
    'heroes=' .. B.heroTarget, 'roster=' .. (B.roster or 'not-purchased'), 'arena-level='..tostring(B.actualStage or 'not-entered'),
    'simulation-steps='..tostring(B.combatFrame and frame-B.combatFrame or 0)}
  local p6=package.loaded.perf6
  if p6 then
    lines[#lines+1]='native-particles-created='..tostring(p6.created)
    lines[#lines+1]='native-particles-materialized='..tostring(p6.migrated)
  end
  for name, row in pairs(B.samples) do
    lines[#lines + 1] = string.format('%s: %.2f fps; frames=%d; enemies=%d; min-fps=%d; steps=%.2f; min-heroes=%d; max-objects=%d',
      name, row.count/math.max(row.elapsed, 0.000001), row.count, row.maxEnemies, row.minFPS,
      row.steps/math.max(row.count, 1), row.minHeroes, row.maxObjects)
  end
  require('metrics').report()
  local profile = require('profile')
  if profile.enabled then profile.frames = B.enemyFrames; profile.report() end
  love.filesystem.write('benchmark.txt', table.concat(lines, '\n') .. '\n')
end
B.rosterType = 'projectiles'
B.unitLevel = 3
B.arenaLevel = 3
B.sampleSteps = 6000
function B.install()
  local load, update = love.load, love.update
  local present=love.graphics.present
  love.graphics.present=function(...)
    present(...)
    if B.finish then
      -- Include the last completed presentation in equal-step measurements.
      local m=require('metrics');local c=m.last.counts
      if m.enabled and c then m.sample(c[1],c[2],c[3],c[4],c[5]) end
      B.report('complete');love.event.quit()
    end
  end
  function love.load(...)
    love.math.setRandomSeed(327)
    load(...)
    if system then system.load_run = function() return {} end end
    B.report('running')
  end
  function love.update(dt)
    update(dt)
    local ok, errorText = xpcall(function()
      B.draws = B.draws + 1
      local steps = frame - (B.previousFrame or frame)
      B.previousFrame = frame
      local current = main and main.current
      if not current then return end
      if B.stage == 'menu' and B.draws >= 90 then
        current.arena_run_button:action()
        B.stage = 'transition'
      elseif current.name == 'buy_screen' and B.stage == 'transition' then
        B.stage, B.shopStart = 'shop', B.draws
      elseif B.stage == 'shop' and B.draws > B.shopStart + 60 then
        if B.sampleSteps>0 then random=Random(327) end
        if B.heroTarget == 1 and B.rosterType == 'classic' and B.unitLevel == 1 then
          B.roster = current.cards[1].unit
          assert(current:buy(B.roster, 1), 'Could not buy first hero')
        else
          -- The same three attacking heroes in both archives. Extra gold is
          -- confined to this isolated test build and goes through the real shop.
          gold = 100
          local roster = B.rosterType == 'projectiles' and {'wizard', 'archer', 'scout', 'cannoneer'} or
            B.rosterType == 'colors' and {'archer', 'scout', 'engineer', 'swordsman'} or {'vagrant', 'swordsman', 'archer', 'scout'}
          local bought = {}
          for i = 1, B.heroTarget do
            for copy = 1, B.unitLevel == 3 and 9 or 1 do
              assert(current:buy(roster[i], i), 'Could not buy ' .. roster[i])
            end
            bought[i] = roster[i]
          end
          B.roster = table.concat(bought, ',')
        end
        assert(#current.units == B.heroTarget, 'Unexpected party size')
        for _,unit in ipairs(current.units) do assert(unit.level==B.unitLevel,'Unexpected hero level') end
        if B.sampleSteps>0 then random=Random(327) end
        current.level = 3
        input.keyboard_state['return'] = true
        B.stage = 'enter-arena'
      elseif current.name == 'arena' then
        input.keyboard_state['return'] = false
        input.keyboard_state.a = true
        B.stage = 'arena'
        if not B.arenaStart then
          assert(current.level==B.arenaLevel,'Unexpected arena level')
          B.actualStage=current.level;B.arenaStart = B.draws;B.arenaSimulationStart=frame
        end
        if current.player then
          for _, unit in ipairs(current.player:get_all_units()) do unit.hp = 1000000 end
        end
        local settled=B.sampleSteps>0 and frame>B.arenaSimulationStart+30 or B.sampleSteps==0 and B.draws>B.arenaStart+30
        if settled then
          if not B.combatStarted then
            B.combatStarted = true
            B.combatFrame=frame
            local profile = require('profile')
            if profile.enabled then profile.totals = {}; profile.phase = 'combat' end
          end
          -- Controlled load: retain at least eight enemies, using real AI,
          -- collisions, attacks and hit effects. Production builds do not do this.
          local enemies = current.main:get_objects_by_classes(current.enemies)
          for i = #enemies + 1, B.enemyTarget do
            -- All fixture spawns lie inside the unchanged arena, including 32 enemies.
            Seeker{group = current.main, x = current.x1 + 28 + ((i-1)%8)*44,
              y = current.y1 + 30 + (math.floor((i-1)/8)%4)*46, level = current.level}
          end
        end
      end
      if current.name == 'arena' or B.stage == 'menu' or B.stage == 'shop' then
        local enemies = current.enemies and #current.main:get_objects_by_classes(current.enemies) or 0
        local name = current.name == 'arena' and (B.combatStarted and 'arena-enemies' or 'arena-empty') or current.name
        if B.sampleSteps>0 and B.combatFrame==frame then name='arena-empty' end
        local row = B.samples[name]
        if not row then row = {count = 0, elapsed = 0, maxEnemies = 0, minFPS = 1000, steps = 0, minHeroes = 1000, maxObjects = 0}; B.samples[name] = row end
        -- Ignore startup and let each phase settle before collecting timings.
        if B.draws > 30 then
          row.count, row.elapsed = row.count + 1, row.elapsed + dt
          row.maxEnemies = math.max(row.maxEnemies, enemies)
          row.steps = row.steps + steps
          row.minHeroes = math.min(row.minHeroes, current.player and #current.player:get_all_units() or 0)
          local objects = 0
          for _, group in ipairs({'main', 'effects', 'floor', 'post_main', 'ui'}) do
            if current[group] then objects = objects + #current[group].objects end
          end
          row.maxObjects = math.max(row.maxObjects, objects)
          local projectiles = 0
          for _, class in ipairs({Projectile, EnemyProjectile}) do
            projectiles = projectiles + #(current.main.objects.by_class[class] or {})
          end
          require('metrics').sample(name, enemies, objects, projectiles, current.effects and #current.effects.objects or 0)
          local fps = love.timer.getFPS()
          if fps > 0 then row.minFPS = math.min(row.minFPS, fps) end
          if name == 'arena-enemies' then B.enemyFrames = B.enemyFrames + 1 end
        end
      end
      -- Writing to emulated SD every few frames distorts the measurements.
      if B.sampleSteps>0 then
        if B.combatFrame and frame-B.combatFrame>=B.sampleSteps then B.finish=true end
        assert(B.finish or B.draws<B.sampleFrames+1000,'Equal-step fixture timed out')
      elseif B.enemyFrames >= B.sampleFrames or B.draws >= B.sampleFrames + 1000 then B.report('complete'); love.event.quit() end
    end, debug.traceback)
    if not ok then B.report('failed: ' .. errorText); love.event.quit(1) end
  end
end
return B
