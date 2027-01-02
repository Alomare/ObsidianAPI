-- Damage by who takes it and by who lands it. Every hit asks HealthComponent or ShieldComponent what it
-- costs, so a hook there reaches them all, and the game still makes the guarded write with the answer. No
-- attacker is passed in: the command that asks has it, and `striker` holds it meanwhile. Each player's game
-- works out its own hits, so everyone in a lobby should use the same numbers.
local game = obsidian.module("lib/game")
local effects = obsidian.module("lib/effects")
local factors = obsidian.module("lib/factors")

local M = {}

local MOST = 100

-- Read inside the hooks, which the session gate turns off, so there's nothing to undo.
local function nothing() end

effects.define({ id = "damage_to_players", remove = nothing })
effects.define({ id = "damage_to_enemies", remove = nothing })

-- Who lands the hit being worked out, on whom, and the command's data.
local striker, struck, striking = nil, nil, nil

-- Runs a command that works out a hit with its attacker at hand.
local function with_striker(data, original, self, unit, ...)
	if not (factors.any("damage") or factors.any("hits") and data.owner_unit ~= nil) then return original(self, unit, ...) end
	local was_striker, was_struck, was_striking = striker, struck, striking
	striker, struck, striking = data.owner_unit, unit, data
	local ok, a, b, c = pcall(original, self, unit, ...)
	striker, struck, striking = was_striker, was_struck, was_striking
	if not ok then error(a, 0) end
	return a, b, c
end

-- What the mods make of this hit, by who lands it.
local function hit_factor(unit)
	if striker == nil or struck ~= unit then return 1 end
	return factors.of("hits", striker, unit)
end

-- The element of the statuses a hit leaves: fire or poison before any other, as both do damage.
local function element_of(statuses)
	local templates, first = game.global("StatusTemplateSettings"), nil
	for _, name in ipairs(type(statuses) == "table" and statuses or {}) do
		local element = templates and templates[name] and templates[name].element
		if element == "fire" or element == "poison" then return element end
		first = first or element
	end
	return first
end

-- How far a hit comes from where the Helldiver faces, in degrees: 0 ahead, 180 behind, nil when nothing says. The game's
-- angle_hit is right for a blast. For a bullet it's the point of the body it touched, so who shoots comes first, and it
-- is 0 when the game didn't look.
local function angle_of(unit, data, kind)
	if kind == "status" then return nil end
	local U = game.global("Unit")
	if kind ~= "explosion" or (data.angle_hit or 0) == 0 then
		for _, source in ipairs({ data.attacker_unit or false, data.owner_unit or false }) do
			if source and source ~= unit and U.alive(source) then
				local at, from = U.world_position(unit, 0), U.world_position(source, 0)
				local faces = game.global("Quaternion").forward(U.world_rotation(unit, 0))
				local x, y = from.x - at.x, from.y - at.y
				if x * x + y * y > 0.01 then
					return math.abs(math.deg(math.atan2(faces.x * y - faces.y * x, faces.x * x + faces.y * y)))
				end
			end
		end
	end
	if (data.angle_hit or 0) == 0 then return nil end
	local angle = math.abs(math.deg(data.angle_hit)) % 360
	return angle > 180 and 360 - angle or angle
end

-- What the functions of api.player.scale_damage hear of the hit on a Helldiver: nil outside one. Every kind of attack
-- fills the command in its own way: an explosion always says whether it goes through shields, and a tick of a burn or a
-- poison has the element factors.ticking gave it.
local function told(unit)
	local data = struck == unit and striking
	if not data then return nil end
	local attacker, kind = data.attacker_unit, nil
	if data.element then
		kind = "status"
	elseif data.damage_type == "melee" then
		kind = "melee"
	elseif data.ignore_shields ~= nil then
		kind = "explosion"
	elseif attacker and game.global("Unit").alive(attacker) and game.global("EntityAux").has_component(attacker, "flameweapon") then
		kind = "flame"
	end
	return { owner_unit = data.owner_unit, attacker_unit = attacker, kind = kind,
		element = data.element or element_of(data.hit_status_effects), angle = angle_of(unit, data, kind) }
end

local function scale_of(unit)
	local aux = game.global("EntityAux")
	if aux.has_component(unit, "character") then
		local scale = (effects.get("damage_to_players") or 1) * (factors.any("damage") and factors.of("damage", unit, told(unit)) or 1)
		return scale ~= 1 and scale
	end
	if aux.has_component(unit, "enemy") then return effects.get("damage_to_enemies") end
	return false
end

-- Hits the players of this machine land, and hits that would kill one of them. A player's game works
-- out its players' hits: HealthComponent.command_master when this machine runs the victim,
-- filter_slave_command when another one does. Each asks calculate_damage once, first, so the hook
-- there knows which hit it's pricing (`current`), and the listeners hear of it once the command is done.
local hit_list, fatal_list = {}, {}
local current = nil

local function noop() end

-- As events do it: each function a hook on a table of its own, so it runs as its mod, and not at all
-- once that mod is off.
local function listen(list, fn)
	if type(fn) ~= "function" then return false, "bad_type" end
	local entry = { fn = fn, run = noop }
	obsidian.hook(entry, "run", function(_, ...) return fn(...) end)
	list[#list + 1] = entry
	return true
end

-- The list without fn: a new one, so a function can take itself off while its hit is going round.
local function without(list, fn)
	local kept = {}
	for _, entry in ipairs(list) do
		if entry.fn ~= fn then kept[#kept + 1] = entry end
	end
	return kept
end

local function own_player(unit)
	local aux = game.global("EntityAux")
	return unit ~= nil and game.global("Unit").alive(unit) and aux.owned(unit) and aux.has_component(unit, "character")
end

local SLOTS = { "primary_weapon", "sidearm_weapon", "support_weapon" }

local function slot_of(owner, weapon)
	local inv = game.master(owner, "inventory")
	for _, slot in ipairs(SLOTS) do
		if inv and weapon ~= nil and inv[slot] == weapon then return slot end
	end
	return nil
end

-- The hit that kills is cut to what kills: hitpoints travel as a small integer, and nothing in the
-- game expects a hit far past the end.
function M.health(original, unit, ...)
	-- A wrap runs in any lobby: the scale is a session change, so only where session mods are cleared.
	local allowed = not game.session_mode or obsidian.session.cleared()
	local scale = allowed and scale_of(unit)
	local landed = allowed and hit_factor(unit) or 1
	if landed ~= 1 then scale = (scale or 1) * landed end
	local here = current
	if here and (here.unit ~= unit or here.priced) then here = nil end
	if not (scale or here) then return original(unit, ...) end
	local damage, zone, kills = original(unit, ...)
	if here then here.priced = true end
	if here and here.spare then
		here.damage = 0
		return 0, zone, false
	end
	if damage <= 0 then return damage, zone, kills end
	local state = game.global("EntityAux").state(unit, "health")
	if scale then
		local most = math.max(damage, state.hitpoints - state.constitution + 1)
		damage = math.min(damage * scale, most)
		kills = state.hitpoints - damage <= state.constitution
	end
	-- The master's own count: hitpoints catches up with it a frame later, and a volley lands in one.
	if here and here.fatal then
		local hp = state.hitpoints_real or state.hitpoints
		if hp - damage <= state.constitution then
			for _, entry in ipairs(fatal_list) do
				local ok, spare = pcall(entry.run, unit, damage)
				if ok and spare then
					damage, kills = math.max(hp - 1, 0), false
					break
				end
			end
		end
	end
	if here then here.damage = damage end
	return damage, zone, kills
end

-- Where a hit landed, as a plain { x, y, z }: weapons and explosions box it in the hit. nil when it doesn't.
local function position_of(data)
	if data.position == nil then return nil end
	local ok, v = pcall(game.unbox, data.position)
	if not ok or v == nil then return nil end
	local ok2, x, y, z = pcall(function() return v.x, v.y, v.z end)
	if not ok2 or type(x) ~= "number" then return nil end
	return { x = x, y = y, z = z }
end

-- Whether a hit costs nothing at all: main.lua sets it to the bots' mech_friendly_fire check.
local function spares() return false end
function M.spare_with(fn) spares = fn end

-- Hearing hits changes nothing in the game, so it runs in any lobby, for client mods too. Sparing a
-- player changes the game, so only where session mods are cleared. A hit on a player another machine
-- runs is worked out here too, and that machine takes the lower of its own sum and this one.
local function command(master)
	return function(original, self, unit, ctx, name, data, ...)
		if name ~= "do_damage" or type(data) ~= "table" then return original(self, unit, ctx, name, data, ...) end
		local ok, sure = pcall(spares, data.owner_unit, unit)
		local spare = ok and sure and (not game.session_mode or obsidian.session.cleared())
		if #hit_list == 0 and #fatal_list == 0 and not spare then return with_striker(data, original, self, unit, ctx, name, data, ...) end
		local cleared = not game.session_mode or obsidian.session.cleared()
		local hitter = #hit_list > 0 and own_player(data.owner_unit)
		local fatal = cleared and master and #fatal_list > 0 and own_player(unit)
		if not (hitter or fatal or spare) then return with_striker(data, original, self, unit, ctx, name, data, ...) end
		local outer = current
		current = { unit = unit, fatal = fatal, spare = spare }
		local a, b, c = with_striker(data, original, self, unit, ctx, name, data, ...)
		local done = current
		current = outer
		if hitter and done.damage and done.damage > 0 then
			local hit = { damage = done.damage, owner_unit = data.owner_unit, attacker_unit = data.attacker_unit,
				slot = slot_of(data.owner_unit, data.attacker_unit), position = position_of(data) }
			for _, entry in ipairs(hit_list) do
				local ok, err = pcall(entry.run, unit, hit)
				if not ok then obsidian.log("combat on_hit: " .. tostring(err)) end
			end
		end
		return a, b, c
	end
end
M.command_master = command(true)
M.filter_slave_command = command(false)
-- The shield's two commands: nothing to hear there, only who lands the hit.
function M.shield_command(original, self, unit, ctx, name, data, ...)
	if name ~= "do_damage" or type(data) ~= "table" then return original(self, unit, ctx, name, data, ...) end
	return with_striker(data, original, self, unit, ctx, name, data, ...)
end

-- fn(owner_unit, victim) answers what a hit costs its victim, by who lands it: 1.05 for 5% more, 1 or nil for
-- no change. owner_unit is the Helldiver, or the enemy, behind the weapon, grenade, strike or turret; victim is
-- anything with health, and its shield counts too. All functions multiply, with api.combat.scale too. Every
-- machine works out every hit and the one that runs the victim decides, so answer the same on every machine.
function M.scale_hits(fn) return factors.add("hits", fn) end
-- Stops a function given to scale_hits.
function M.unscale_hits(fn) return factors.remove(fn) end

-- fn(victim, hit) for every hit a player of this machine lands that costs health, whichever machine
-- runs the victim, in any lobby: client mods can listen too. hit: damage, owner_unit (the player),
-- attacker_unit (a weapon, a grenade, a projectile...), slot (primary_weapon, sidearm_weapon or
-- support_weapon when attacker_unit is a weapon in the player's inventory, else nil) and position (where
-- it landed, { x, y, z }, when the hit says). Teammates and the player's own body count as victims too.
function M.on_hit(fn) return listen(hit_list, fn) end
function M.off_hit(fn)
	hit_list = without(hit_list, fn)
	return true
end

-- fn(unit, damage) for a hit that would kill a player of this machine. Answering true spares them: the
-- hit leaves them 1 hitpoint, or a downed player where they were. The first true wins.
function M.on_fatal(fn) return listen(fatal_list, fn) end
function M.off_fatal(fn)
	fatal_list = without(fatal_list, fn)
	return true
end

function M.shield(original, unit, ...)
	-- A shield is no part of the body: the factors of api.player.scale_damage leave it alone.
	local aux = game.global("EntityAux")
	local scale
	if aux.has_component(unit, "character") then scale = effects.get("damage_to_players") else scale = scale_of(unit) end
	local landed = hit_factor(unit)
	if landed ~= 1 then scale = (scale or 1) * landed end
	if not scale then return original(unit, ...) end
	local damage, broken, extra = original(unit, ...)
	if damage <= 0 then return damage, broken, extra end
	damage = damage * scale
	local state = game.global("EntityAux").state(unit, "shield")
	return damage, state.shieldpoints - damage <= 0, extra
end

local function usable(value)
	return value == nil or value == false or (type(value) == "number" and value == value and value >= 0 and value <= MOST)
end

-- t: players, enemies. A multiplier from 0 to 100; 1 or false leaves that side alone, and a side
-- left out stays as it is.
function M.scale(t)
	if type(t) ~= "table" then return false, "bad_type" end
	if not (usable(t.players) and usable(t.enemies)) then return false, "out_of_range" end
	if t.players ~= nil then effects.set("damage_to_players", t.players ~= 1 and t.players) end
	if t.enemies ~= nil then effects.set("damage_to_enemies", t.enemies ~= 1 and t.enemies) end
	return true
end

return M
