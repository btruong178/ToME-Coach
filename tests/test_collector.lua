-- [Overview] Test ToME Coach's snapshot collector with simulated game state.
-- The suite reports each result and continues after a failed test.

local COLLECTOR_PATH = "tome-coach/data/collector.lua"

-- [Helper] Calculate the distance between two map cells.
local function distance(from_x, from_y, to_x, to_y)
  return math.sqrt((from_x - to_x) ^ 2 + (from_y - to_y) ^ 2)
end

-- [Helper] Load a fresh collector with isolated engine globals.
local function load_collector(environment)
  local entry = assert(loadfile(COLLECTOR_PATH))
  environment = environment or { core = { fov = { distance = distance } } }
  setfenv(entry, setmetatable(environment, { __index = _G }))
  return entry()
end

-- [Helper] Find a private collector function by its Lua upvalue name.
local function get_local_function(owner, expected_name)
  local index = 1
  while true do
    local name, value = debug.getupvalue(owner, index)
    if not name then
      error("Missing local helper: " .. expected_name)
    end
    if name == expected_name then
      assert(type(value) == "function", expected_name .. " is not a function")
      return value
    end
    index = index + 1
  end
end

-- [Helper] Build an encounter with a pet, hidden enemies, and a partially visible hazard.
local function create_scenario()
  -- [Player] Set up stamina, learned talents, and an active confusion effect.
  local player = {
    name = "Fixture",
    uid = 1,
    level = 7,
    x = 1,
    y = 1,
    life = 220,
    max_life = 270,
    stamina = 100,
    max_stamina = 138,
    descriptor = { subrace = "Cornac", subclass = "Berserker" },
    talents = { T_HEAL = 2, T_ATTACK = 4 },
    talents_cd = { T_ATTACK = 3 },
    talents_def = {
      T_HEAL = { name = "Heal", mode = "activated", type = { "technique/test" } },
      T_ATTACK = { name = "Attack", mode = "activated", type = { "technique/test" }, range = 1 },
    },
    tmp = { EFF_CONFUSED = { dur = 3, power = 50 } },
    tempeffect_def = {
      EFF_CONFUSED = {
        name = "CONFUSED",
        desc = "Confusion",
        type = "mental",
        status = "detrimental",
      },
    },
    resources_def = {
      {
        short_name = "stamina",
        getFunction = "getStamina",
        getMinFunction = "getMinStamina",
        getMaxFunction = "getMaxStamina",
      },
    },
  }

  -- [Helper] Return the player's current stamina.
  function player:getStamina()
    return self.stamina
  end

  -- [Helper] Return zero as the minimum stamina.
  function player:getMinStamina()
    return 0
  end

  -- [Helper] Return the player's stamina limit.
  function player:getMaxStamina()
    return self.max_stamina
  end

  -- [Helper] Use the learned level as the effective talent level.
  function player:getTalentLevel(talent_id)
    return self.talents[talent_id]
  end

  -- [Helper] Return the talent range or a one-tile default.
  function player:getTalentRange(talent_definition)
    return talent_definition.range or 1
  end

  local perception_calls = 0

  -- [Helper] Count and reject fresh perception checks.
  function player:canSee()
    perception_calls = perception_calls + 1
    error("collector must not call canSee")
  end

  -- [Actors] Include a visible enemy, a stealthed enemy, an unseen enemy, and a pet.
  local visible_enemy = {
    name = "Visible enemy",
    uid = 2,
    x = 2,
    y = 1,
    life = 70,
    max_life = 90,
    talents = { T_BOLT = 3 },
    talents_def = { T_BOLT = { name = "Bolt", mode = "activated" } },
    talents_cd = { T_BOLT = 5 },
    -- [Helper] Simulate a hostile reaction to the player.
    reactionToward = function()
      return -100
    end,
  }

  local stealthed_enemy = {
    name = "Hidden enemy",
    uid = 3,
    x = 3,
    y = 1,
    life = 50,
    max_life = 50,
    stealth = 5,
  }

  local unseen_enemy = { name = "Unseen enemy", uid = 4, x = 4, y = 1 }

  local pet = {
    name = "Pet",
    uid = 5,
    x = 1,
    y = 2,
    life = 40,
    max_life = 40,
    summon_time = 5,
    summoner = player,
    -- [Helper] Simulate a friendly reaction to the player.
    reactionToward = function()
      return 100
    end,
  }

  -- [Map] Index actors by cell so the map can resolve coordinate lookups.
  local MAP_WIDTH = 10

  -- [Helper] Convert map coordinates to a flat cell index.
  local function cell_index(x, y)
    return x + y * MAP_WIDTH
  end

  local actors_by_cell = {
    [cell_index(player.x, player.y)] = player,
    [cell_index(visible_enemy.x, visible_enemy.y)] = visible_enemy,
    [cell_index(stealthed_enemy.x, stealthed_enemy.y)] = stealthed_enemy,
    [cell_index(unseen_enemy.x, unseen_enemy.y)] = unseen_enemy,
    [cell_index(pet.x, pet.y)] = pet,
  }

  -- [Visibility] Keep the stealthed enemy's tile visible to test concealment separately.
  local visible_cells = {}
  for index, actor in pairs(actors_by_cell) do
    if actor ~= unseen_enemy then
      visible_cells[index] = 1
    end
  end

  local map = setmetatable({
    w = MAP_WIDTH,
    h = 100,
    TERRAIN = 1,
    ACTOR = 2,
    finished = true,
    seens = setmetatable(visible_cells, {
      -- [Helper] Look up tile visibility by coordinates.
      __call = function(cells, x, y)
        return cells[cell_index(x, y)]
      end,
    }),
    -- [Hazards] Place one fire effect across a visible cell and an unseen cell.
    effects = {
      {
        duration = 3,
        damtype = "FIRE",
        dam = 22,
        grids = {
          [visible_enemy.x] = { [visible_enemy.y] = true },
          [unseen_enemy.x] = { [unseen_enemy.y] = true },
        },
      },
    },
  }, {
    -- [Helper] Return terrain or an actor for the requested map layer.
    __call = function(_, x, y, layer)
      if layer == 1 then
        return { name = "floor" }
      end
      return actors_by_cell[cell_index(x, y)]
    end,
  })

  -- [Game state] Connect the player and map to a turn, zone, and sample log.
  local log_requested_limit
  local game_state = {
    player = player,
    level = { map = map, level = 2 },
    zone = { name = "Ruins of Kor'Pul", short_name = "ruins-kor-pul" },
    turn = 49965,
    uiset = {
      logdisplay = {
        -- [Helper] Record the requested log limit and return sample messages.
        getLines = function(_, limit)
          log_requested_limit = limit
          return { "Enemy hit player for 12 damage.", "Player is confused." }
        end,
      },
    },
  }

  -- [Fixture] Expose the game state and counters for each test to inspect.
  return {
    game_state = game_state,
    map = map,
    player = player,
    visible_enemy = visible_enemy,
    stealthed_enemy = stealthed_enemy,
    unseen_enemy = unseen_enemy,
    pet = pet,
    actors_by_cell = actors_by_cell,
    cell_index = cell_index,
    -- [Helper] Report attempts to trigger a perception check.
    perception_calls = function()
      return perception_calls
    end,
    -- [Helper] Report the most recent log request size.
    log_requested_limit = function()
      return log_requested_limit
    end,
  }
end

-- [Test] Check actor stats, effects, talent filtering, and failed getters.
local function test_actor()
  local collector = load_collector()
  local scenario = create_scenario()

  -- [Player] Verify identity, stamina bounds, and the active effect.
  local snapshot = collector.capture(scenario.game_state)
  local player = snapshot.player
  assert(player.name == "Fixture" and player.race == "Cornac" and player.class == "Berserker")
  assert(player.resources.stamina.value == 100 and player.resources.stamina.max == 138)
  assert(player.resources.stamina.min == 0, "zero is valid")
  assert(player.effects[1].duration == 3 and player.effects[1].parameters.power == 50)
  assert(player.effects[1].status == "detrimental")

  -- [Talents] Compare player and enemy cooldowns and check the learned level.
  assert(player.talents[1].id == "T_ATTACK" and player.talents[1].cooldown_remaining == 3)
  assert(player.talents[2].id == "T_HEAL" and player.talents[2].cooldown_remaining == 0)
  assert(player.talents[2].effective_level == 2)
  assert(snapshot.actors[1].talents[1].cooldown_remaining == 5)

  -- [Relationships] Verify the pet's owner and distinguish allies from enemies.
  assert(snapshot.actors[2].friendly and snapshot.actors[2].summoner_uid == player.uid)
  assert(not snapshot.actors[1].friendly)

  -- [Filtering] Check that hidden and unlearned talents stay out of the snapshot.
  scenario.player.talents.T_HIDDEN = 2
  scenario.player.talents_def.T_HIDDEN = { name = "Hidden", hide = true }
  scenario.player.talents.T_UNLEARNED = 0
  scenario.player.talents_def.T_UNLEARNED = { name = "Unlearned" }

  -- [Helper] Simulate a failed talent range lookup.
  scenario.player.getTalentRange = function()
    error("unavailable range")
  end
  local updated = collector.capture(scenario.game_state).player
  assert(#updated.talents == 2, "hidden and unlearned talents excluded")
  assert(updated.talents[1].range == nil, "failed getter yields unknown")
end

-- [Test] Check snapshot contents, copy isolation, and incomplete game state.
local function test_collector()
  local collector = load_collector()
  local scenario = create_scenario()

  -- [Snapshot] Verify that one capture includes the turn, zone, player, and visible actors.
  local snapshot = collector.capture(scenario.game_state)
  assert(snapshot.game_version == "1.7.6", "game version")
  assert(snapshot.engine_turn == 49965, "engine turn")
  assert(snapshot.zone.id == "ruins-kor-pul" and snapshot.zone.floor == 2, "zone")
  assert(snapshot.player.uid == scenario.player.uid, "player identity")
  assert(snapshot.player.life == scenario.player.life, "player health")
  assert(#snapshot.actors == 2, "only living visible non-player actors")
  assert(snapshot.actors[1].uid == scenario.visible_enemy.uid, "visible enemy")
  assert(snapshot.actors[2].uid == scenario.pet.uid, "visible pet")

  -- [Context] Check map dimensions, hazard visibility, and the log request limit.
  assert(
    snapshot.map.width == scenario.map.w and snapshot.map.height == scenario.map.h,
    "map dimensions"
  )
  assert(#snapshot.map.hazards[1].visible_cells == 1, "only visible hazard cells")
  assert(
    #snapshot.recent_log == 2 and scenario.log_requested_limit() == 40,
    "existing log, limited to 40 lines"
  )

  -- [Isolation] Confirm that editing the snapshot leaves the original game state intact.
  snapshot.player.effects[1].parameters.power = 0
  snapshot.actors[1].talents[1].cooldown_remaining = 0
  assert(scenario.player.tmp.EFF_CONFUSED.power == 50, "effect parameters copied")
  assert(scenario.visible_enemy.talents_cd.T_BOLT == 5, "cooldown copied")
  assert(scenario.player.talents_cd.T_ATTACK == 3, "collection never changes cooldown")

  -- [Validation] Expect no snapshot while the player or map is unavailable.
  assert(collector.capture(nil) == nil)
  assert(collector.capture({}) == nil)
  scenario.map.finished = false
  assert(collector.capture(scenario.game_state) == nil, "unfinished map")
  assert(scenario.perception_calls() == 0, "never make fresh perception checks")

  -- [Loading] Verify that the collector exposes its API without loading other files.
  local engine_collector = load_collector({
    -- [Helper] Reject dependencies on additional files.
    loadfile = function()
      error("collector must not load another file")
    end,
    -- [Helper] Reject dependencies on external modules.
    require = function()
      error("collector must not require another module")
    end,
  })
  assert(
    type(engine_collector.capture) == "function" and type(engine_collector.visible) == "function"
  )
end

-- [Test] Check visible cells, terrain callbacks, and actor deduplication.
local function test_map()
  local collector = load_collector()
  local scenario = create_scenario()

  local map = scenario.map
  local snapshot = collector.capture(scenario.game_state)

  -- [Visibility] Check tile visibility independently of actor concealment.
  assert(#snapshot.map.visible_tiles == 4, "only rendered tiles")
  local found_unseen_cell = false
  for _, tile in ipairs(snapshot.map.visible_tiles) do
    if tile.x == scenario.unseen_enemy.x and tile.y == scenario.unseen_enemy.y then
      found_unseen_cell = true
    end
    if tile.x == scenario.stealthed_enemy.x and tile.y == scenario.stealthed_enemy.y then
      assert(tile.actor_uid == nil, "concealed actor not exposed on visible tile")
    end
  end
  assert(not found_unseen_cell, "unseen cell excluded")

  -- [Hazards] Verify that the fire effect includes only its visible cell.
  local hazard = snapshot.map.hazards[1]
  assert(#hazard.visible_cells == 1 and hazard.visible_cells[1].x == scenario.visible_enemy.x)

  -- [Terrain] Check that the collector flags dynamic rules without evaluating them.
  local metatable = getmetatable(map)
  local original_lookup = metatable.__call
  local callback_calls = 0

  -- [Helper] Count evaluations of dynamic terrain rules.
  local function dynamic_callback()
    callback_calls = callback_calls + 1
    return true
  end

  -- [Helper] Place a door with dynamic movement and sight rules on one tile.
  metatable.__call = function(game_map, x, y, layer)
    if
      layer == game_map.TERRAIN
      and x == scenario.visible_enemy.x
      and y == scenario.visible_enemy.y
    then
      return { name = "door", block_move = dynamic_callback, block_sight = dynamic_callback }
    end
    return original_lookup(game_map, x, y, layer)
  end
  local updated = collector.capture(scenario.game_state)
  local door = updated.map.visible_tiles[2]
  assert(door.terrain == "door" and door.dynamic_passability and door.dynamic_sight)
  assert(door.blocks_move == nil and door.blocks_sight == nil, "dynamic values unknown")
  assert(callback_calls == 0, "do not call dynamic callbacks")
  metatable.__call = original_lookup

  -- [Deduplication] Verify that an actor occupying two cells appears once.
  scenario.actors_by_cell[scenario.cell_index(scenario.pet.x, scenario.pet.y)] =
    scenario.visible_enemy
  local deduplicated = collector.capture(scenario.game_state)
  assert(#deduplicated.actors == 1, "deduplicate actor references")
  assert(scenario.perception_calls() == 0)
end

-- [Test] Check primitive values, optional methods, and nested copies.
local function test_snapshot_values()
  -- [Setup] Locate the private helpers used to build snapshot records.
  local collector = load_collector()
  local collect_actor = get_local_function(collector.capture, "collect_actor")
  local collect_stats = get_local_function(collect_actor, "collect_stats")
  local read = {
    primitive_value = get_local_function(collector.capture, "primitive_value"),
    plain_text = get_local_function(collector.capture, "plain_text"),
    call_method = get_local_function(collect_stats, "call_method"),
    pick_fields = get_local_function(collect_stats, "pick_fields"),
    copy_values = get_local_function(collect_stats, "copy_values"),
  }

  -- [Values] Check primitive filtering and removal of display markup.
  assert(read.primitive_value(false) == false and read.primitive_value(0) == 0)
  assert(read.primitive_value({}) == nil)
  assert(read.primitive_value(get_local_function) == nil)
  assert(read.plain_text("#BLUE#Fire Drake#LAST#") == "Fire Drake")
  assert(read.plain_text(nil) == nil)

  -- [Methods] Test successful, missing, and failing getters on the same object.
  local object = { health = 100, hidden = 20, active = false }

  -- [Helper] Combine receiver state with a supplied argument.
  function object:getHealth(bonus)
    return self.health + bonus
  end

  -- [Helper] Simulate an optional getter that raises an error.
  function object:fail()
    error("unavailable")
  end

  assert(read.call_method(object, "getHealth", 5) == 105)
  assert(read.call_method(object, "missing") == nil and read.call_method(object, "fail") == nil)

  -- [Copying] Check field selection, depth limits, and isolation of nested tables.
  local picked = read.pick_fields(object, { "health", "active" })
  assert(picked.health == 100 and picked.active == false and picked.hidden == nil)
  local original =
    { life = 300, __private = 1, resists = { fire = 25 }, instance = { __CLASSNAME = "Actor" } }
  local shallow = read.copy_values(original, 0)
  assert(shallow.life == 300 and shallow.resists == nil)
  local copied = read.copy_values(original, 1)
  assert(copied.resists.fire == 25 and copied.__private == nil and copied.instance == nil)
  copied.resists.fire = 0
  assert(original.resists.fire == 25, "nested copy has no shared reference")
end

-- [Test] Check cached perception, blindness, and concealment without new rolls.
local function test_visibility()
  local collector = load_collector()
  local scenario = create_scenario()

  local player = scenario.player
  local hidden = scenario.stealthed_enemy
  local enemy = scenario.visible_enemy

  -- [Perception] Compare default visibility with explicit cached results.
  assert(collector.visible(player, enemy), "ordinary actor")
  assert(not collector.visible(player, hidden), "uncached stealth")
  player.can_see_cache = {
    [hidden] = { ["nil/nil"] = { true } },
    [enemy] = { ["nil/nil"] = { false } },
  }
  assert(collector.visible(player, hidden), "cached visible actor")
  assert(not collector.visible(player, enemy), "cached invisible actor")

  -- [Fallback] Check blindness and invisibility after clearing the cache.
  player.can_see_cache = nil
  player.blind = 1
  assert(not collector.visible(player, enemy), "blind player")
  assert(collector.visible(player, player), "player sees self")
  player.blind = nil
  enemy.invisible = 1
  assert(not collector.visible(player, enemy), "uncached invisibility")
  assert(scenario.perception_calls() == 0, "canSee must never be called")
end

local tests = {
  { name = "Actor records", run = test_actor },
  { name = "Snapshot capture", run = test_collector },
  { name = "Visible map", run = test_map },
  { name = "Snapshot values", run = test_snapshot_values },
  { name = "Actor visibility", run = test_visibility },
}

local failures = 0
for _, test in ipairs(tests) do
  local passed, message = xpcall(test.run, debug.traceback)
  if passed then
    print("PASS: " .. test.name)
  else
    failures = failures + 1
    io.stderr:write("FAIL: ", test.name, "\n", message, "\n")
  end
end

if failures > 0 then
  error(string.format("%d of %d collector tests failed", failures, #tests), 0)
end
print(string.format("%d/%d collector tests passed.", #tests, #tests))
