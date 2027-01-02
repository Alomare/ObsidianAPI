-- Factors on what the game works out for a Helldiver: movement, damage taken, hits landed, slows, regeneration, the range
-- enemies notice them at, stamina, reloads, changes of weapon and cooldowns. Each is asked from every mod that has a say, and the
-- answers multiplied together (regeneration adds up). A value on the body (the mover's velocity_scale, the health's armor) holds one
-- writer's number and the last one wins; a factor is applied as the game reads the value, on top of whatever
-- is there, so mods that write those values and mods that use a factor don't undo each other.
-- Behind api.player.scale_speed, scale_damage, scale_slow, add_regen, scale_detection and scale_stamina, api.combat.scale_hits,
-- api.gear.scale_reload and scale_swap, and api.stratagems.scale_cooldown. main.lua puts the hooks on.
local game = obsidian.module("lib/game")

local M = {}

local MOST = 100
local lists = { speed = {}, damage = {}, hits = {}, slow = {}, regen = {}, detection = {}, stamina = {}, reload = {}, swap = {}, cooldown = {} }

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

-- Failures in a row after which a function is left out.
local FAILURES = 20

-- What one mod says, or nil. A mod that fails is logged once. One bad moment, such as a body that goes away, doesn't
-- end a factor for the rest of the session: only a function that keeps failing is left out.
local function ask(kind, entry, ...)
	if entry.failed == FAILURES then return nil end
	local ok, f = pcall(entry.run, ...)
	if ok then
		entry.failed = nil
		return type(f) == "number" and f == f and f or nil
	end
	entry.failed = (entry.failed or 0) + 1
	if entry.told then return nil end
	entry.told = true
	obsidian.log(kind .. " factor: " .. tostring(f))
end

-- What the mods make of a Helldiver, as one number; the other arguments are what the kind's function is told. An answer
-- that isn't a number from 0 to 100 counts as none.
function M.of(kind, ...)
	local list = lists[kind]
	if #list == 0 or not allowed() then return 1 end
	local all = 1
	for _, entry in ipairs(list) do
		local f = ask(kind, entry, ...)
		if f and f >= 0 and f <= MOST then all = all * f end
	end
	return all
end

-- The same for a kind that adds up, from -100 to 100 each.
function M.sum(kind, ...)
	local list = lists[kind]
	if #list == 0 or not allowed() then return 0 end
	local all = 0
	for _, entry in ipairs(list) do
		local n = ask(kind, entry, ...)
		if n and n >= -MOST and n <= MOST then all = all + n end
	end
	return all
end

-- Runs one of the game's functions with fields of a table changed for that call alone.
local function with(t, field, value, fn, ...)
	local was = t[field]
	t[field] = value
	local r = game.pack(pcall(fn, ...))
	if t[field] == value then t[field] = was end
	if not r[1] then error(r[2], 0) end
	return unpack(r, 2, r.n)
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

-- HealthComponent.update_masters takes hitpoints_decay a second from everyone who is hurt and standing: below 0, it heals.
local healed = {}
function M.healing(original, self, ...)
	if #lists.regen == 0 or not allowed() then return original(self, ...) end
	local n = 0
	for unit in pairs(game.masters("character")) do
		local more = M.sum("regen", unit)
		local state = more ~= 0 and game.master(unit, "health")
		if state then
			local was = state.hitpoints_decay or 0
			healed[n + 1], healed[n + 2], healed[n + 3] = state, was, was - more
			state.hitpoints_decay = was - more
			n = n + 3
		end
	end
	local ok, err = pcall(original, self, ...)
	for i = 1, n, 3 do
		local state = healed[i]
		if state.hitpoints_decay == healed[i + 2] then state.hitpoints_decay = healed[i + 1] end
		healed[i] = nil
	end
	if not ok then error(err, 0) end
end

-- CharacterSubstateSprint.update_sprint takes the seconds of a sprint from the stamina.
function M.sprinting(original, unit, context, ...)
	if #lists.stamina == 0 then return original(unit, context, ...) end
	local state = context.state
	local before = state.sprint_stamina
	original(unit, context, ...)
	local now = state.sprint_stamina
	if before and now and now < before then
		local f = M.of("stamina", unit)
		if f ~= 1 then state.sprint_stamina = math.max(now, 0.01, before - (before - now) * f) end
	end
end

-- EnemyUtility.check_alert: whether an enemy on patrol raises the alarm at its nearest target.
function M.detecting(original, enemy, range, ...)
	local target = #lists.detection > 0 and type(range) == "number" and enemy.closest_target_unit
	if target and game.global("Unit").alive(target) and game.global("EntityAux").has_component(target, "character") then
		range = range * M.of("detection", target)
	end
	return original(enemy, range, ...)
end

local SLOTS = { "primary_weapon", "sidearm_weapon", "support_weapon" }

-- How fast the weapon's Helldiver reloads it.
local function reload_factor(weapon)
	local aux = game.global("EntityAux")
	if #lists.reload == 0 or not aux.has_component(weapon, "equipment") then return 1 end
	local owner = aux.state(weapon, "equipment").wielder
	if not (owner and game.global("Unit").alive(owner) and aux.has_component(owner, "inventory")) then return 1 end
	local inventory, slot = aux.state(owner, "inventory"), nil
	for _, name in ipairs(SLOTS) do if inventory[name] == weapon then slot = name end end
	local f = M.of("reload", owner, slot, weapon)
	return f > 0 and f or 1
end

-- The "reload" of the weapons with magazines (the firearm, flameweapon and launcher components) takes its length from
-- weapon_info, which the whole kind of weapon shares: the command gets a view of it with other lengths.
function M.reloading(original, self, weapon, context, command, ...)
	if command ~= "reload" or #lists.reload == 0 then return original(self, weapon, context, command, ...) end
	local f, info = reload_factor(weapon), context.state.weapon_info
	if f == 1 or type(info) ~= "table" then return original(self, weapon, context, command, ...) end
	local view = setmetatable({ reload_duration = info.reload_duration and info.reload_duration / f,
		reload_duration_fast = info.reload_duration_fast and info.reload_duration_fast / f }, { __index = info })
	return with(context.state, "weapon_info", view, original, self, weapon, context, command, ...)
end

-- A beam weapon keeps the length in its state, on both sides. lengths: what this wrote and what was there, by state.
local lengths = setmetatable({}, { __mode = "k" })
function M.beam_reloading(original, self, weapon, context, command, ...)
	local state = context.state
	if command == "reload" and state.reload_duration and (lengths[state] or #lists.reload > 0) then
		local l = lengths[state]
		if not l or l.now ~= state.reload_duration then l = { was = state.reload_duration } end
		l.now = l.was / reload_factor(weapon)
		lengths[state], state.reload_duration = l, l.now
	end
	return original(self, weapon, context, command, ...)
end

-- InventoryComponent.command_master: the wait of a change of weapon, and the cooldown a thrown stratagem starts.
function M.inventory(original, self, unit, context, command, data, ...)
	local state = context.state
	if command == "wield" and #lists.swap > 0 then
		local before = state.switch_weapon_time or 0
		original(self, unit, context, command, data, ...)
		local now = state.switch_weapon_time or 0
		if now > before then
			local f = M.of("swap", unit)
			if f > 0 then state.switch_weapon_time = now / f end
		end
		return
	end
	if command == "throw_stratagem" and #lists.cooldown > 0 then
		local settings = game.global("LoadoutSettings")
		local f = M.of("cooldown", unit, settings.stratagems[data] or {})
		if f ~= 1 then
			return with(state, "stratagem_cooldown_multiplier", (state.stratagem_cooldown_multiplier or 1) * f, original, self, unit, context, command, data, ...)
		end
	end
	return original(self, unit, context, command, data, ...)
end

-- StatusSettings, the functions behind each status: how much a slow takes, and the damage of a burn or a poison, which
-- doesn't say what it is, so its element goes on it on the way (combat.lua tells scale_damage's functions).
-- slows: the game's amount of each slow on a Helldiver and the one it has now, by the effect.
local slows = setmetatable({}, { __mode = "k" })
function M.slowing(original, unit, component, effect, state, template, ...)
	if game.global("EntityAux").has_component(unit, "character") then
		local s = { game = template.amount, now = template.amount }
		local f = #lists.slow > 0 and M.of("slow", unit, template.element, effect.template_name) or 1
		if f ~= 1 then
			s.now = math.min(template.amount * f, 1)
			template = setmetatable({ amount = s.now }, { __index = template })
		end
		slows[effect] = s
	end
	return original(unit, component, effect, state, template, ...)
end
-- Snow and water slow for as long as the Helldiver is in them, and may start before anyone knows what they wear: the
-- answer is followed while the slow lasts.
function M.slowed(original, unit, component, state, effect, ...)
	local s = slows[effect]
	if s and not effect.remove and effect.amount == s.now then
		local f = #lists.slow > 0 and M.of("slow", unit, effect.element, effect.template_name) or 1
		local now = math.min(s.game * f, 1)
		if math.abs(now - s.now) > 1e-6 then
			s.now, effect.amount = now, now
			if effect.active then game.global("EntityAux").queue_command_master_interface(unit, "movement", "set_slow", 1 - now) end
		end
	end
	return original(unit, component, state, effect, ...)
end
function M.ticking(original, unit, component, state, effect, ...)
	local aux = game.global("EntityAux")
	if #lists.damage == 0 or not aux.has_component(unit, "character") then return original(unit, component, state, effect, ...) end
	local queue = aux.queue_command_master
	local function tagged(target, name, command, data, ...)
		if command == "do_damage" and type(data) == "table" then data.element = effect.element end
		return queue(target, name, command, data, ...)
	end
	return with(aux, "queue_command_master", tagged, original, unit, component, state, effect, ...)
end

return M
