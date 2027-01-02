-- The local player: staying alive, moving, getting around, looking the part.
-- Avatar health and status belong to the avatar's owner, so all of this works as a client too.
local game = obsidian.module("lib/game")
local effects = obsidian.module("lib/effects")
local world = obsidian.module("lib/world")
local factors = obsidian.module("lib/factors")

local M = {}

local function aux()
	return game.global("EntityAux")
end

-- unit: a player on this machine, the main one when nil.
local function my_unit(unit)
	unit = unit or game.my_unit()
	if not unit then return nil, "no_avatar" end
	return unit
end

local function set_flag(component, field, value)
	local c = game.component(component)
	if c then c[field] = value end
end

local function character_settings(unit)
	local lsm = game.global("LuaSettingsManager")
	local s = lsm and lsm:get_settings_by_unit(unit)
	return s and s.character_info
end

-- god: the flags stop ordinary damage, and the frame function catches what goes around them, such
-- as a seat destroyed under the player, which sets hitpoints directly.
effects.define({ id = "god",
	apply = function(ctx)
		set_flag("health", "player_invincibility", true)
		set_flag("status", "status_immune", true)
		if ctx.unit then
			game.command(ctx.unit, "health", "set_invincible", true)
			game.command(ctx.unit, "health", "set_ignore_death_plane", true)
		end
	end,
	frame = function(ctx)
		if not ctx.unit then return end
		local health = aux().state(ctx.unit, "health")
		if health and health.is_downed and not health.is_dead then game.command(ctx.unit, "health", "reset") end
	end,
	remove = function(ctx)
		set_flag("health", "player_invincibility", false)
		set_flag("status", "status_immune", effects.is_on("no_status"))
		if ctx.unit then
			game.command(ctx.unit, "health", "set_invincible", false)
			game.command(ctx.unit, "health", "set_ignore_death_plane", false)
		end
	end,
})

effects.define({ id = "no_status",
	apply = function() set_flag("status", "status_immune", true) end,
	remove = function() set_flag("status", "status_immune", effects.is_on("god")) end,
})

-- The stamina value is a plain field. The command only freezes it, so it's filled as well.
effects.define({ id = "infinite_stamina", per_player = true,
	apply = function(ctx)
		if ctx.unit then game.command(ctx.unit, "character", "infinite_stamina", true) end
	end,
	frame = function(ctx)
		local state = game.master(ctx.unit, "character")
		if not state then return end
		local info = character_settings(ctx.unit)
		state.sprint_stamina = info and info.sprint_stamina or 5
	end,
	remove = function(ctx)
		if ctx.unit then game.command(ctx.unit, "character", "infinite_stamina", false) end
	end,
})

-- A multiplier the mover reads for every state, unlike the speeds in the settings.
effects.define({ id = "speed", per_player = true,
	apply = function(ctx, value)
		local state = game.master(ctx.unit, "mover")
		if state then state.velocity_scale = value end
	end,
	remove = function(ctx)
		local state = game.master(ctx.unit, "mover")
		if state then state.velocity_scale = nil end
	end,
})

-- How fast the weapon in hand lets a Helldiver move while aiming or reloading. The game multiplies the character's
-- speed for that state by the weapon's factors move_speed_aim and move_speed_reload (CharacterComponent.update_masters),
-- 0 for the weapons that hold the player in place: the recoilless rifle and the other heavy ones. They are fields of the
-- weapon's state, which a reload of the weapon's settings writes again, so they are kept up every frame. value: the
-- factor; the weapons take back their own when the effect goes. own: those numbers, by the player's pad.
local function weapon_factor_effect(id, field)
	local own = {}
	effects.define({ id = id, per_player = true,
		frame = function(ctx, value)
			local inv = game.master(ctx.unit, "inventory")
			local weapon = inv and inv.current_weapon
			if not weapon then return end
			local ok, ws = pcall(aux().state_interface, weapon, "weapon")
			if not (ok and type(ws) == "table" and type(ws[field]) == "number") then return end
			local pad = ctx.pad or 0
			local mine = own[pad] or {}
			own[pad] = mine
			if mine[weapon] == nil then mine[weapon] = ws[field] end
			ws[field] = value
		end,
		remove = function(ctx)
			for weapon, was in pairs(own[ctx.pad or 0] or {}) do
				local ok, ws = pcall(aux().state_interface, weapon, "weapon")
				if ok and type(ws) == "table" then ws[field] = was end
			end
			own[ctx.pad or 0] = nil
		end,
	})
end
weapon_factor_effect("aim_move_speed", "move_speed_aim")
weapon_factor_effect("reload_move_speed", "move_speed_reload")

effects.define({ id = "regen", per_player = true,
	apply = function(ctx, value)
		if ctx.unit then game.command(ctx.unit, "health", "set_health_decay", -value) end
	end,
	remove = function(ctx)
		if ctx.unit then game.command(ctx.unit, "health", "set_health_decay", nil) end
	end,
})

effects.define({ id = "shield", per_player = true,
	apply = function(ctx, value)
		if not ctx.unit then return end
		game.command(ctx.unit, "shield", "set_shield_info", { shield = value, shield_regen = value / 10, shield_regen_delay = 1, armor_min = 0, armor_max = 0 })
		game.command(ctx.unit, "shield", "set_shieldpoints", value)
		game.command(ctx.unit, "shield", "set_shield_activated", true)
	end,
	remove = function(ctx)
		if not ctx.unit then return end
		game.command(ctx.unit, "shield", "reset_shield_info")
		game.command(ctx.unit, "shield", "set_shield_activated", false)
	end,
})

-- Enemies stop targeting this player. Seats and cutscenes turn targeting back on, so it's repeated.
local hide_timer = setmetatable({}, { __mode = "k" })
effects.define({ id = "hidden", per_player = true,
	apply = function(ctx)
		if ctx.unit then game.command(ctx.unit, "enemy_target", "disable") end
	end,
	frame = function(ctx, _, dt)
		if not ctx.unit then return end
		hide_timer[ctx.unit] = (hide_timer[ctx.unit] or 0) + dt
		if hide_timer[ctx.unit] >= 1 then
			hide_timer[ctx.unit] = 0
			game.command(ctx.unit, "enemy_target", "disable")
		end
	end,
	remove = function(ctx)
		if ctx.unit then game.command(ctx.unit, "enemy_target", "enable") end
	end,
})

-- The way a vehicle seat works: with no physics mover, the position is written directly.
effects.define({ id = "noclip",
	apply = function(ctx)
		if not ctx.unit then return end
		game.command(ctx.unit, "health", "set_ignore_death_plane", true)
		game.command(ctx.unit, "mover", "destroy")
	end,
	frame = function(ctx, value, dt)
		local character, mover = game.master(ctx.unit, "character"), game.master(ctx.unit, "mover")
		if not (character and mover and character.input and character.input.movement) then return end
		local speed = value == true and 12 or value
		game.command(ctx.unit, "mover", "position", game.box(game.unbox(mover.position) + game.unbox(character.input.movement) * speed * dt))
	end,
	remove = function(ctx)
		local mover = game.master(ctx.unit, "mover")
		if not mover then return end
		local at = game.unbox(mover.position)
		game.command(ctx.unit, "mover", "enable")
		game.command(ctx.unit, "mover", "position", game.box(at))
		if not effects.is_on("god") then game.command(ctx.unit, "health", "set_ignore_death_plane", false) end
	end,
})

-- What a perk or the settings had before an effect changed it, per unit, to give back. A new avatar
-- starts clean, and the effect goes on it again.
local held = setmetatable({}, { __mode = "k" })

local function remember(unit, key, value)
	local old = held[unit]
	if not old then
		old = {}
		held[unit] = old
	end
	if old[key] == nil then old[key] = value end
end

local function recall(unit, key)
	local old = unit and held[unit]
	local value = old and old[key]
	if old then old[key] = nil end
	return value
end

-- Armor lives twice: the guarded copy on the master, and the copy the damage sums read. The perk
-- that sets it sends both (perk_settings.lua:166,173).
local function set_armor(unit, low, high)
	local data = { armor_min = low, armor_max = high }
	game.command(unit, "health", "armor", data)
	aux().queue_command_slave(unit, "health", "armor", data)
end

effects.define({ id = "armor", per_player = true,
	apply = function(ctx, value)
		local health = game.master(ctx.unit, "health")
		if not health then return end
		remember(ctx.unit, "armor_min", health.armor_min or 0)
		remember(ctx.unit, "armor_max", health.armor_max or 0)
		set_armor(ctx.unit, value, value)
	end,
	remove = function(ctx)
		local low, high = recall(ctx.unit, "armor_min"), recall(ctx.unit, "armor_max")
		if low then set_armor(ctx.unit, low, high) end
	end,
})

-- A value on a plain field, set by the component's command, with what was there given back.
local function field_effect(id, component, command, field)
	effects.define({ id = id, per_player = true,
		apply = function(ctx, value)
			local state = game.master(ctx.unit, component)
			if not state then return end
			remember(ctx.unit, id, state[field])
			game.command(ctx.unit, component, command, value)
		end,
		remove = function(ctx)
			local old = recall(ctx.unit, id)
			if old ~= nil then game.command(ctx.unit, component, command, old) end
		end,
	})
end

field_effect("sprint_speed", "character", "move_speed_sprint_max", "move_speed_sprint_max")
field_effect("throw_range", "character", "set_throw_range_multiplier", "throw_range_multiplier")
field_effect("acceleration", "mover", "acceleration", "acceleration")
field_effect("deceleration", "mover", "deceleration", "deceleration")

-- An on and off pair of one command.
local function switch_effect(id, component, command, on, off)
	effects.define({ id = id, per_player = true,
		apply = function(ctx)
			if ctx.unit then game.command(ctx.unit, component, command, on) end
		end,
		remove = function(ctx)
			if ctx.unit then game.command(ctx.unit, component, command, off) end
		end,
	})
end

switch_effect("ignore_slow", "mover", "ignore_slow", true, false)
-- Off, the camera stops holding the player inside the screen.
switch_effect("no_screen_leash", "mover", "keep_inside_screen", false, true)

-- Getting out of a seat shows the model again, so the frame function looks.
effects.define({ id = "hide_model", per_player = true,
	apply = function(ctx)
		if ctx.unit then game.command(ctx.unit, "customization", "set_visible", false) end
	end,
	frame = function(ctx)
		local state = game.master(ctx.unit, "customization")
		if state and state.visible ~= false then game.command(ctx.unit, "customization", "set_visible", false) end
	end,
	remove = function(ctx)
		if ctx.unit then game.command(ctx.unit, "customization", "set_visible", true) end
	end,
})

-- The armor's model is in mission_common alone (the ship loads menu), and every machine spawns it for
-- every player, which takes the game down where it isn't loaded. Off a mission the effect waits for the
-- next body, the mission's.
local function armor_loaded()
	local boot = game.global("Boot")
	local packages = type(boot) == "table" and boot.package_manager
	if not packages then return false end
	local ok, online = pcall(packages.is_package_online, packages, "resource_packages/mission_common")
	return ok and online == true
end

-- The look only, in missions: armor values are the armor effect's. A player with the perk keeps it on the way out.
effects.define({ id = "heavy_armor_look", per_player = true,
	apply = function(ctx)
		local state = game.master(ctx.unit, "customization")
		if not state or not armor_loaded() then return end
		remember(ctx.unit, "heavy_armor", state.heavy_armor or 1)
		game.command(ctx.unit, "customization", "enable_heavy_armor")
	end,
	remove = function(ctx)
		if recall(ctx.unit, "heavy_armor") == 1 then game.command(ctx.unit, "customization", "disable_heavy_armor") end
	end,
})

local function boxed_color(c)
	return game.global("QuaternionAux").box_elements({}, 255, c[1], c[2], c[3])
end

-- The outline a player shows through walls. value: { r, g, b }.
effects.define({ id = "outline_color", per_player = true,
	apply = function(ctx, value)
		if ctx.unit then game.command(ctx.unit, "customization", "set_silhouette_color", boxed_color(value)) end
	end,
	remove = function(ctx)
		local go = ctx.record and ctx.record.player_go
		local colors = game.global("GameSettings").player_colors
		local own = go and (not go.has or go:has("index")) and colors and colors[go:get("index")]
		if ctx.unit and own then game.command(ctx.unit, "customization", "set_silhouette_color", own) end
	end,
})

function M.set_outline(r, g, b)
	if r == nil then return effects.set("outline_color", false) end
	for _, n in ipairs({ r, g or false, b or false }) do
		if not (type(n) == "number" and n >= 0 and n <= 255) then return false, "out_of_range" end
	end
	return effects.set("outline_color", { r, g, b })
end

local function status_settings(name)
	local templates = game.global("StatusTemplateSettings")
	return templates and templates[name]
end

local function known_element(name)
	for _, template in pairs(game.global("StatusTemplateSettings") or {}) do
		if template.element == name then return true end
	end
	return false
end

-- The game indexes its template table with this name outside any pcall, so an unknown one is refused.
-- name: a status template or an element such as "fire".
function M.clear_status(name)
	local unit, why = my_unit()
	if not unit then return false, why end
	if status_settings(name) then
		game.command(unit, "status", "remove_status", name)
	elseif known_element(name) then
		game.command(unit, "status", "remove_statuses_by_element", name)
	else
		return false, "unknown_status"
	end
	return true
end

local function immunity_effect(name)
	local id = "immune_" .. name
	if effects.defs[id] then return id end
	local element = not status_settings(name)
	effects.define({ id = id, per_player = true,
		apply = function(ctx)
			if ctx.unit then game.command(ctx.unit, "status", element and "add_immunity_element" or "add_immunity_status", name) end
		end,
		-- The game only adds these, so they come off the plain table.
		remove = function(ctx)
			local state = game.master(ctx.unit, "status")
			local list = state and state[element and "immunities_elements" or "immunities_statuses"]
			if list then list[name] = nil end
		end,
	})
	return id
end

-- name as in clear_status. Stays on across respawns, until on is false. pad: another player of this machine, by the
-- number of their pad.
function M.immune(name, on, pad)
	if not (status_settings(name) or known_element(name)) then return false, "unknown_status" end
	return effects.set(immunity_effect(name), on ~= false, pad)
end

function M.knockdown()
	local unit, why = my_unit()
	if not unit then return false, why end
	game.command(unit, "character", "do_knockdown")
	return true
end

-- Drops what the player carries, such as a hard drive.
function M.drop_carried()
	local unit, why = my_unit()
	if not unit then return false, why end
	game.command(unit, "character", "drop_carry")
	return true
end

-- Adds hitpoints, past the maximum if asked to: the game doesn't stop it here.
function M.heal_by(amount)
	local unit, why = my_unit()
	if not unit then return false, why end
	if not (type(amount) == "number" and amount > 0 and amount < 1000000) then return false, "out_of_range" end
	game.command(unit, "health", "do_heal", amount)
	return true
end

function M.set_health(hitpoints)
	local unit, why = my_unit()
	if not unit then return false, why end
	if not (type(hitpoints) == "number" and hitpoints > 0 and hitpoints < 1000000) then return false, "out_of_range" end
	game.command(unit, "health", "set_hitpoints", hitpoints)
	return true
end

function M.heal(unit)
	if not unit then
		local why
		unit, why = my_unit()
		if not unit then return false, why end
	end
	game.command(unit, "health", "reset")
	game.command(unit, "status", "remove_all")
	return true
end

-- Downed players get up with a heal. A dead avatar has no way back but a respawn.
function M.revive()
	local unit, why = my_unit()
	if not unit then return false, why end
	game.command(unit, "health", "reset")
	return true
end

function M.respawn()
	local st = game.state()
	local record = game.me(st)
	if not record or not game.in_mission() then return false, "not_in_mission" end
	local unit = game.avatar(record)
	if unit then
		local health = aux().state(unit, "health")
		if health and not health.is_dead then return false, "alive" end
	end
	record.spawn_timer = 0.01
	return true
end

local respawn_seen, respawn_started = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
-- A few seconds after this player dies, the game's own respawn countdown runs out and drops them at
-- the respawn point, with or without reinforcements left, alone or with others. It waits for the
-- first drop, leaves a respawn the game has already started alone, and stops once the player
-- extracts. value: true for 3 seconds, or the seconds before the drop.
effects.define({ id = "auto_respawn", per_player = true,
	frame = function(ctx, value)
		local record = ctx.record
		if ctx.name ~= "game" or type(record) ~= "table" then return end
		local health = ctx.unit and aux().state(ctx.unit, "health")
		if health and not health.is_dead then
			respawn_seen[record], respawn_started[record] = true, nil
			return
		end
		if not respawn_seen[record] or respawn_started[record] then return end
		local go = record.player_go
		if go and go:get("has_extracted") then return end
		respawn_started[record] = true
		if (record.spawn_timer or 0) <= 0 then record.spawn_timer = type(value) == "number" and value or 3 end
	end,
})

-- Helping teammates goes through the owner, with the game's own requests.
function M.heal_everyone()
	local st = game.state()
	if not game.in_mission() then return false, "not_in_mission" end
	for _, p in ipairs(game.all_avatars()) do
		if p.owned then
			game.command(p.unit, "health", "reset")
		else
			st.network_router:transmit_to(aux().owner(p.unit), "rpc_heal_request", p.unit, 9999)
		end
	end
	return true
end

function M.revive_everyone()
	local st = game.state()
	if not game.in_mission() then return false, "not_in_mission" end
	for _, p in ipairs(game.all_avatars()) do
		if p.owned then
			game.command(p.unit, "health", "reset")
		else
			st.network_router:transmit_to(aux().owner(p.unit), "rpc_set_hitpoints_request", p.unit, nil, nil, 75)
		end
	end
	return true
end

-- fn(unit) answers how fast a Helldiver moves: 1.1 for 10% faster, 1 or nil for no change. Asked every
-- frame for each Helldiver this machine runs, the bots among them, so keep it quick. It covers every way of
-- moving: walking, sprinting, prone, aiming. All functions multiply, on top of the speed effect.
function M.scale_speed(fn) return factors.add("speed", fn) end

-- fn(unit, hit) answers what a hit costs a Helldiver, after armor: 0.9 for 10% less, 1 or nil for no change. All
-- functions multiply, with api.combat.scale too. hit: owner_unit (who is behind it: a Helldiver, an enemy, or nil),
-- attacker_unit (the weapon, the grenade, the enemy), kind ("melee", "explosion", "flame" for a flamethrower's fire,
-- "status" for a tick of a burn or a poison, nil for bullets, beams, arcs and the rest) and element ("fire", "poison",
-- "lightning"..., of the damage or of the status it leaves, or nil) and angle (where it comes from, in degrees from where
-- the Helldiver faces: 0 ahead, 180 behind, nil when nothing says, as for a burn or a poison). hit is nil when the game only asks what a hit
-- would cost. Each machine works out hits on the others' Helldivers as well, and the lowest count stands, so answer
-- the same on every machine: from what a player wears, say.
function M.scale_damage(fn) return factors.add("damage", fn) end

-- fn(unit, element, status) answers how much of a slow a Helldiver feels: 0.5 for half of it, 1 or nil for no change. element:
-- "poison", "lightning", "environment" (deep snow, water, a carried burden), "physical" (barbed wire) or
-- "generic_stun". status: the name of the slow, such as "difficult_snow" or "carry_burden". Asked when a slow starts and
-- every frame it lasts, on the machine that runs the Helldiver.
function M.scale_slow(fn) return factors.add("slow", fn) end

-- fn(unit) answers the hitpoints a Helldiver gets back each second, on top of the game's and the regen effect: 1, or nil
-- for none; below 0 it hurts. Those of all functions add up. As the game's, it does nothing for a downed Helldiver.
-- Asked every frame for each Helldiver this machine runs, so keep it quick.
function M.add_regen(fn) return factors.add("regen", fn) end

-- fn(unit) answers how far enemies on patrol notice a Helldiver and raise the alarm: 0.75 for a quarter less, 1 or nil
-- for no change. The host's machine runs most enemies, so answer the same on every machine.
function M.scale_detection(fn) return factors.add("detection", fn) end

-- fn(unit) answers how fast sprinting uses up a Helldiver's stamina: 0.7 for 30% slower, 1 or nil for no change. Asked
-- every frame of a sprint, on the machine that runs the Helldiver. Infinite stamina stays infinite.
function M.scale_stamina(fn) return factors.add("stamina", fn) end

-- Stops a function given to scale_speed, scale_damage, scale_slow, add_regen, scale_detection or scale_stamina.
function M.unscale(fn) return factors.remove(fn) end

-- A shield around a Helldiver of this machine for some seconds, with the game's bubble. A shield they wear is put aside
-- and comes back as it was; one they put on meanwhile stays. points: up to 32767. Again while it is up: full and for the
-- whole time. The game turns a downed Helldiver's shield off.
local bubbles = {}
-- Whether a Helldiver's shield is still the bubble, and no other put on since.
local function is_bubble(s, b) return s.max_shieldpoints == b.max and (s.shield_regen or 0) == 0 end
function M.bubble(points, seconds, unit)
	if type(points) ~= "number" or type(seconds) ~= "number" then return false, "bad_type" end
	if not (points >= 1 and points <= 32767 and seconds > 0) then return false, "out_of_range" end
	local why
	unit, why = my_unit(unit)
	if not unit then return false, why end
	local s = game.master(unit, "shield")
	if not s then return false, "not_yours" end
	points = math.floor(points)
	local b = bubbles[unit]
	if b and not is_bubble(s, b) then b = nil end
	-- The game turned it off meanwhile: with the shield pack dropped, or the Helldiver downed.
	if b and not s.shield_activated then b.on = false end
	b = b or { shield = s.max_shieldpoints or 0, points = s.shieldpoints or 0, regen = s.shield_regen or 0, delay = s.shield_regen_delay or 0,
		armor_min = s.armor_min or 0, armor_max = s.armor_max or 0, on = s.shield_activated == true }
	bubbles[unit] = b
	b.left, b.max = seconds, points
	game.command(unit, "shield", "set_shield_info", { shield = points, shield_regen = 0, shield_regen_delay = 0, armor_min = 0, armor_max = 0 })
	game.command(unit, "shield", "set_shieldpoints", points)
	game.command(unit, "shield", "set_shield_activated", true)
	return true
end

local function tick_bubbles(dt)
	for unit, b in pairs(bubbles) do
		b.left = b.left - dt
		local s = game.global("Unit").alive(unit) and game.master(unit, "shield")
		if not s then
			bubbles[unit] = nil
		elseif b.left <= 0 then
			bubbles[unit] = nil
			if is_bubble(s, b) then
				game.command(unit, "shield", "set_shield_info", { shield = b.shield, shield_regen = b.regen, shield_regen_delay = b.delay, armor_min = b.armor_min, armor_max = b.armor_max })
				game.command(unit, "shield", "set_shieldpoints", b.points)
				game.command(unit, "shield", "set_shield_activated", b.on and s.shield_activated == true)
			end
		end
	end
end

-- Damage to any Helldiver. A hit on a Helldiver is worked out on the machine that plays the body, so a
-- teammate's goes there: through the lobby's member data, under one key of this library's own, and
-- that machine's copy of the API lands it on its player (M.tick). Each request carries the mission
-- and a number; a machine's first look at another's requests in a mission only notes where they are,
-- and a machine starts each mission with an empty list, so nothing from before lands twice or late.
local DAMAGE_KEY = "obsidian.api:player_damage"
local DAMAGE_KEPT = 4
local DAMAGE_SHARED_MAX = 200
local DAMAGE_EVERY = 0.1 -- seconds between looks at the others' requests
local damage = { seq = 0, list = {}, mission = nil, seen = {}, wait = 0 }

-- A player's number in the lobby, the same on every machine: the player object's index, or the
-- place in the game's list of players.
local function player_number(record, place)
	local go = record and record.player_go
	local ok, index = pcall(function() return go:has("index") and go:get("index") or nil end)
	if ok and type(index) == "number" then return index end
	return place
end

local function mission_of(st)
	return tostring(type(st) == "table" and st.mission_seed or 0)
end

local function land(unit, power, through, statuses, owner)
	local live = owner
	if live ~= nil then
		local ok, alive = pcall(game.global("Unit").alive, live)
		if not (ok and alive) then live = nil end
	end
	aux().queue_command_interface(unit, "damageable", "do_damage",
		{ power = power, angle_hit = 0, angle_incidence = 0, owner_unit = live, attacker_unit = live, hit_status_effects = statuses, armorignore = through or nil })
end

-- The text this machine shares: the mission, then each request kept. The oldest go first when it
-- runs past what member data holds.
local function damage_text(mission)
	while true do
		local parts = {}
		for i, d in ipairs(damage.list) do
			parts[i] = d.seq .. "@" .. d.target .. "@" .. string.format("%.1f", d.power) .. "@" .. (d.through and "a" or "") .. "@" .. table.concat(d.statuses or {}, "+")
		end
		local text = mission .. ";" .. table.concat(parts, "|")
		if #text <= DAMAGE_SHARED_MAX or #damage.list == 0 then return text end
		table.remove(damage.list, 1)
	end
end

local function share_damage(st)
	local lobby = game.lobby()
	if not lobby then return false end
	local ok = pcall(lobby.set_member_data, lobby, DAMAGE_KEY, damage_text(mission_of(st)))
	return ok
end

-- The requests in another machine's text: { mission, list = { { seq, target, power, through, statuses } } }.
local function decode_damage(text)
	if type(text) ~= "string" then return nil end
	local mission, rest = text:match("^([^;]*);(.*)$")
	if not mission then return nil end
	local out = { mission = mission, list = {} }
	for entry in rest:gmatch("[^|]+") do
		local seq, target, power, flags, statuses = entry:match("^(%d+)@(%d+)@([%d.]+)@(%a*)@(.*)$")
		if seq then
			local names = {}
			for name in statuses:gmatch("[^+]+") do names[#names + 1] = name end
			out.list[#out.list + 1] = { seq = tonumber(seq), target = tonumber(target), power = tonumber(power), through = flags:find("a") ~= nil, statuses = #names > 0 and names or nil }
		end
	end
	return out
end

-- A hit on any Helldiver, a teammate on another machine included, which lands on the machine that
-- plays the body a moment later. unit: any player's body. power: as a hit's, 0 to 10000. opts.through_armor: no armor stops it.
-- opts.statuses: status templates that go with it. opts.owner: the unit the hit comes from, such as
-- an enemy, for this machine's own players. Answers true once the hit is landed or on its way.
function M.damage(unit, power, opts)
	opts = type(opts) == "table" and opts or {}
	local st = game.state()
	if not game.in_mission() then return false, "not_in_mission" end
	if not (type(power) == "number" and power >= 0 and power <= 10000) then return false, "out_of_range" end
	local templates = game.global("StatusTemplateSettings")
	for _, name in ipairs(opts.statuses or {}) do
		if type(name) ~= "string" or not name:match("^[%w_]+$") or not (templates and templates[name]) then return false, "unknown_status" end
	end
	local through = opts.through_armor == true
	for place, p in ipairs(type(st) == "table" and st.players or {}) do
		local go = p.player_go
		if go and go:exists() and game.avatar(p) == unit then
			if go:owned() then
				land(unit, power, through, opts.statuses, opts.owner)
				return true
			end
			if not game.lobby() then return false, "not_available" end
			if damage.mission ~= mission_of(st) then damage.mission, damage.list = mission_of(st), {} end
			damage.seq = damage.seq + 1
			damage.list[#damage.list + 1] = { seq = damage.seq, target = player_number(p, place), power = power, through = through, statuses = opts.statuses }
			while #damage.list > DAMAGE_KEPT do table.remove(damage.list, 1) end
			if not share_damage(st) then return false, "not_available" end
			return true
		end
	end
	return false, "no_target"
end

-- Every frame: a new mission starts this machine's list empty, and the other machines' requests for
-- this machine's players land here.
function M.tick()
	local st = game.state()
	if not game.in_mission() then
		if next(bubbles) then bubbles = {} end
		return
	end
	if next(bubbles) then tick_bubbles(game.global("ENGINE_DT") or 0.016) end
	local mission = mission_of(st)
	if damage.mission ~= mission then
		damage.mission, damage.list = mission, {}
		share_damage(st)
	end
	damage.wait = damage.wait - (game.global("ENGINE_DT") or 0.016)
	if damage.wait > 0 then return end
	damage.wait = DAMAGE_EVERY
	local lobby = game.lobby()
	if not lobby then return end
	local ok, members = pcall(lobby.members, lobby)
	if not (ok and type(members) == "table") then return end
	local mine = {}
	for place, p in ipairs(type(st) == "table" and st.players or {}) do
		local go = p.player_go
		if go and go:exists() and go:owned() then
			local body = game.avatar(p)
			if body then mine[player_number(p, place)] = body end
		end
	end
	local me = game.global("Network").peer_id()
	for _, peer in ipairs(members) do
		if peer ~= me then
			local got, text = pcall(lobby.member_data, lobby, peer, DAMAGE_KEY)
			local e = got and decode_damage(text)
			if e and e.mission == mission then
				local seen = damage.seen[peer]
				local top = seen and seen.mission == mission and seen.top or nil
				local most = top or 0
				for _, d in ipairs(e.list) do
					if top and d.seq > top and mine[d.target] and d.power <= 10000 then
						local fine = true
						for _, name in ipairs(d.statuses or {}) do
							local templates = game.global("StatusTemplateSettings")
							if not (templates and templates[name]) then fine = false end
						end
						if fine then land(mine[d.target], d.power, d.through, d.statuses, nil) end
					end
					most = math.max(most, d.seq)
				end
				damage.seen[peer] = { mission = mission, top = most }
			end
		end
	end
end

function M.lives()
	local record = game.me()
	return record and record.extra_lives
end

-- Only through the game's setter: the value is under the tamper check. Lives count only alone.
function M.set_lives(n)
	local st = game.state()
	local record = game.me(st)
	if not (record and game.in_mission()) then return false, "not_in_mission" end
	st:set_extra_lives(record, n)
	return true
end

local function teleport(pos, unit)
	local unit, why = my_unit(unit)
	if not unit then return false, why end
	pos = game.vector(pos)
	if not pos then return false, "no_position" end
	local units = game.global("Unit")
	if not (game.master(unit, "mover") and units.mover(unit)) then return false, "seated" end
	local v3 = game.global("Vector3")
	local p = pos
	for _ = 1, 30 do
		if units.mover_fits_at(unit, 1, p) then break end
		p = p + v3(0, 0, 0.1)
	end
	game.command(unit, "mover", "position_teleport", game.box(p))
	return true
end
M.teleport = teleport

function M.teleport_cursor()
	return teleport(world.cursor())
end

function M.teleport_ahead(metres)
	return teleport(world.ahead(metres or 10))
end

function M.teleport_spawn()
	local st = game.state()
	if not (type(st) == "table" and st.respawn_position) then return false, "not_in_mission" end
	return teleport(game.unbox(st.respawn_position))
end

local function objective_position(wanted)
	local st = game.state()
	local mm = type(st) == "table" and st.mission_manager
	if not mm then return nil end
	for _, o in ipairs(mm:get_objectives()) do
		local open = o.state ~= "complete" and o.state ~= "failed"
		if open and wanted(o) and o.position and o.position[1] then return game.unbox(o.position[1]) end
	end
	return nil
end

function M.teleport_objective()
	return teleport(objective_position(function(o) return o.name ~= "mission_objective_extract" end))
end

function M.teleport_extraction()
	local pos = objective_position(function(o) return o.name == "mission_objective_extract" end)
	if not pos then
		for unit in pairs(game.slaves("objective_extract_lz")) do
			pos = game.global("Unit").world_position(unit, 0)
			break
		end
	end
	return teleport(pos)
end

-- Back on the map from wherever the player got stuck.
function M.unstick()
	local unit, why = my_unit()
	if not unit then return false, why end
	local st = game.state()
	if not st.generated_level then return false, "not_in_mission" end
	return teleport(st.generated_level:get_closest_position_on_level(game.global("Unit").world_position(unit, 0)))
end

-- slot: helmet, body or cape, with an index from catalog.cosmetics. Comes back on respawn.
function M.set_cosmetic(slot, index)
	local unit, why = my_unit()
	if not unit then return false, why end
	game.command(unit, "customization", "set_customization", { [slot] = index })
	return true
end

function M.taunt()
	local unit, why = my_unit()
	if not unit then return false, why end
	game.command(unit, "customization", "communication_event", { event = "taunt" })
	return true
end

return M
