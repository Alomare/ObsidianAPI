-- Obsidian API: a runtime other mods build on. Nothing here does anything by itself. A mod lists
-- "obsidian.api" in requires and asks for it with obsidian.import("obsidian.api").
local game = obsidian.module("lib/game")
local effects = obsidian.module("lib/effects")
local edits = obsidian.module("lib/edits")
local console = obsidian.module("lib/console")
local data = obsidian.module("lib/data")
local catalog = obsidian.module("lib/catalog")
local world = obsidian.module("lib/world")
local player = obsidian.module("lib/player")
local gear = obsidian.module("lib/gear")
local stratagems = obsidian.module("lib/stratagems")
local enemies = obsidian.module("lib/enemies")
world.enemies = enemies
local mission = obsidian.module("lib/mission")
local progress = obsidian.module("lib/progress")
local events = obsidian.module("lib/events")
local combat = obsidian.module("lib/combat")
local vehicles = obsidian.module("lib/vehicles")
local lobby = obsidian.module("lib/lobby")
local audio = obsidian.module("lib/audio")
local music = obsidian.module("lib/music")
local ui = obsidian.module("lib/ui")
local encyclopedia = obsidian.module("lib/encyclopedia")
local map = obsidian.module("lib/map")
local bots = obsidian.module("lib/bots")
local nav = obsidian.module("lib/nav")
local brain = obsidian.module("lib/brain")
local mod_settings = obsidian.module("lib/mod_settings")
local units = obsidian.module("lib/units")
local custom = obsidian.module("lib/custom")
local arms = obsidian.module("lib/arms")
local wear = obsidian.module("lib/wear")
local feats = obsidian.module("lib/feats")
local menu = obsidian.module("lib/menu")
local capture = obsidian.module("lib/capture")
local profiler = obsidian.module("lib/profiler")
local bridge = obsidian.module("lib/bridge")
local factors = obsidian.module("lib/factors")

-- Each part of the frame runs through the loader's profiler (obsidian.profiler.measure), so the Script
-- Profiler and its log say which part of this library costs. Without measuring it is a plain call.
local measure = obsidian.profiler and obsidian.profiler.measure or function(_, fn, ...) return fn(...) end
local last_state = nil

-- One part of the frame. A part that fails doesn't stop the ones after it, and doesn't count as an error of
-- this library: ten of those switch off a mod, and every mod on this one with it. Each different error is
-- logged once per part.
local told = {}
local function part(name, fn, ...)
	local ok, err = pcall(measure, "frame: " .. name, fn, ...)
	if ok then return end
	local line = name .. ": " .. tostring(err)
	if not told[line] then
		told[line] = true
		obsidian.log(line)
	end
end

-- The frame driver runs in any lobby (`always`), so the pause menu's Mod Settings, screenshots, the map,
-- music and the lobby's shared values keep working where session mods stop. What can change the shared
-- game runs only where this library's session use may: always as a client library, else in a cleared
-- session. A loader from before `always` gates the whole function, as before.
obsidian.on_frame(function()
	local dt = rawget(_G, "ENGINE_DT") or 0.016
	local shared = not game.session_mode or obsidian.session.cleared() == true
	if shared then
		part("game", game.tick)
		part("effects", effects.tick, dt)
		part("enemies", enemies.tick)
	end
	-- Joining the event delegate of a new state only listens; each listener keeps the gate of the mod
	-- that asked (lib/events.lua).
	part("events", events.tick)
	local st = game.state()
	if st ~= last_state then
		last_state = st
		map.reset()
	end
	part("mod settings", mod_settings.tick)
	part("mod settings rows", mod_settings.run_chosen)
	if shared then
		part("custom", custom.tick, dt)
		part("perks", feats.tick)
		part("world", world.tick)
	end
	-- Custom weapons' looks, on this machine's players and the others', in any lobby: they only draw.
	part("weapons", arms.tick, dt)
	part("cosmetics", wear.tick, dt)
	-- Entries of the Encyclopedia the player found, in any lobby.
	part("encyclopedia", encyclopedia.tick)
	-- Who left the lobby, and the last values they shared, once a second.
	part("lobby", lobby.tick, dt)
	-- Other machines' api.player.damage on this machine's players.
	if shared then part("player", player.tick) end
	part("capture", capture.tick)
	part("music", music.tick)
	if game.session_mode and shared then
		part("drones", gear.tick)
		part("bots", bots.tick)
	end
end, { always = true })

-- The map's hooks belong to this library, not to the first mod that asks for the map.
map.install()
-- The pause menu's Mod Settings: only this player's own settings, so it runs in every session.
mod_settings.install()
-- The in-game window, for any mod's pages, in any lobby. It runs from wraps, never gated.
menu.install()
-- The Script Profiler panel and its page in the F6 window, in any lobby: it only reads.
profiler.install(menu)
-- The Memory Bridge, when the player switched it on: code from a developer tool, alone or in a lobby
-- that isn't public, with this library's own modules. Galactic War and leaderboard results stay home.
bridge.install({
	game = game, effects = effects, edits = edits, console = console, data = data, catalog = catalog, world = world,
	player = player, gear = gear, stratagems = stratagems, units = units, weapons = arms, perks = feats, cosmetics = wear,
	enemies = enemies, mission = mission, progress = progress, events = events, combat = combat,
	vehicles = vehicles, lobby = lobby, ui = ui, encyclopedia = encyclopedia, map = map, bots = bots, nav = nav, brain = brain, audio = audio,
	music = music, mod_settings = mod_settings, menu = menu, capture = capture, profiler = profiler,
})
-- A camera a mod takes (api.world.camera.take), in any lobby: only this player sees it.
world.install()
-- A drop from api.mission.drop leaves the campaign alone at the mission's end, whoever started it.
mission.install()
-- Custom helmets, armour and capes: only looks, in any lobby. The base goes out on the network.
wear.install()
-- Pages and entries of mods in the ship's Encyclopedia: only this player sees them, in any lobby.
encyclopedia.install()

-- Where a hit is worked out: what it costs (scaled only while api.combat.scale's effects are on, which
-- an uncleared lobby takes off), and which player of this machine landed it, for api.combat.on_hit in
-- any lobby. on_fatal checks the session itself. Wraps, so the session gate never skips them.
do
	local wrap = obsidian.wrap or obsidian.hook
	wrap("HealthComponent", "calculate_damage", combat.health)
	wrap("HealthComponent", "command_master", combat.command_master)
	wrap("HealthComponent", "filter_slave_command", combat.filter_slave_command)
end

obsidian.hook("AudioStateMachine", "on_enter_state", function(original, ...)
	local a, b = original(...)
	music.after_machine_enter()
	return a, b
end)

-- Everything that can change the shared game is set up only when a session mod needs this library.
if game.session_mode then
	obsidian.on_require("foundation/lua/debug/debug", console.install)
	bots.install()
	enemies.install()
	combat.spare_with(bots.spares)
	units.install()
	custom.install()
	arms.install()
	feats.install()
	obsidian.on_frame(console.install)

	-- Effects and edits come off when the session stops being cleared, and go back when it clears.
	obsidian.on_session(function(on)
		if on then
			effects.resume()
			edits.resume()
		else
			effects.pause()
			edits.pause()
			-- The input hook stops here, so each bot gets a still input of its own.
			bots.rest_all()
		end
	end)

	obsidian.hook("CameraManager", "add_shake", function(original, ...)
		if effects.is_on("no_camera_shake") then return end
		return original(...)
	end)

	obsidian.hook("LoadoutSettings", "find_stratagem", function(original, queue, ...)
		return stratagems.find(function(q) return original(q) end, queue, ...)
	end)

	obsidian.hook("ShieldComponent", "calculate_damage", combat.shield)
	obsidian.hook("ShieldComponent", "command_master", combat.shield_command)
	obsidian.hook("ShieldComponent", "filter_slave_command", combat.shield_command)
	obsidian.hook("MoverComponent", "update_masters", factors.movers)
	obsidian.hook("HealthComponent", "update_masters", factors.healing)
	obsidian.hook("EnemyUtility", "check_alert", factors.detecting)
	obsidian.hook("CharacterSubstateSprint", "update_sprint", factors.sprinting)
	for _, name in ipairs({ "FirearmComponent", "FlameweaponComponent", "LauncherComponent" }) do
		obsidian.hook(name, "command_master", factors.reloading)
	end
	obsidian.hook("BeamweaponComponent", "command_master", factors.beam_reloading)
	obsidian.hook("BeamweaponComponent", "command_slave", factors.beam_reloading)
	obsidian.hook("InventoryComponent", "command_master", factors.inventory)
	obsidian.on_require("lua/settings/status_settings", function()
		local statuses = rawget(_G, "StatusSettings")
		if type(statuses) ~= "table" then return end
		obsidian.hook(statuses.slow, "activate_master", factors.slowing)
		if statuses.slow.update_master then obsidian.hook(statuses.slow, "update_master", factors.slowed) end
		obsidian.hook(statuses.burn, "update_master", factors.ticking)
		obsidian.hook(statuses.damage, "update_master", factors.ticking)
	end)

	obsidian.hook("StratagemsDisabledAreaComponent", "is_unit_inside_any_area", function(original, ...)
		if effects.is_on("ignore_jammers") then return false end
		return original(...)
	end)

	obsidian.hook("StateMissionStart", "update", function(original, self, ...)
		mission.on_mission_start_update(self)
		return original(self, ...)
	end)
end

-- A loader from before obsidian.session.guard runs an update of this mod as a session mod, where
-- the mods calling it are already gated, so it hands out the real tables.
local guard = obsidian.session.guard or function(t) return t end

-- What a client mod may call: reading, undoing, and changes only this player sees or hears. A function
-- not listed here needs a session mod and a cleared session.
return {
	version = 1,
	game = guard(game, { "state", "state_name", "in_mission", "on_ship", "is_host", "lobby", "alone", "me", "avatar", "my_unit", "component",
		"all_avatars", "box", "unbox", "master", "masters", "slaves", "forfeit_progress", "hold_progress", "after", "global" }),
	effects = guard(effects, { "define", "get", "is_on", "clear", "active" }),
	edits = guard(edits, { "value", "table_value", "original", "list", "count", "revert", "revert_where", "table_changed", "revert_table", "revert_all" }),
	console = guard(console, { "denied", "commands" }),
	data = data,
	catalog = catalog,
	world = guard(world, { "shading", "flash", "cursor", "to_screen", "ahead", "raycast", "clear_decals", "light", "time_scale", "time_now", "visible",
		"flashlight", "time_of_day", "sun", "parts_of", "cape_of", "hidden", "detail", "planet_shading", "placement", "part_units", "part_hidden", "part_visible",
		"arc", "attach_effect", "detach_effect", "pickups" }),
	player = guard(player, { "lives" }),
	gear = guard(gear, { "held", "weapons_of" }),
	stratagems = guard(stratagems, { "set_unlock" }),
	units = guard(units, { "list", "is_custom" }),
	weapons = guard(arms, { "list", "get", "of", "model_of", "dress", "is_unlocked", "parse", "set_unlock" }),
	perks = guard(feats, { "list", "get", "is_unlocked", "set_unlock" }),
	cosmetics = guard(wear, { "define", "list", "get", "worn", "worn_by", "unlock", "lock", "is_unlocked", "set_unlock", "parse" }),
	enemies = guard(enemies, { "available", "list", "count", "carried", "room", "info", "charging", "attacking", "tentacles", "nearest", "near", "chain", "max_enemies", "waves" }),
	mission = guard(mission, { "objectives", "params", "drop_offs", "extraction", "aboard", "areas" }),
	progress = guard(progress, { "samples", "max_samples", "loadout", "upgrades", "upgrade_limit", "rank", "owned_cosmetics" }),
	events = guard(events, { "on", "off" }),
	combat = guard(combat, { "on_hit", "off_hit" }),
	vehicles = vehicles,
	lobby = lobby,
	ui = guard(ui, { "hint", "open", "close", "menus", "chat", "keyboard", "keyboard_height" }),
	encyclopedia = encyclopedia,
	map = map,
	bots = guard(bots, { "all", "dead", "hazards", "free_pads", "humans", "guests", "player_aboard", "nearest" }),
	nav = nav,
	brain = brain,
	audio = audio,
	music = music,
	mod_settings = mod_settings,
	menu = guard(menu, { "add", "open", "close", "toggle", "is_open", "toast", "panel" }),
	capture = capture,
}
