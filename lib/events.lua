-- Events: hearing what happens in a mission, without polling. The game tells its listeners through
-- an event delegate, a new one per game state. It has no pcall, so that is done here. Each function a
-- mod gives is a hook on a small table of its own: the loader then runs it protected, as that mod,
-- with the session gate of that mod, and not at all once the mod is off. So a client mod hears events
-- in any lobby, while a session mod hears them only in a cleared one, whatever scope this library runs
-- in. Hearing changes nothing, so the delegate is joined in any lobby.
local game = obsidian.module("lib/game")
local gear = obsidian.module("lib/gear")

local M = { delegate = nil }

-- The game's own names. What each one carries is in the wiki.
M.NAMES = { "on_enemy_killed", "on_enemy_spawned", "on_player_death", "on_objective_completed", "on_stratagem_activated", "on_avatar_extract",
	"on_killed", "on_dead", "on_health_downed", "on_damage_taken", "on_health_received", "on_stratagem_pre_activated", "on_stratagem_used",
	"on_stratagem_wielded", "on_extract_shuttle_landed", "on_add_to_stat", "on_pause", "on_mission_end" }

-- Events of this library, about the main player's own weapon. on_weapon_fired(weapon, unit, slot): each
-- shot, told by the statistic the game counts it with, so any kind of weapon, with infinite ammo too.
-- on_reload_started(weapon, unit, slot): looked for each frame while a mod listens. slot:
-- primary_weapon, sidearm_weapon or support_weapon.
M.OWN = { "on_weapon_fired", "on_reload_started" }

local lists = {}
local listener = {}
local wanted = false

local function noop() end

local function dispatch(name, ...)
	for _, entry in ipairs(lists[name]) do
		local ok, err = pcall(entry.run, ...)
		if not ok then obsidian.log("event " .. name .. ": " .. tostring(err)) end
	end
end

for _, name in ipairs(M.NAMES) do
	lists[name] = {}
	listener[name] = function(_, ...) dispatch(name, ...) end
end

for _, name in ipairs(M.OWN) do lists[name] = {} end

-- The game counts a shot for the one who fired it: the main player's, with a weapon in hand, not a
-- vehicle's gun.
local count_stat = listener.on_add_to_stat
listener.on_add_to_stat = function(_, unit, stat, ...)
	if stat == "shots" and #lists.on_weapon_fired > 0 and unit == game.my_unit() then
		local character = game.master(unit, "character")
		local weapon, slot = gear.held(unit)
		if weapon and not (character and character.current_seat_unit) then dispatch("on_weapon_fired", weapon, unit, slot) end
	end
	return count_stat(_, unit, stat, ...)
end

local reloading -- the weapon in hand that was reloading last frame

local function watch_reload()
	local unit = game.my_unit()
	local weapon, slot = gear.held(unit)
	local now
	if weapon then
		local ok, state = pcall(game.global("EntityAux").state_master_interface, weapon, "weapon")
		if ok and type(state) == "table" and state.is_reloading then now = weapon end
	end
	local was = reloading
	reloading = now
	if now and now ~= was then dispatch("on_reload_started", weapon, unit, slot) end
end

function M.on(name, fn)
	if not lists[name] then return false, "unknown_event" end
	if type(fn) ~= "function" then return false, "bad_type" end
	local entry = { fn = fn, run = noop }
	obsidian.hook(entry, "run", function(_, ...) return fn(...) end)
	local list = lists[name]
	list[#list + 1] = entry
	wanted = true
	return true
end

-- A new list each time, so a function can take itself off while its event is going round.
function M.off(name, fn)
	if not lists[name] then return false, "unknown_event" end
	local kept = {}
	for _, entry in ipairs(lists[name]) do
		if entry.fn ~= fn then kept[#kept + 1] = entry end
	end
	lists[name] = kept
	return true
end

-- Registering twice on one delegate fails an assert, so this remembers the one it joined. Nothing
-- joins until a mod has asked for an event.
function M.tick()
	if not wanted then return end
	local st = game.state()
	local delegate = type(st) == "table" and st.event_delegate
	if delegate and delegate ~= M.delegate then
		M.delegate = delegate
		delegate:register(listener, unpack(M.NAMES))
	end
	if #lists.on_reload_started > 0 then watch_reload() else reloading = nil end
end

return M
