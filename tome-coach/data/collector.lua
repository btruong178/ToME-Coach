-- [Overview] Build a tactical snapshot of the game state visible to the player.
-- Each snapshot combines player stats, visible actors, terrain, hazards, and recent log messages.

-- [Helper] Call an engine method and return nil if it is missing or fails.
local function call_method(object, method_name, ...)
  if not object or type(object[method_name]) ~= "function" then
    return nil
  end

  local success, value = pcall(object[method_name], object, ...)
  if success then
    return value
  end
  return nil
end

-- [Helper] Keep only numbers, booleans, and strings.
local function primitive_value(value)
  local value_type = type(value)
  if value_type == "number" or value_type == "boolean" or value_type == "string" then
    return value
  end
  return nil
end

-- [Helper] Strip T-Engine color markup from display text.
local function plain_text(value)
  if value == nil then
    return nil
  end
  local cleaned_text = tostring(value):gsub("#[^#]+#", "")
  return cleaned_text
end

-- [Helper] Copy primitive values from selected fields.
local function pick_fields(object, field_names)
  local fields = {}
  if object then
    for _, field_name in ipairs(field_names) do
      fields[field_name] = primitive_value(object[field_name])
    end
  end
  return fields
end

-- [Helper] Copy values to a depth limit, skipping internal fields and nested engine objects.
local function copy_values(source, remaining_depth)
  local copied_values = {}
  if type(source) ~= "table" then
    return copied_values
  end

  for key, value in pairs(source) do
    local key_type = type(key)
    if (key_type == "string" or key_type == "number") and not tostring(key):match("^__") then
      if primitive_value(value) ~= nil then
        copied_values[tostring(key)] = value
      elseif type(value) == "table" and remaining_depth > 0 and not value.__CLASSNAME then
        copied_values[tostring(key)] = copy_values(value, remaining_depth - 1)
      end
    end
  end
  return copied_values
end

-- [Helper] Order talent and effect records by ID.
local function compare_record_ids(first, second)
  return first.id < second.id
end

-- [Collector] Read static resource costs without evaluating cost functions.
local function collect_resource_costs(actor, definition)
  local costs = {}
  for _, resource in ipairs(actor.resources_def or {}) do
    local cost = primitive_value(definition[resource.short_name])
    if cost ~= nil then
      costs[resource.short_name] = cost
    end
  end
  return costs
end

-- [Collector] Record a talent's level, range, costs, cooldown, and sustain state.
local function collect_talent(actor, talent_id, raw_level, definition)
  -- [State] Combine the talent definition with the actor's level, cooldown, and sustain state.
  local record = {
    id = tostring(talent_id),
    name = plain_text(definition.name),
    mode = definition.mode,
    category = definition.type and definition.type[1],
    raw_level = raw_level,
    effective_level = primitive_value(call_method(actor, "getTalentLevel", talent_id)),
    cooldown_remaining = (actor.talents_cd or {})[talent_id] or 0,
    sustained = (actor.sustain_talents or {})[talent_id] ~= nil,
  }

  -- [Usage] Gather targeting, timing, and resource requirements.
  record.range = primitive_value(call_method(actor, "getTalentRange", definition))
  record.radius = primitive_value(call_method(actor, "getTalentRadius", definition))
  record.base_cooldown = primitive_value(call_method(actor, "getTalentCooldown", definition))
  record.resource_costs = collect_resource_costs(actor, definition)
  record.speed = primitive_value(definition.speed)
  record.no_energy = primitive_value(definition.no_energy)

  -- [Cooldown] A talent with zero cooldown may still be unusable.
  record.is_cooling_down = record.cooldown_remaining > 0
  record.description = type(definition.info) == "string" and plain_text(definition.info) or nil
  return record
end

-- [Collector] List learned, non-hidden talents in ID order.
local function collect_talents(actor)
  local talents = {}
  for talent_id, raw_level in pairs(actor.talents or {}) do
    local definition = (actor.talents_def or {})[talent_id]
    if definition and raw_level > 0 and not definition.hide and not definition.is_hidden then
      talents[#talents + 1] = collect_talent(actor, talent_id, raw_level, definition)
    end
  end
  table.sort(talents, compare_record_ids)
  return talents
end

local STAT_FIELDS = {
  "life",
  "max_life",
  "die_at",
  "life_regen",
  "healing_factor",
  "global_speed",
  "combat_physspeed",
  "combat_spellspeed",
  "combat_mindspeed",
  "movement_speed",
  "combat_armor",
  "combat_armor_hardiness",
  "combat_def",
  "combat_atk",
  "combat_apr",
  "combat_physcrit",
  "combat_spellcrit",
  "combat_mindcrit",
  "crit_power",
  "stun_immune",
  "pin_immune",
  "confusion_immune",
  "blind_immune",
  "silence_immune",
  "disarm_immune",
  "fear_immune",
  "knockback_immune",
  "teleport_immune",
  "confused",
  "stunned",
  "dazed",
  "pinned",
  "blind",
  "silence",
  "disarmed",
  "sleep",
  "no_healing",
  "invulnerable",
  "unstoppable",
}

local STAT_GETTERS = {
  "getStr",
  "getDex",
  "getCon",
  "getMag",
  "getWil",
  "getCun",
  "combatArmor",
  "combatDefense",
  "combatAttack",
  "combatAPR",
  "combatPhysicalpower",
  "combatSpellpower",
  "combatMindpower",
  "combatPhysicalResist",
  "combatSpellResist",
  "combatMentalResist",
  "combatMovementSpeed",
  "combatFatigue",
  "combatCritPower",
}

local DAMAGE_TYPES = {
  "PHYSICAL",
  "FIRE",
  "COLD",
  "LIGHTNING",
  "ACID",
  "NATURE",
  "BLIGHT",
  "DARKNESS",
  "LIGHT",
  "MIND",
  "ARCANE",
  "TEMPORAL",
}

-- [Collector] Gather combat stats, resistances, and damage modifiers.
local function collect_stats(actor)
  -- [Attributes] Combine stored fields with values from optional engine getters.
  local stats = pick_fields(actor, STAT_FIELDS)
  for _, getter_name in ipairs(STAT_GETTERS) do
    stats[getter_name] = primitive_value(call_method(actor, getter_name))
  end

  -- [Resistances] Keep base values alongside effective resistance by damage type.
  stats.resists = copy_values(actor.resists, 0)
  stats.effective_resists = {}
  for _, damage_type in ipairs(DAMAGE_TYPES) do
    stats.effective_resists[damage_type] =
      primitive_value(call_method(actor, "combatGetResist", damage_type))
  end

  -- [Modifiers] Capture penetration, damage bonuses, and affinities.
  stats.resists_pen = copy_values(actor.resists_pen, 0)
  stats.inc_damage = copy_values(actor.inc_damage, 0)
  stats.damage_affinity = copy_values(actor.damage_affinity, 0)
  return stats
end

-- [Collector] Record current values, limits, and regeneration for visible resources.
local function collect_resources(actor)
  local resources = {}
  for _, definition in ipairs(actor.resources_def or {}) do
    if
      not definition.hidden_resource
      and (not definition.talent or call_method(actor, "knowTalent", definition.talent))
    then
      resources[definition.short_name] = {
        value = primitive_value(call_method(actor, definition.getFunction)),
        max = primitive_value(call_method(actor, definition.getMaxFunction)),
        min = primitive_value(call_method(actor, definition.getMinFunction)),
        regen = primitive_value(actor[definition.regen_prop or ""]),
        inverted = definition.invert_values and true or false,
      }
    end
  end
  return resources
end

-- [Collector] Combine active effects with their definitions, durations, and parameters.
local function collect_effects(actor)
  local effects = {}
  for effect_id, effect in pairs(actor.tmp or {}) do
    local definition = (actor.tempeffect_def or {})[effect_id] or {}
    effects[#effects + 1] = {
      id = tostring(effect_id),
      name = plain_text(definition.desc or definition.name or effect_id),
      internal_name = primitive_value(definition.name),
      type = primitive_value(definition.type),
      status = primitive_value(definition.status),
      subtype = copy_values(definition.subtype, 0),
      duration = primitive_value(effect.dur),
      parameters = copy_values(effect, 0),
    }
  end
  table.sort(effects, compare_record_ids)
  return effects
end

-- [Collector] Combine an actor's identity, stats, resources, effects, and talents.
local function collect_actor(actor)
  local descriptor = actor.descriptor or {}
  return {
    -- [Identity] Record the actor's identifiers, classification, and progression.
    uid = primitive_value(actor.uid),
    name = plain_text(call_method(actor, "getName") or actor.name),
    level = actor.level,
    rank = actor.rank,
    type = primitive_value(actor.type),
    subtype = primitive_value(actor.subtype),
    race = primitive_value(descriptor.subrace),
    class = primitive_value(descriptor.subclass),

    -- [State] Record position, health, and remaining summon time.
    x = actor.x,
    y = actor.y,
    life = actor.life,
    max_life = actor.max_life,
    dead = actor.dead and true or false,
    summon_time = primitive_value(actor.summon_time),

    -- [Combat] Attach the actor's detailed combat records.
    stats = collect_stats(actor),
    resources = collect_resources(actor),
    effects = collect_effects(actor),
    talents = collect_talents(actor),
  }
end

local CONCEALMENT_FIELDS = { "stealth", "invisible", "concealment" }

-- [Collector] Check actor visibility on a visible tile without a new perception roll.
local function is_actor_visible(player, actor)
  if actor == player then
    return true
  end

  -- [Perception] Use the engine's cached result when available.
  local cached_visibility = player.can_see_cache and player.can_see_cache[actor]
  if cached_visibility and cached_visibility["nil/nil"] then
    return cached_visibility["nil/nil"][1] == true
  end

  -- [Fallback] Without a cached result, blindness or concealment hides the actor.
  if player.blind and player.blind ~= 0 then
    return false
  end
  for _, field_name in ipairs(CONCEALMENT_FIELDS) do
    if actor[field_name] and actor[field_name] ~= 0 then
      return false
    end
  end
  return true
end

-- [Collector] List visible map cells in ascending index order.
local function collect_seen_indices(game_map)
  local seen_indices = {}
  for index, tile_visibility in pairs(game_map.seens or {}) do
    if type(index) == "number" and tile_visibility and tile_visibility ~= 0 then
      seen_indices[#seen_indices + 1] = index
    end
  end
  table.sort(seen_indices)
  return seen_indices
end

-- [Collector] Record terrain and flag dynamic movement or sight rules without running them.
local function collect_tile(game_map, x, y)
  local terrain = game_map(x, y, game_map.TERRAIN)
  local tile = {
    x = x,
    y = y,
    terrain = plain_text(terrain and terrain.name),
  }

  if terrain and type(terrain.block_move) == "function" then
    tile.dynamic_passability = true
  else
    tile.blocks_move = terrain and terrain.block_move and true or false
  end
  if terrain and type(terrain.block_sight) == "function" then
    tile.dynamic_sight = true
  else
    tile.blocks_sight = terrain and terrain.block_sight and true or false
  end
  return tile
end

-- [Collector] Add reaction, distance from the player, and summoner ID to an actor record.
local function collect_visible_actor(actor, player, x, y)
  local record = collect_actor(actor)
  record.reaction = call_method(actor, "reactionToward", player)
  record.friendly = type(record.reaction) == "number" and record.reaction > 0 or false
  record.distance = core.fov.distance(player.x, player.y, x, y)
  record.summoner_uid = actor.summoner and primitive_value(actor.summoner.uid)
  return record
end

-- [Collector] Gather visible tiles and record each living non-player actor in view once.
local function collect_visible_map(game_map, player)
  local visible_tiles = {}
  local visible_actors = {}
  local actors_seen = {}

  -- [Tiles] Convert visible cell indices to coordinates within the map bounds.
  for _, index in ipairs(collect_seen_indices(game_map)) do
    local x = index % game_map.w
    local y = math.floor(index / game_map.w)
    if x >= 0 and y >= 0 and x < game_map.w and y < game_map.h then
      local tile = collect_tile(game_map, x, y)

      -- [Actors] Link each visible, living non-player actor to its first recorded tile.
      local actor = game_map(x, y, game_map.ACTOR)
      if
        actor
        and actor ~= player
        and not actor.dead
        and not actors_seen[actor]
        and is_actor_visible(player, actor)
      then
        actors_seen[actor] = true
        local record = collect_visible_actor(actor, player, x, y)
        visible_actors[#visible_actors + 1] = record
        tile.actor_uid = record.uid
      end
      visible_tiles[#visible_tiles + 1] = tile
    end
  end
  return visible_tiles, visible_actors
end

-- [Helper] Order cells by x coordinate, then by y coordinate.
local function compare_coordinates(first, second)
  if first.x == second.x then
    return first.y < second.y
  end
  return first.x < second.x
end

-- [Collector] Record only the visible portion of each hazard.
local function collect_hazards(game_map)
  local hazards = {}
  for _, effect in ipairs(game_map.effects or {}) do
    -- [Visibility] Keep only the effect's cells within the player's view.
    local visible_cells = {}
    for x, column in pairs(effect.grids or {}) do
      for y, _ in pairs(column) do
        if game_map.seens(x, y) and game_map.seens(x, y) ~= 0 then
          visible_cells[#visible_cells + 1] = { x = x, y = y }
        end
      end
    end

    -- [Hazards] Attach effect details only when at least one cell is visible.
    if #visible_cells > 0 then
      table.sort(visible_cells, compare_coordinates)
      hazards[#hazards + 1] = {
        duration = effect.duration,
        damage_type = primitive_value(effect.damtype),
        damage = primitive_value(effect.dam),
        friendly_fire = primitive_value(effect.friendlyfire),
        self_fire = primitive_value(effect.selffire),
        visible_cells = visible_cells,
      }
    end
  end
  return hazards
end

local collector = {}
local RECENT_LOG_LIMIT = 40

-- [Collector] Read recent game log messages as plain text.
local function collect_recent_log(game_state)
  local recent_log = {}
  local log_display = game_state.uiset and game_state.uiset.logdisplay
  for _, line in ipairs(call_method(log_display, "getLines", RECENT_LOG_LIMIT) or {}) do
    recent_log[#recent_log + 1] = plain_text(line)
  end
  return recent_log
end

-- [Collector] Build a tactical snapshot or return nil until the player and map are ready.
---@param game_state table?
---@return table?
function collector.capture(game_state)
  -- [Validation] Skip capture until the player has a position and the map is ready.
  if not game_state or not game_state.player or not game_state.player.x then
    return nil
  end
  if not game_state.level or not game_state.level.map or not game_state.level.map.finished then
    return nil
  end

  -- [Context] Record the turn, zone, player, and map dimensions.
  local player = game_state.player
  local game_map = game_state.level.map

  local snapshot = {
    game_version = "1.7.6",
    engine_turn = game_state.turn,
    zone = {
      name = plain_text(game_state.zone and game_state.zone.name),
      id = primitive_value(game_state.zone and game_state.zone.short_name),
      floor = game_state.level.level,
    },
    player = collect_actor(player),
    map = { width = game_map.w, height = game_map.h },
  }

  -- [Surroundings] Add visible terrain, actors, hazards, and recent log messages.
  snapshot.map.visible_tiles, snapshot.actors = collect_visible_map(game_map, player)
  snapshot.map.hazards = collect_hazards(game_map)
  snapshot.recent_log = collect_recent_log(game_state)
  return snapshot
end

--- Callers check tile visibility before checking actor perception.
collector.visible = is_actor_visible
return collector
