-- Factors on the Helldivers' movement, on the damage they take and on the hits they land, asked from every mod that
-- has a say and multiplied together. A value on the body (the mover's velocity_scale, the health's armor) holds one
-- writer's number and the last one wins; a factor is applied as the game reads the value, on top of whatever
-- is there, so mods that write those values and mods that use a factor don't undo each other.
-- Pure but for the game's tables: src of api.player.scale_speed and scale_damage, and api.combat.scale_hits.
local game = obsidian.module("lib/game")

local M = {}

local MOST = 100
local lists = { speed = {}, damage = {}, hits = {} }

local function noop() end

-- As events do it: each function a hook on a table of its own, so it runs as its mod, and not at all
-- once that mod is off.
function M.add(kind, fn)
	if type(fn) ~= "function" then return false, "bad_type" end
	for _, entry in ipairs(lists[kind]) do
		if entry.fn == fn then return true end
	end
	local entry = { fn = fn, run = noop }
	obsidian.hook(entry, "run", function(_, ...) return fn(...) end)
	table.insert(lists[kind], entry)
	return true
end

function M.remove(fn)
	-- New lists: a function can take itself off while it is being asked.
	for kind, list in pairs(lists) do
		local kept = {}
		for _, entry in ipairs(list) do
			if entry.fn ~= fn then kept[#kept + 1] = entry end
		end
		lists[kind] = kept
	end
	return true
end

local function allowed() return not game.session_mode or obsidian.session.cleared() end

function M.any(kind) return #lists[kind] > 0 end

-- What the mods make of a Helldiver, as one number; for hits, of the unit that landed one and its victim. An answer that isn't a number from 0 to 100 counts as
-- none, and a mod that fails is logged once and left out from then on.
function M.of(kind, unit, victim)
	local list = lists[kind]
	if #list == 0 or not allowed() then return 1 end
	local all = 1
	for _, entry in ipairs(list) do
		if not entry.failed then
			local ok, f = pcall(entry.run, unit, victim)
			if not ok then
				entry.failed = true
				obsidian.log("scale_" .. kind .. ": " .. tostring(f))
			elseif type(f) == "number" and f >= 0 and f <= MOST then
				all = all * f
			end
		end
	end
	return all
end

-- MoverComponent.update_masters turns velocity_scale into this frame's movement, for every state: walking,
-- sprinting tired or not, prone, carrying. The factor is on it only while the game reads it.
local touched = {}
function M.movers(original, self, ...)
	if #lists.speed == 0 or not allowed() then return original(self, ...) end
	local n = 0
	for unit in pairs(game.masters("character")) do
		local f = M.of("speed", unit)
		local state = f ~= 1 and game.master(unit, "mover")
		if state then
			touched[n + 1], touched[n + 2], touched[n + 3] = state, state.velocity_scale or false, (state.velocity_scale or 1) * f
			state.velocity_scale = touched[n + 3]
			n = n + 3
		end
	end
	local ok, err = pcall(original, self, ...)
	for i = 1, n, 3 do
		local state = touched[i]
		if state.velocity_scale == touched[i + 2] then state.velocity_scale = touched[i + 1] or nil end
		touched[i] = nil
	end
	if not ok then error(err, 0) end
end

return M
