-- The ship's Encyclopedia: pages and entries of mods, among the game's own and looking like them.

-- How it works. The game draws EncyclopediaSettings.information, a list of pages (Bug Database), each with a list of
-- entries (Scout). A mod's go in as tables of the same form when the screen opens. What the player found is a key in
-- the game's save per enemy; for a mod's entry the same is kept by this library (obsidian.save_data, key
-- "encyclopedia"), so the game's save never holds a name the game doesn't have. All of it is this player's alone, so
-- it runs in any lobby.
local game = obsidian.module("lib/game")

local M = {}

local KEY = "encyclopedia"
local MENU = "menu/menu" -- the material every gui of the ship's menus lists
local GROUPS = { bugs = "enc_bug", cyborgs = "enc_cyborg", illuminates = "enc_illuminate", helldivers = "enc_helldivers",
	tactical = "enc_tactical", field = "enc_field", strategic = "enc_strategic", galaxy = "enc_galaxy" }
-- The four facts of the game's enemies, in the game's order, and the game's words for each: names of game texts.
local FACTS = {
	{ "danger", "attr_danger", { none = "attr_none_danger", negligible = "attr_negligable", low = "attr_low", medium = "attr_medium", high = "attr_high", extreme = "attr_extreme" } },
	{ "weapons", "attr_weapons", { none = "attr_none_weapons", talons = "attr_talons", claws = "attr_claws", jaws = "attr_jaws", poison = "attr_poison", tentacles = "attr_tentacles",
		firearms = "attr_firearms", chainfist = "attr_chainfist", gatling_gun = "attr_gatlinggun", cannon = "attr_cannon", nanotech = "attr_nanotech", nanowall = "attr_nanowall",
		electrowhip = "attr_electrowhip", erp = "attr_erp" } },
	{ "resilience", "attr_resilience", { low = "attr_low", medium = "attr_medium", high = "attr_high", extreme = "attr_extreme" } },
	{ "armor", "attr_armor", { none = "attr_none_armor", light = "attr_light", medium = "attr_medium", heavy = "attr_heavy" } },
}
local IS_FACT = { danger = true, weapons = true, resilience = true, armor = true }

local defs, order = {}, {}
local entry_of = setmetatable({}, { __mode = "k" }) -- the game's table of an entry -> its def

-- name -> "new" or "seen", for what was found.
local store = obsidian.save_data or obsidian.storage
local found, unsaved = {}, false
for name, how in tostring(store.get(KEY) or ""):gmatch("([%w_]+)=(%l+)") do found[name] = how end

local function set_found(name, how)
	if found[name] == how then return end
	found[name], unsaved = how, true
end

local function everything()
	local p = game.global("ProgressionSettings")
	return type(p) == "table" and p.unlock_all == true
end

local function is_words(v, max)
	if type(v) == "string" then return v ~= "" and #v <= max end
	if type(v) ~= "table" or next(v) == nil then return false end
	for lang, s in pairs(v) do
		if type(lang) ~= "string" or type(s) ~= "string" or #s > max then return false end
	end
	return true
end

local function check(def)
	if type(def) ~= "table" then return "bad_type" end
	if type(def.name) ~= "string" or not def.name:match("^[%w_]+$") or #def.name > 64 then return "bad_name" end
	if defs[def.name] then return "taken" end
	if not is_words(def.title, 200) or not is_words(def.description, 6000) then return "bad_type" end
	for _, k in ipairs({ "group", "before", "after", "picture", "picture_material" }) do
		if def[k] ~= nil and type(def[k]) ~= "string" then return "bad_type" end
	end
	if def.picture_material ~= nil and def.picture == nil then return "bad_type" end
	if def.locked ~= nil and type(def.locked) ~= "boolean" then return "bad_type" end
	if def.facts == nil then return nil end
	if type(def.facts) ~= "table" then return "bad_type" end
	for k, v in pairs(def.facts) do
		if type(k) == "number" then
			if type(v) ~= "table" or not is_words(v[1], 60) or not is_words(v[2], 60) then return "bad_type" end
		elseif not IS_FACT[k] then
			return "unknown"
		elseif not is_words(v, 60) then
			return "bad_type"
		end
	end
	return nil
end

-- The name of a game text that shows these words.
local function text(key, words)
	obsidian.game_text(key, words)
	return key
end

local function facts_of(def, key)
	if not def.facts then return nil end
	local out = {}
	for _, f in ipairs(FACTS) do
		local v = def.facts[f[1]]
		if v ~= nil then out[#out + 1] = { f[2], type(v) == "string" and f[3][v] or text(key .. "_" .. f[1], v) } end
	end
	for i, v in ipairs(def.facts) do
		out[#out + 1] = { text(key .. "_fact" .. i, v[1]), text(key .. "_value" .. i, v[2]) }
	end
	return out
end

-- The picture to draw: "" is the game's empty one. A name that no material of the menu's gui has is assumed fatal, so
-- a mod's own is named only when the deploy has the material and the gui lists it. A gui takes its list when it is made,
-- so a material that comes while the ship is on screen waits for the next one.
local listed, late = {}, {}

local function picture_of(def)
	if def.picture == nil then return "" end
	if def.picture_material == nil then return def.picture end
	local ui, material = obsidian.ui, def.picture_material
	if listed[material] then return def.picture end
	if type(ui) == "table" and type(ui.list_with) == "function" and ui.list_with(material, MENU) == true then
		listed[material], late[material] = true, game.on_ship() or nil
		return def.picture
	end
	obsidian.log("encyclopedia " .. def.name .. ": no material " .. def.picture_material .. ", so no picture")
	return ""
end

local function place(list, d)
	for _, e in ipairs(list) do
		if e == d.entry then return end
	end
	local at = #list + 1
	for i, e in ipairs(list) do
		local own = entry_of[e]
		if d.before and (e.name == d.before or (own and own.name == d.before)) then at = i break end
		if d.after and (e.name == d.after or (own and own.name == d.after)) then at = i + 1 break end
	end
	table.insert(list, at, d.entry)
end

-- Puts what mods made in the game's list, once each: pages first, so an entry finds the page of a mod made after it.
local function put()
	local all = game.global("EncyclopediaSettings")
	local pages = type(all) == "table" and all.information
	if type(pages) ~= "table" then return end
	for _, d in ipairs(order) do d.entry.image = late[d.material] and "" or d.image end
	for _, d in ipairs(order) do
		if not d.group then place(pages, d) end
	end
	for _, d in ipairs(order) do
		for _, page in ipairs(d.group and pages or {}) do
			local own = entry_of[page]
			if page.name == (GROUPS[d.group] or d.group) or (own and own.name == d.group) then
				page.entries = page.entries or {}
				place(page.entries, d)
			end
		end
	end
end

local function is_known(d) return not d.locked or found[d.name] ~= nil or everything() end

-- Makes a page or an entry of the Encyclopedia, for this player alone. def:
--   name         its key, letters, digits and _ ("mymod_beast"); must be new
--   title, description  its words: a string, or { en = ..., fr = ..., es = ..., ["pt-BR"] = ..., ["zh-CN"] = ..., ru = ... }
--   group        the page it goes in: "bugs", "cyborgs", "illuminates", "helldivers", "tactical", "field", "strategic",
--                "galaxy", or the name of a page a mod made. Without one it is a page of the first list
--   before, after  the name of an entry to stand next to: a mod's, or one of the game's ("enc_bug_tank"); the end if
--                neither is there
--   facts        the lines beside the picture: { danger = "high", weapons = "claws", resilience = "low", armor =
--                "heavy" }, each one of the game's words or any other words, then lines of any kind, { { "Habitat", "Caves" } }
--   picture      the name of a picture the menus have ("encyclopedia_enemy_bug_tank"), or one of picture_material;
--                without one the game's empty picture shows. An entry's is drawn 256 by 360, a page's 600 by 200
--   picture_material  a material the mod ships in the boot bundle that holds the picture
--   locked       true for one that reads Unknown until api.encyclopedia.discover
-- Answers { name }, or nil and a reason.
function M.define(def)
	local why = check(def)
	if why then return nil, why end
	local key = "enc_mod_" .. def.name
	local page = def.group == nil
	local d = { name = def.name, group = def.group, before = def.before, after = def.after, locked = def.locked == true,
		image = picture_of(def), material = def.picture_material or "" }
	d.entry = {
		name = text(key, def.title), description = text(key .. "_d", def.description),
		layout = page and "horizontal" or "vertical", image = d.image, image_size = page and { 600, 200 } or { 256, 360 },
		attributes = not page and facts_of(def, key) or nil,
	}
	entry_of[d.entry] = d
	defs[def.name] = d
	order[#order + 1] = d
	return { name = def.name }
end

-- The player found a locked entry: it can be read from now on, and is marked new until it was looked at. It stays
-- found in later launches. false and "unknown" for a name nobody made.
function M.discover(name)
	if not defs[name] then return false, "unknown" end
	if defs[name].locked and not found[name] then set_found(name, "new") end
	return true
end

-- Whether the player can read an entry a mod made; nil for a name nobody made.
function M.known(name)
	local d = defs[name]
	if not d then return nil end
	return is_known(d)
end

-- What mods made so far: { name, group, known }.
function M.list()
	local out = {}
	for i, d in ipairs(order) do out[i] = { name = d.name, group = d.group, known = is_known(d) } end
	return out
end

local installed = false

function M.install()
	if installed then return end
	installed = true
	local wrap = obsidian.wrap or obsidian.hook
	wrap("MenuScreenEncyclopedia", "on_enter", function(original, ...)
		put()
		return original(...)
	end)
	wrap("MenuScreenEncyclopedia", "is_unlocked", function(original, self, entry, ...)
		local d = entry_of[entry]
		local open, new
		if d then
			if not is_known(d) then return nil end
			open, new = true, d.locked and found[d.name] == "new"
		else
			open, new = original(self, entry, ...)
		end
		if everything() then return open, false end
		-- A page shows the mark of what is new inside it.
		if open and not new and type(entry.entries) == "table" then
			for _, e in ipairs(entry.entries) do
				local own = entry_of[e]
				if own and own.locked and found[own.name] == "new" then new = true end
			end
		end
		return open, new
	end)
	wrap("MenuScreenEncyclopedia", "mark_viewed", function(original, self, entry, ...)
		local d = entry_of[entry]
		if not d then return original(self, entry, ...) end
		if found[d.name] == "new" then set_found(d.name, "seen") end
	end)
end

-- Writes what was found, from this library's frame: obsidian.save_data keeps a value with the mod that is running.
function M.tick()
	if next(late) and not game.on_ship() then late = {} end
	if not unsaved then return end
	unsaved = false
	local parts = {}
	for name, how in pairs(found) do parts[#parts + 1] = name .. "=" .. how end
	table.sort(parts)
	store.set(KEY, table.concat(parts, ";"))
end

return M
