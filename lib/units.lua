-- New networked units: a unit a mod ships, made known to the game as one of its own. The game keeps every
-- unit it can spawn on the network in four generated tables, read as its states start: which settings file a
-- unit has, the list of those files, the unit's number on the network, and the kind of network object it is.
-- A unit missing from them ends the game when an entity is spawned with it.
--
-- The number is the place in a list, so it has to be the same on every machine. The units of every mod go in
-- here together, by path, whatever order the mods made them in.
local game = obsidian.module("lib/game")

local M = {}

local defs, order = {}, {} -- path -> { path, base, settings }; and the paths
local tables = {}          -- the generated tables the game has read, by name
local FILES = { "settings_paths", "units_with_settings", "unit_paths", "unit_path_to_network_object" }

local ADD = {}
function ADD.settings_paths(t, def)
	local path = def.settings
	if path == nil then return end -- the base's, which is there
	for _, p in ipairs(t) do
		if p == path then return end
	end
	t[#t + 1] = path
end
function ADD.units_with_settings(t, def)
	t[def.path] = def.settings or t[def.base]
end
function ADD.unit_paths(t, def)
	if t[def.path] ~= nil then return end
	t[#t + 1] = def.path
	t[def.path] = #t
end
function ADD.unit_path_to_network_object(t, def)
	local entry = {}
	for k, v in pairs(t[def.base]) do entry[k] = v end
	t[def.path] = entry
end

-- Whether a table has the base; the list of settings files names no units.
local function has_base(name, t, def)
	return name == "settings_paths" or t[def.base] ~= nil
end

local function add(name, t, def)
	if has_base(name, t, def) then
		ADD[name](t, def)
	else
		obsidian.log("units: " .. def.path .. " not added: the game has no unit " .. def.base)
	end
end

local function is_path(v) return type(v) == "string" and v ~= "" and #v <= 200 end

local function check(def)
	if type(def) ~= "table" or not is_path(def.path) or not is_path(def.base) or (def.settings ~= nil and not is_path(def.settings)) then return "bad_type" end
	if defs[def.path] or def.path == def.base then return "taken" end
	-- A base is one of the game's, so what it is doesn't hang on the order of two mods.
	if defs[def.base] then return "not_available" end
	local t = tables.unit_paths
	if t then
		if t[def.path] ~= nil then return "taken" end
		if t[def.base] == nil then return "not_available" end
	end
	return nil
end

-- Makes a unit a mod ships one the game can spawn on the network, as a copy of what one of the game's is.
-- def, or a list of them:
--   path      the unit, as the mod's resource is named ("equipment/mymod_rifle")
--   base      the unit of the game's it was made from ("equipment/wep_assaultrifle_01"): the same kind of
--             network object, with the same components
--   settings  the settings file it reads, a Lua resource the mod ships; the base's if nil. The unit itself
--             names it too, in settings_path, and both have to be the same
-- Call it from the main chunk, before the game reads its lists. Every machine needs the same units, so the mod
-- has "every_player": true. Answers true, or nil, why and the path it's about; then none of the list is added.
function M.define(def)
	local list = type(def) == "table" and def.path == nil and def or { def }
	if #list == 0 then return nil, "bad_type" end
	local seen = {}
	for _, d in ipairs(list) do
		local why = check(d)
		if not why and seen[d.path] then why = "taken" end
		if why then return nil, why, type(d) == "table" and d.path or nil end
		seen[d.path] = true
	end
	for _, d in ipairs(list) do
		local own = { path = d.path, base = d.base, settings = d.settings }
		defs[own.path] = own
		order[#order + 1] = own.path
		for _, name in ipairs(FILES) do
			if tables[name] then add(name, tables[name], own) end
		end
	end
	return true
end

-- Whether a unit was made with define.
function M.is_custom(path)
	return path ~= nil and defs[path] ~= nil
end

-- The units made so far: { path, base, settings }.
function M.list()
	local out = {}
	for i, path in ipairs(order) do
		local d = defs[path]
		out[i] = { path = d.path, base = d.base, settings = d.settings }
	end
	return out
end

-- A function answering whether the mod calling now may use what only its players have: in a cleared lobby
-- where everyone runs it, when it asks for that. For the custom items of this library.
function M.gate()
	local probe = { run = function() return false end }
	obsidian.hook(probe, "run", function() return true end)
	return function() return probe.run() == true end
end

function M.install()
	for _, name in ipairs(FILES) do
		obsidian.on_require("lua/generated/" .. name, function(t)
			if type(t) ~= "table" or tables[name] == t then return end
			tables[name] = t
			local paths = {}
			for i, path in ipairs(order) do paths[i] = path end
			table.sort(paths)
			for _, path in ipairs(paths) do add(name, t, defs[path]) end
		end)
	end
end

return M
