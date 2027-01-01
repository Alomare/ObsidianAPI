-- Time, camera, HUD, the look of the world, and finding a place in it. The camera and the look are
-- this player's alone: nobody else sees them.
local game = obsidian.module("lib/game")
local pack = game.pack
local effects = obsidian.module("lib/effects")
-- Bound while the API loads: obsidian.module called later, from inside a call another mod makes, looks
-- for the file in that mod's folder and fails. main.lua loads lib/catalog before this file and hands
-- lib/enemies over once loaded (M.enemies), as lib/enemies loads this file.
local catalog_lib = obsidian.module("lib/catalog")

local M = {}
M.enemies = nil

local function camera()
	return game.global("CameraManager")
end

local function viewport()
	local st = game.state()
	return type(st) == "table" and st.viewport or nil
end

-- Time. Host speed changes everyone's game; a client's only its own simulation.
effects.define({ id = "time_scale",
	apply = function(_, value) rawset(_G, "TIME_SCALE", value) end,
	remove = function() rawset(_G, "TIME_SCALE", 1) end,
})

effects.define({ id = "pause",
	apply = function() rawset(_G, "PAUSED", true) end,
	remove = function() rawset(_G, "PAUSED", false) end,
})

-- Camera. change_settings has to be used: follow_distance alone is rewritten every frame. Each screen
-- sets the camera up its own way (a mission at 60 degrees and 17 m, the ship at 52 degrees and 10 m:
-- state_game.lua:196, state_menu.lua:295), so what the game set is kept the first time one of these
-- effects changes it on a screen, and given back when they come off.
local camera_kept = nil

local function kept(ctx)
	local cm = camera()
	if not camera_kept or camera_kept.state ~= ctx.state then
		camera_kept = { state = ctx.state, fov = cm.fov, distance = cm.follow_distance, max = cm.max_follow_distance,
			min = cm.min_follow_distance, angle = cm.follow_angle }
	end
	return camera_kept
end

effects.define({ id = "camera_distance",
	apply = function(ctx, value)
		kept(ctx)
		camera():change_settings(nil, value, nil, nil)
	end,
	remove = function(ctx)
		local k, cm = kept(ctx), camera()
		cm.follow_distance, cm.max_follow_distance, cm.min_follow_distance = k.distance, k.max, k.min
	end,
})

effects.define({ id = "camera_angle",
	apply = function(ctx, value)
		kept(ctx)
		camera():change_settings(nil, nil, value, nil)
	end,
	remove = function(ctx) camera().follow_angle = kept(ctx).angle end,
})

effects.define({ id = "free_camera_bounds",
	apply = function() camera():set_ignore_level_bounds(true) end,
	remove = function() camera():set_ignore_level_bounds(false) end,
})

-- Checked inside the hook on add_shake in main.lua, since shakes aren't state to set or clear.
effects.define({ id = "no_camera_shake" })

-- The manager is one table that each state sets up again, so these go back on after a change of
-- state. A spin of -45 is what a mission starts with (state_game.lua:196).
effects.define({ id = "camera_fov",
	apply = function(ctx, value)
		kept(ctx)
		camera():set_fov(math.rad(value))
	end,
	remove = function(ctx) camera():set_fov(kept(ctx).fov) end,
})

effects.define({ id = "camera_spin",
	apply = function(ctx, value)
		if ctx.name == "game" then camera():change_settings(nil, nil, nil, value) end
	end,
	remove = function(ctx)
		if ctx.name == "game" then camera():change_settings(nil, nil, nil, -45) end
	end,
})

-- The camera follows whatever is in its target map. The game adds a unit once, when it spawns, so a
-- swap holds until a respawn, and the frame function covers that.
local function watch(unit)
	local cam = camera()
	for target in pairs(cam.targets) do
		if target ~= unit then cam:remove_target(target) end
	end
	if not cam.targets[unit] then cam:add_target(unit) end
end

local function watch_own()
	local cam = camera()
	for target in pairs(cam.targets) do cam:remove_target(target) end
	for _, p in ipairs(game.all_avatars()) do
		if p.owned then cam:add_target(p.unit) end
	end
end

effects.define({ id = "camera_spectate",
	apply = function(_, unit)
		if game.global("Unit").alive(unit) then watch(unit) end
	end,
	frame = function(_, unit)
		if game.global("Unit").alive(unit) then
			watch(unit)
		elseif next(camera().targets) == nil then
			watch_own()
		end
	end,
	remove = watch_own,
})

-- The camera stays where it is and the screen clears. The hint box and the objective list have
-- switches of their own, which the HUD effect doesn't reach.
local photo_hid_hud = false

local function photo_screen(st, on)
	if st.hint_manager and st.hint_manager.set_active then st.hint_manager:set_active(on) end
	if st.mission_manager and st.mission_manager.set_display_objectives then st.mission_manager:set_display_objectives(on) end
end

-- Missions and the ship. The camera goes back to the state it had: "follow" in a mission,
-- "follow_menu" on the ship.
local PHOTO_SCREENS = { game = true, menu = true }
local photo_state_before = nil

effects.define({ id = "photo_mode",
	apply = function(ctx)
		if not PHOTO_SCREENS[ctx.name] then return end
		local cm = camera()
		if cm.state ~= "fully_static" then photo_state_before = cm.state end
		cm:set_state("fully_static")
		photo_screen(ctx.state, false)
		if not effects.is_on("hide_hud") then
			photo_hid_hud = true
			effects.set("hide_hud", true)
		end
	end,
	remove = function(ctx)
		if PHOTO_SCREENS[ctx.name] then
			camera():set_state(photo_state_before or (ctx.name == "menu" and "follow_menu" or "follow"))
			photo_state_before = nil
			photo_screen(ctx.state, true)
		end
		if photo_hid_hud then
			photo_hid_hud = false
			effects.set("hide_hud", false)
		end
	end,
})

local function ranged(id, low, high)
	return function(value)
		if value and not (type(value) == "number" and value >= low and value <= high) then return false, "out_of_range" end
		return effects.set(id, value or false)
	end
end

M.camera = {
	-- Degrees from 10 to 120. nil gives it back.
	fov = ranged("camera_fov", 10, 120),
	-- Degrees around the player, from -360 to 360.
	spin = ranged("camera_spin", -360, 360),
}

-- The camera the game set on this screen, before any effect changed it: { fov, distance, angle }, the
-- field of view and the angle in degrees, the distance in metres. A mission starts at 60, 17 and 65;
-- the ship has its own.
function M.camera.defaults()
	local cm = camera()
	if type(cm) ~= "table" then return nil end
	local st = game.state()
	local k = (camera_kept and camera_kept.state == st) and camera_kept
		or { fov = cm.fov, distance = cm.min_follow_distance or cm.follow_distance, angle = cm.follow_angle }
	return { fov = k.fov and math.deg(k.fov), distance = k.min or k.distance, angle = k.angle and math.deg(k.angle) }
end

-- unit: another player's avatar, from game.all_avatars. nil comes back to this player.
function M.camera.spectate(unit)
	if unit == nil then return effects.set("camera_spectate", false) end
	for _, p in ipairs(game.all_avatars()) do
		if p.unit == unit then return effects.set("camera_spectate", unit) end
	end
	return false, "no_avatar"
end

-- Freezes the camera and clears the screen. In a mission or on the ship.
function M.camera.photo(on)
	if on and not (game.in_mission() or game.on_ship()) then return false, "not_in_mission" end
	return effects.set("photo_mode", on and true or false)
end

-- Where the frozen camera sits. pos is a Vector3, rotation a Quaternion, nil to leave it.
function M.camera.place(pos, rotation)
	if not effects.is_on("photo_mode") then return false, "not_photo_mode" end
	if pos then
		pos = game.vector(pos)
		if not pos then return false, "bad_type" end
		camera():set_position(pos)
	end
	if rotation then camera():set_rotation(rotation) end
	return true
end


-- HUD
local function hud()
	local st = game.state()
	return type(st) == "table" and st.hud or nil
end

effects.define({ id = "hide_hud",
	apply = function()
		rawset(_G, "DISABLE_INGAME_HUD", true)
		local h = hud()
		if h then h.enabled, h.plugins_enabled = false, false end
	end,
	remove = function()
		rawset(_G, "DISABLE_INGAME_HUD", false)
		local h = hud()
		if h then h.enabled, h.plugins_enabled = true, true end
	end,
})

effects.define({ id = "show_patrols",
	apply = function()
		local h = hud()
		if h and h.set_show_all_patrols then h:set_show_all_patrols(true) end
	end,
	remove = function()
		local h = hud()
		if h and h.set_show_all_patrols then h:set_show_all_patrols(false) end
	end,
})

effects.define({ id = "test_info",
	apply = function(ctx)
		if type(ctx.state) == "table" then ctx.state.show_test_info = true end
	end,
	remove = function(ctx)
		if type(ctx.state) == "table" then ctx.state.show_test_info = false end
	end,
})

-- Look. These are local to this player: shading isn't shared.
local function shading(name, kind, value)
	local v = viewport()
	if not v then return false end
	if value == nil then
		v:remove_shading_environment_variable(name)
	else
		v:set_shading_environment_variable(name, kind, value)
	end
	return true
end

-- Names found in the planets' shading resources, by kind (campaign.md 4.4). The viewport hands the
-- name to the engine every frame, so anything else stays out. Reading the kinds from the same list
-- keeps a name from going to the engine as the wrong type. The second line of each kind was named in
-- 1.23.0 from the strings of the game's shaders, matched to the resources' hashes and types.
local SHADING = {
	scalar = { "exposure", "dof_amount", "ambient_camera_falloff", "sun_enabled", "ssao_radius", "ssao_strength", "vignette_opacity", "color_grading_enabled",
		"cloud_shadow_opacity", "dust_opacity", "emissive_material_intensity", "emissive_particle_intensity", "cube_environment_intensity_sun", "cube_environment_intensity_shadow" },
	vector2 = { "fog_depth_range", "dof_near_setting", "dof_far_setting", "bloom_threshold_offset",
		"cloud_shadow_movement", "cloud_shadow_scale", "dust_scale0", "dust_scale1", "dust_scale2", "dust_speed0", "dust_speed1", "dust_speed2" },
	vector3 = { "fog_color", "fog_sun_blend", "sun_color", "sun_direction", "ambient_top_color", "ambient_bottom_color",
		"dust_color", "vignette" },
}
local SIZES = { vector2 = 2, vector3 = 3 }

local function shading_kind(name)
	for kind, names in pairs(SHADING) do
		for _, known in ipairs(names) do
			if known == name then return kind end
		end
	end
	return nil
end

local function finite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function good_value(kind, value)
	if kind == "scalar" then return finite(value) end
	if type(value) ~= "table" or #value ~= SIZES[kind] then return false end
	for _, n in ipairs(value) do
		if not finite(n) then return false end
	end
	return true
end

M.SHADING = SHADING

-- A value of the look of the mission. kind: scalar, vector2 or vector3. value: a number, or a list
-- of 2 or 3. nil gives it back to the planet. It goes on again at every change of screen, the ship
-- and the title screen included, until given back.
function M.shading(name, kind, value)
	local known = shading_kind(name)
	if not known then return false, "unknown_shading" end
	if kind ~= known then return false, "bad_type" end
	local id = "shading_" .. name
	if not effects.defs[id] then
		effects.define({ id = id,
			apply = function(_, v) shading(name, kind, v) end,
			remove = function() shading(name) end,
		})
	end
	if value == nil then return effects.set(id, false) end
	if not good_value(kind, value) then return false, "bad_value" end
	return effects.set(id, value)
end

-- A lightning flash. Only forest planets have the setting it fades to, and not the illuminates' ones
-- (campaign.md 4.4). A name the resource lacks is left to no chance, so it's refused.
function M.flash(seconds)
	local st = game.state()
	local manager = type(st) == "table" and st.environment_area_manager
	local level = type(st) == "table" and st.generated_level
	if not (manager and level and game.in_mission()) then return false, "not_in_mission" end
	if level.environment_name ~= "forest" or level.enemy == "illuminates" then return false, "wrong_environment" end
	if seconds ~= nil and not (finite(seconds) and seconds > 0 and seconds <= 10) then return false, "out_of_range" end
	manager:set_shading_environment_event({ shading_environment = "lightning", fade_in_time = 0.1, hold_time = seconds or 0.2, fade_out_time = 0.5, target_value = 1 })
	return true
end

effects.define({ id = "no_fog",
	apply = function() shading("fog_depth_range", "vector2", { 5000, 5001 }) end,
	remove = function() shading("fog_depth_range") end,
})

effects.define({ id = "no_dof",
	apply = function() shading("dof_amount", "scalar", 0) end,
	remove = function() shading("dof_amount") end,
})

effects.define({ id = "exposure",
	apply = function(_, value) shading("exposure", "scalar", value) end,
	remove = function() shading("exposure") end,
})

-- dawn, day, dusk, night, as the shading environments of the planets name them.
effects.define({ id = "time_of_day",
	apply = function(_, value)
		local v = viewport()
		if v then v:set_shading_environment_settings(value, 1) end
	end,
	remove = function(ctx)
		local v = viewport()
		local level = type(ctx.state) == "table" and ctx.state.generated_level
		if v and level and level.shading_environment_setting then v:set_shading_environment_settings(level.shading_environment_setting, 1) end
	end,
})

effects.define({ id = "gravity",
	apply = function(ctx, value)
		local proxy = type(ctx.state) == "table" and ctx.state.world_proxy
		if proxy then game.global("PhysicsWorld").set_gravity(proxy:get_physics_world(), game.global("Vector3")(0, 0, value)) end
	end,
	remove = function(ctx)
		local proxy = type(ctx.state) == "table" and ctx.state.world_proxy
		if proxy then game.global("PhysicsWorld").set_gravity(proxy:get_physics_world(), game.global("Vector3")(0, 0, -18)) end
	end,
})

-- Boot rewrites the music volume each frame, so it's set again after that.
effects.define({ id = "mute_music",
	frame = function() game.global("Timpani").set_bus_volume("music_master", -60) end,
})

-- Whether the Third Person Camera mod has the view now.
local function third_person()
	local cm = camera()
	return type(cm) == "table" and cm.mod_cfg ~= nil
end

-- The point of the level under the mouse: the ray from the camera through the cursor, or where
-- that ray meets the ground plane when it hits nothing. With the Third Person Camera mod on, the mouse
-- turns the view and the cursor is hidden, so the point is the one under the crosshair, in the middle of
-- the screen, and the ray starts past the player's own body.
function M.cursor()
	local st = game.state()
	if type(st) ~= "table" or not st.viewport or not st.world_proxy then return nil end
	local mouse, v3 = game.global("Mouse"), game.global("Vector3")
	local c, own = nil, nil
	local app = game.global("Application")
	if third_person() and app and app.resolution then
		local w, h = app.resolution()
		c, own = { x = w * 0.5, y = h * 0.5 }, game.my_unit()
	else
		c = mouse.axis(mouse.axis_index("cursor"))
	end
	local from = game.global("Camera").world_position(st.viewport:get_camera())
	local dir = v3.normalize(st.viewport:screen_to_world(c.x, c.y, 500) - from)
	if own then
		local p = game.global("Unit").world_position(own, 0)
		local past = (p.x - from.x) * dir.x + (p.y - from.y) * dir.y + (p.z - from.z) * dir.z
		if past > 0 then from = from + dir * (past + 0.6) end
	end
	local hit, pos = game.global("PhysicsWorld").immediate_raycast(st.world_proxy:get_physics_world(), from, dir, 500, "closest", "collision_filter", "default")
	if hit then return pos end
	if dir.z < 0 then return from + dir * (-from.z / dir.z) end
	return nil
end

-- Where a point of the level is on the screen: pixels from the bottom left, as kits draw without a
-- frame, and whether it's in view. pos: a vector or { x, y, z }.
function M.to_screen(pos)
	local cam, app = game.global("CameraManager"), game.global("Application")
	pos = game.vector(pos)
	if not (cam and app and pos) then return nil end
	local ok, s = pcall(cam.world_to_screen, cam, pos)
	if not ok or not s then return nil end
	local w, h = app.resolution()
	return s.x, s.y, s.z > 0 and s.x >= 0 and s.x <= w and s.y >= 0 and s.y <= h
end

-- A position some metres in front of the avatar.
function M.ahead(metres)
	local unit = game.my_unit()
	if not unit or type(metres) ~= "number" then return nil end
	local units, q = game.global("Unit"), game.global("Quaternion")
	return units.world_position(unit, 0) + q.forward(units.local_rotation(unit, 0)) * metres
end

-- Props: a unit of the game that exists on this machine only, for what a mod shows in the level.
-- Nothing goes over the network and no game system knows it, so it does nothing but be seen, with
-- whatever glow and highlight the unit has. The unit has to be in a package the level has loaded: the
-- engine stops the game for one it can't find (a mission's research samples, gameobjects/flare_01 and
-- the enemies of a loaded faction are). pos: a vector or { x, y, z }. opts.scale: a size, 1 as made.
-- Answers a prop with :move(pos), :attach(unit, node, opts), :detach(), :scale(size), :flow(event) and :remove(), or nil and a reason.
local Prop = {}
Prop.__index = Prop
-- Props tied to a unit (Prop:attach), which go when it goes.
local props = {}

local function vector(pos)
	if pos == nil then return nil end
	local ok, x, y, z = pcall(function() return pos.x, pos.y, pos.z end)
	if not ok or type(x) ~= "number" or type(y) ~= "number" then return nil end
	return game.global("Vector3")(x, y, type(z) == "number" and z or 0)
end

-- The first thing on the straight line from one point to another: true, where and how far along, or
-- false. filter: the game's collision filter, "default" when left out; "mover_blocker" is what stops a
-- body walking, the one to ask before moving a player. from, to: vectors or { x, y, z }.
function M.raycast(from, to, filter)
	local a, b = vector(from), vector(to)
	if not (a and b) then return false, "bad_type" end
	local st = game.state()
	if type(st) ~= "table" or not st.world_proxy then return false, "not_in_mission" end
	local v3 = game.global("Vector3")
	local length = v3.length(b - a)
	if length <= 0.0001 then return false end
	local ok, hit, pos, distance = pcall(game.global("PhysicsWorld").immediate_raycast, st.world_proxy:get_physics_world(), a,
		v3.normalize(b - a), length, "closest", "collision_filter", type(filter) == "string" and filter or "default")
	-- A filter the game doesn't know.
	if not ok then return false, "bad_type" end
	if hit then return true, pos, distance end
	return false
end

function M.prop(unit_name, pos, opts)
	if type(unit_name) ~= "string" or unit_name == "" then return nil, "bad_type" end
	local at = vector(pos)
	if not at then return nil, "bad_type" end
	local st = game.state()
	local proxy = type(st) == "table" and st.world_proxy
	if not (proxy and game.in_mission()) then return nil, "not_in_mission" end
	local world = proxy:get_world()
	local ok, unit = pcall(game.global("World").spawn_unit, world, unit_name, at)
	if not ok or not unit then return nil, "unknown" end
	local p = setmetatable({ unit = unit, world = world }, Prop)
	if opts and type(opts.scale) == "number" then p:scale(opts.scale) end
	return p
end

-- false once its level is gone, or it was removed.
function Prop:alive()
	if not self.unit then return false end
	local ok, alive = pcall(game.global("Unit").alive, self.unit)
	return ok and alive == true
end

-- Moves it, at once even in a stopped world.
function Prop:move(pos)
	local at = vector(pos)
	if not at or not self:alive() then return false end
	game.global("Unit").teleport_local_position(self.unit, 0, at)
	pcall(game.global("World").update_unit, self.world, self.unit)
	return true
end

-- Ties it to a unit, so it follows from then on: on the back of a Helldiver, over an enemy's head. node:
-- the unit's node, by name or number (0, its place, when nil). opts: offset { x, y, z } in metres from the
-- node, and turn { x, y, z } in degrees, both by the node's axes. The prop goes with its unit. Answers
-- true, or false and "gone", "bad_type", "no_node" or "failed".
function Prop:attach(unit, node, opts)
	local U, W = game.global("Unit"), game.global("World")
	if not self:alive() then return false, "gone" end
	local ok, there = pcall(U.alive, unit)
	if not (ok and there) then return false, "gone" end
	opts = opts or {}
	local v3 = game.global("Vector3")
	local offset, turn = vector(opts.offset or { x = 0, y = 0, z = 0 }), vector(opts.turn or { x = 0, y = 0, z = 0 })
	if not (offset and turn) then return false, "bad_type" end
	local index = node or 0
	if type(index) == "string" then
		local has, yes = pcall(U.has_node, unit, index)
		if not (has and yes) then return false, "no_node" end
		index = U.node(unit, index)
	elseif type(index) ~= "number" then
		return false, "bad_type"
	end
	if self.on then pcall(W.unlink_unit, self.world, self.unit) end
	self.on = nil
	if not pcall(W.link_unit, self.world, self.unit, 0, unit, index) then return false, "failed" end
	self.on = unit
	local Q = game.global("Quaternion")
	U.set_local_position(self.unit, 0, offset)
	local r = Q.multiply(Q.multiply(Q(v3(0, 0, 1), math.rad(turn.z)), Q(v3(0, 1, 0), math.rad(turn.y))), Q(v3(1, 0, 0), math.rad(turn.x)))
	U.set_local_rotation(self.unit, 0, r)
	props[self] = true
	return true
end

-- Lets go of the unit it's tied to. It stays where it is.
function Prop:detach()
	if not (self.on and self:alive()) then return false end
	local U = game.global("Unit")
	local pos, rot = U.world_position(self.unit, 0), U.world_rotation(self.unit, 0)
	self.on = nil
	props[self] = nil
	if not pcall(game.global("World").unlink_unit, self.world, self.unit) then return false end
	U.teleport_local_position(self.unit, 0, pos)
	U.set_local_rotation(self.unit, 0, rot)
	return true
end

function Prop:scale(size)
	if type(size) ~= "number" or not self:alive() then return false end
	game.global("Unit").set_local_scale(self.unit, 0, game.global("Vector3")(size, size, size))
	return true
end

-- Runs one of the unit's own flow events, the way the game makes a unit play its sounds and effects:
-- "on_picked_up" on a research sample plays the pickup.
function Prop:flow(event)
	if type(event) ~= "string" or not self:alive() then return false end
	return (pcall(game.global("Unit").flow_event, self.unit, event))
end

function Prop:remove()
	if self:alive() then pcall(game.global("World").destroy_unit, self.world, self.unit) end
	self.unit, self.on = nil, nil
	props[self] = nil
end

-- An explosion at a position. The game's own manager does the damage and the push.
function M.explode(pos, power, radius)
	local st = game.state()
	if not (type(st) == "table" and st.explosion_manager and pos) then return false, "not_in_mission" end
	pos = game.vector(pos)
	if not pos or type(power) ~= "number" or type(radius) ~= "number" then return false, "bad_type" end
	local unit = game.my_unit()
	local info = { force = 10, center_radius = radius / 3, blast_radius = radius, center_power = power, blast_power = power / 2,
		armorpiercing = false, ignore_shields = false, ignore_armor = false }
	st.explosion_manager:do_explosion(nil, game.box(pos), info, unit, unit)
	return true
end

-- Whether a unit is a Helldiver (a player's avatar or a bot): what spare_players keeps out of a blast.
local function is_helldiver(unit)
	local aux = game.global("EntityAux")
	local ok, yes = pcall(aux.has_component, unit, "character")
	return ok and yes == true and not aux.has_component(unit, "enemy")
end

-- fn() with every damage command it queues for a Helldiver dropped: an explosion queues its hits as it
-- goes off (ExplosionManager.do_explosion), before anything prices them.
-- The explosion hands PhysicsWorld.overlap a function that queues those hits, and the engine answers an
-- overlap on a later physics step, after the explosion's call has returned (the game's own SpawnManager
-- waits for the answer). So the filter goes in front of the queue while fn runs, and again while each
-- overlap answer fn handed out runs. Up to 1.34.0 it stood only while fn ran, and spared nobody.
local function filtering(f, ...)
	local aux = game.global("EntityAux")
	local queue = aux.queue_command_interface
	aux.queue_command_interface = function(unit, interface, name, ...)
		if interface == "damageable" and name == "do_damage" and is_helldiver(unit) then return end
		return queue(unit, interface, name, ...)
	end
	local r = pack(pcall(f, ...))
	aux.queue_command_interface = queue
	if not r[1] then error(r[2], 0) end
	return unpack(r, 2, r.n)
end

local function sparing_helldivers(fn)
	local pw = game.global("PhysicsWorld")
	local overlap = type(pw) == "table" and pw.overlap
	if type(overlap) == "function" then
		pw.overlap = function(world, answer, ...)
			if type(answer) == "function" then
				local inner = answer
				answer = function(...) return filtering(inner, ...) end
			end
			return overlap(world, answer, ...)
		end
	end
	local ok, err = pcall(filtering, fn)
	if type(overlap) == "function" then pw.overlap = overlap end
	if not ok then error(err, 0) end
end

-- An explosion at a position with the look, sound and damage of an item's own: a grenade, the plasma
-- rifle's shot, a rocket. path: the item's unit, which has explosive_info in its settings, one of
-- equipment/* (every mission loads those). It goes through the game's manager as this player's.
-- opts.scale: its power times this, 0 to 10 (1 when left out); opts.spare_players: no damage to
-- Helldivers (the push still reaches them). Only this machine sets it off: the damage reaches every
-- machine's units as the player's own hits do, and the look shows here.
function M.blast(pos, path, opts)
	opts = type(opts) == "table" and opts or {}
	local at = vector(pos)
	if not at then return false, "bad_type" end
	if type(path) ~= "string" or not path:find("^equipment/") then return false, "bad_value" end
	local scale = opts.scale == nil and 1 or opts.scale
	if not (finite(scale) and scale >= 0 and scale <= 10) then return false, "out_of_range" end
	local st = game.state()
	if not (type(st) == "table" and st.explosion_manager and game.in_mission()) then return false, "not_in_mission" end
	local lsm = game.global("LuaSettingsManager")
	local ok, settings = pcall(lsm.get_settings_by_unit_path, lsm, path)
	local base = ok and type(settings) == "table" and settings.explosive_info
	if type(base) ~= "table" then return false, "no_explosion" end
	local info = {}
	for k, v in pairs(base) do info[k] = v end
	for _, key in ipairs({ "center_power", "blast_power" }) do
		if type(info[key]) == "number" then info[key] = info[key] * scale end
	end
	local unit = game.my_unit()
	local function go() st.explosion_manager:do_explosion(nil, game.box(at), info, unit, unit) end
	if opts.spare_players then sparing_helldivers(go) else go() end
	return true
end

-- A shot from one point toward another, as a weapon's ray goes: the first thing it meets, up to
-- opts.range metres (the distance to `to` when left out, 200 at most). opts.power: damage to an enemy it
-- hits (api.enemies.damage, so never a player); opts.explosion: an item's unit path, for its explosion
-- where the shot lands (M.blast), as the plasma weapons and rockets do; opts.spare_players: the shot
-- passes through Helldivers, and the explosion spares them. true, where it landed { x, y, z } and the unit
-- it hit (nil for the ground), or false and a reason.
function M.shoot(from, to, opts)
	opts = type(opts) == "table" and opts or {}
	local a, b = vector(from), vector(to)
	if not (a and b) then return false, "bad_type" end
	local st = game.state()
	if not (type(st) == "table" and st.world_proxy and game.in_mission()) then return false, "not_in_mission" end
	local v3 = game.global("Vector3")
	local length = v3.length(b - a)
	if length <= 0.0001 then return false, "bad_value" end
	local range = opts.range == nil and length or opts.range
	if not (finite(range) and range > 0 and range <= 200) then return false, "out_of_range" end
	if opts.power ~= nil and not (finite(opts.power) and opts.power >= 0 and opts.power < 1000000) then return false, "out_of_range" end
	local ok, hits = pcall(game.global("PhysicsWorld").immediate_raycast, st.world_proxy:get_physics_world(), a, v3.normalize(b - a), range,
		"all", "collision_filter", "damage_ray")
	if not ok then return false, "not_available" end
	local actor_unit = game.global("Actor").unit
	local best, best_unit = nil, nil
	for _, h in ipairs(type(hits) == "table" and hits or {}) do
		local got, unit = pcall(actor_unit, h[4])
		unit = got and unit or nil
		if not (opts.spare_players and unit and is_helldiver(unit)) and (not best or h[2] < best[2]) then best, best_unit = h, unit end
	end
	if not best then return false, "no_target" end
	local p = best[1]
	local landed = { x = p.x, y = p.y, z = p.z }
	if best_unit and opts.power and opts.power > 0 then
		local enemies = M.enemies
		if enemies then pcall(enemies.damage, best_unit, opts.power) end
	end
	if opts.explosion then
		local done, why = M.blast(landed, opts.explosion, { spare_players = opts.spare_players })
		if not done then return false, why end
	end
	return true, landed, best_unit
end

-- The projectiles a mod may fire, by name: the game's own homing missiles. The game spawns each of
-- these units by path in every mission, so the package is always loaded (a unit that isn't stops the
-- game). air_support_missile is the one Close Air Support fires, launcher_missile the MLS-4X
-- Commando's, about half as strong.
M.PROJECTILES = {
	air_support_missile = "gameobjects/gameobject_airsupport_missile",
	launcher_missile = "gameobjects/gameobject_homing_missile_01",
}

-- Whether a unit is alive with a health state that isn't dead: what the homing component needs of a
-- target.
local function live_target(unit)
	local ok, good = pcall(function()
		if not game.global("Unit").alive(unit) then return false end
		local aux = game.global("EntityAux")
		if not aux.has_component(unit, "health") then return false end
		local health = aux.state(unit, "health")
		return type(health) == "table" and not health.is_dead
	end)
	return ok and good == true
end

-- Fires one of api.world.PROJECTILES from a point, as the game's launchers do: a game object every
-- machine sees, and the game runs the flight, the homing and the explosion. The missile turns toward
-- enemies near it, and the explosion hurts Helldivers as the game's own does. name: a key of
-- api.world.PROJECTILES. pos: the start, a vector or { x, y, z }. opts.direction: where the missile
-- flies, { x, y, z } (straight down when left out); opts.speed: metres per second, above 0 and up to 100
-- (the missile's own launch speed when left out); opts.owner: the unit the hits and kills count for,
-- this player's when left out, false for nobody (a unit that's gone counts as nobody); opts.target: an
-- enemy to chase from the moment of launch, from api.enemies (left out, or an enemy that's gone or dead,
-- and the missile looks for one in flight, which it only does within 15 metres of itself). Answers the
-- missile's unit, or nil and a reason.
function M.projectile(name, pos, opts)
	opts = type(opts) == "table" and opts or {}
	if type(name) ~= "string" then return nil, "bad_type" end
	local path = M.PROJECTILES[name]
	if not path then return nil, "bad_value" end
	local at = vector(pos)
	if not at then return nil, "bad_type" end
	local dx, dy, dz = 0, 0, -1
	if opts.direction ~= nil then
		local ok, x, y, z = pcall(function() return opts.direction.x, opts.direction.y, opts.direction.z end)
		if z == nil then z = 0 end
		if not (ok and finite(x) and finite(y) and finite(z)) then return nil, "bad_type" end
		local length = math.sqrt(x * x + y * y + z * z)
		if length < 0.0001 then return nil, "bad_value" end
		dx, dy, dz = x / length, y / length, z / length
	end
	if opts.speed ~= nil and not (finite(opts.speed) and opts.speed > 0 and opts.speed <= 100) then return nil, "out_of_range" end
	local owner = opts.owner
	if owner == nil then
		owner = game.my_unit()
	elseif owner == false then
		owner = nil
	else
		local ok, alive = pcall(game.global("Unit").alive, owner)
		if not (ok and alive) then owner = nil end
	end
	local st = game.state()
	if not (type(st) == "table" and st.entity_spawner and game.in_mission()) then return nil, "not_in_mission" end
	local speed = opts.speed
	if speed == nil then
		-- As the launchers work it out: the start speed, and up to the random amount on top.
		local lsm = game.global("LuaSettingsManager")
		local ok, settings = pcall(lsm.get_settings_by_unit_path, lsm, path)
		local homing = ok and type(settings) == "table" and type(settings.homing_info) == "table" and settings.homing_info or {}
		local extra = tonumber(homing.start_velocity_random_amount) or 0
		speed = (tonumber(homing.start_velocity) or 15) + math.random() * extra
	end
	local v3, q = game.global("Vector3"), game.global("Quaternion")
	-- The game's launchers face a missile against the direction of flight. A line straight up or down
	-- has no sideways, so the world's forward stands in for up there.
	local up = math.abs(dz) > 0.999 and v3(0, 1, 0) or v3(0, 0, 1)
	local looked, rotation = pcall(q.look, v3(-dx, -dy, -dz), up)
	if not looked or rotation == nil then rotation = q.identity() end
	local spawned, unit = pcall(st.entity_spawner.spawn_entity, st.entity_spawner, path, at, rotation, nil, { owner_unit = owner })
	if not spawned or unit == nil then return nil, "not_available" end
	-- Only the commands these components know: a name they don't stops the game. A missile spawned here
	-- is this machine's, so the master commands reach it at once.
	local aux = game.global("EntityAux")
	if aux.has_component_master(unit, "homing") then
		pcall(aux.queue_command_master, unit, "homing", "set_velocity", game.box(v3(dx * speed, dy * speed, dz * speed)))
		-- The homing component reads the target's health state as soon as the command lands: only a living
		-- unit that has one.
		if opts.target ~= nil and live_target(opts.target) then
			pcall(aux.queue_command_master, unit, "homing", "set_target_unit", opts.target)
		end
	end
	if aux.has_component_master(unit, "explosive") then pcall(aux.queue_command_master, unit, "explosive", "arm") end
	return unit
end

-- The effects a mod may draw, by name. Each is in mission_common, which every mission loads: a
-- particle effect that isn't loaded crashes the game. arc and tesla are bolts, drawn from one point to
-- another (the arc weapons' lightning, and the Tesla Tower's); shock and enemy_shock are the crackle the
-- game shows on a shocked Helldiver and a shocked enemy, which run until taken off.
M.EFFECTS = {
	arc = "effects/generated/wep_arclightning", tesla = "effects/generated/tesla_lightning",
	shock = "effects/generated/status_lightning_player", enemy_shock = "effects/generated/status_lightning",
	-- The look of the game's burn, poison, confusion and stun, all in mission_common.
	fire = "effects/generated/status_fire", poison = "effects/generated/status_poison",
	confuse = "effects/generated/status_confuse", stun = "effects/generated/status_stun",
}
local BOLTS = { arc = true, tesla = true }
-- The longest path one arc() draws.
M.MAX_ARC_POINTS = 16

local function particle_world()
	local st = game.state()
	local proxy = type(st) == "table" and st.world_proxy
	if not (proxy and game.in_mission()) then return nil end
	local ok, world = pcall(proxy.get_world, proxy)
	return ok and world or nil
end

-- A bolt along a path, from each point to the next, as the arc weapons draw theirs. Only this player
-- sees it, and it does no damage. points: 2 to MAX_ARC_POINTS vectors or { x, y, z }. opts.effect:
-- "arc" (the default) or "tesla"; opts.size: the bolt's thickness, 0.1 to 5, 1 when left out.
function M.arc(points, opts)
	opts = type(opts) == "table" and opts or {}
	local kind = opts.effect or "arc"
	if not BOLTS[kind] then return false, "unknown_effect" end
	if type(points) ~= "table" or #points < 2 or #points > M.MAX_ARC_POINTS then return false, "bad_value" end
	local size = opts.size == nil and 1 or opts.size
	if not (finite(size) and size >= 0.1 and size <= 5) then return false, "out_of_range" end
	local path = {}
	for i, p in ipairs(points) do
		path[i] = vector(p)
		if not (path[i] and finite(path[i].x) and finite(path[i].y) and finite(path[i].z)) then return false, "bad_type" end
	end
	local world = particle_world()
	if not world then return false, "not_in_mission" end
	local W, V3, name = game.global("World"), game.global("Vector3"), M.EFFECTS[kind]
	local start, finish = W.find_particles_variable(world, name, "start"), W.find_particles_variable(world, name, "end")
	local thick = W.find_particles_variable(world, name, "size")
	for i = 1, #path - 1 do
		-- Vectors last one frame, so each is made right before the engine reads it.
		local a = path[i]
		local id = W.create_particles(world, name, V3(a.x, a.y, a.z))
		W.set_particles_variable(world, id, start, V3(a.x, a.y, a.z))
		W.set_particles_variable(world, id, finish, V3(path[i + 1].x, path[i + 1].y, path[i + 1].z))
		W.set_particles_variable(world, id, thick, V3(size, 0, 0))
	end
	return true
end

-- The guis of M.ground by material, and the metres it draws over the ground.
local ground = { state = nil, guis = {} }
M.GROUND_LIFT = 0.06

-- A picture flat on the ground for this frame, such as a ring around a place: call it every frame it should show. Only
-- this machine sees it, and it draws over what stands there. material: a material the mod ships, listed in its manifest; picture:
-- the name of a picture in it. One that isn't deployed can end the game. pos: its middle, a vector or { x, y, z }; radius:
-- half its width in metres, up to 200. opts.color: { r, g, b } from 0 to 1, multiplied with the picture's; opts.alpha: 0 to 1.
function M.ground(material, picture, pos, radius, opts)
	local at = vector(pos)
	if type(material) ~= "string" or type(picture) ~= "string" or not at or not finite(radius) then return false, "bad_type" end
	if radius <= 0 or radius > 200 then return false, "out_of_range" end
	local world = particle_world()
	if not world then return false, "not_in_mission" end
	local st, V3, V2, M4 = game.state(), game.global("Vector3"), game.global("Vector2"), game.global("Matrix4x4")
	-- A gui goes with its world.
	if ground.state ~= st then ground.state, ground.guis = st, {} end
	local gui = ground.guis[material]
	if not gui then
		gui = game.global("World").create_world_gui(world, M4.identity(), 1, 1, "immediate", "material", material)
		ground.guis[material] = gui
	end
	opts = type(opts) == "table" and opts or {}
	local c = type(opts.color) == "table" and opts.color or { 1, 1, 1 }
	local color = game.global("Color")(255 * (tonumber(opts.alpha) or 1), 255 * (tonumber(c[1]) or 1), 255 * (tonumber(c[2]) or 1), 255 * (tonumber(c[3]) or 1))
	-- A picture lies in the x and z of its transform: on its back for the ground.
	local tm = M4.from_quaternion_position(game.global("Quaternion").axis_angle(V3(1, 0, 0), -math.pi / 2), V3(at.x, at.y, at.z + M.GROUND_LIFT))
	game.global("Gui").bitmap_3d_uv(gui, picture, V2(0, 0), V2(1, 1), tm, V3(-radius, -radius, 0), 1, V2(2 * radius, 2 * radius), color)
	return true
end

-- Effects on units: handle -> { world, particles, unit }.
local attached, last_handle = {}, 0

-- Puts a running effect on a unit, following it, as the game puts the shock crackle on a body: on the
-- unit's `node` ("boss", the body's centre, when it has one, else the root). Only this player sees
-- it. effect: "shock", "enemy_shock", "fire", "poison", "confuse" or "stun". A handle for detach_effect, or false and a reason.
function M.attach_effect(unit, effect, node)
	local name = M.EFFECTS[effect]
	if not name or BOLTS[effect] then return false, "unknown_effect" end
	local U = game.global("Unit")
	local ok, alive = pcall(U.alive, unit)
	if not (ok and alive) then return false, "no_target" end
	local world = particle_world()
	if not world then return false, "not_in_mission" end
	node = node or "boss"
	local index = 0
	if U.has_node(unit, node) then index = U.node(unit, node) elseif node ~= "boss" then return false, "no_node" end
	local W = game.global("World")
	local id = W.create_particles(world, name, U.world_position(unit, index))
	W.link_particles(world, id, unit, index, game.global("Matrix4x4").identity(), "destroy")
	last_handle = last_handle + 1
	attached[last_handle] = { world = world, particles = id, unit = unit }
	return last_handle
end

-- Takes an effect from attach_effect off. With its unit or its mission gone, the game has already
-- removed it, and the handle is only forgotten.
function M.detach_effect(handle)
	local a = attached[handle]
	if not a then return false, "no_target" end
	attached[handle] = nil
	local ok, alive = pcall(game.global("Unit").alive, a.unit)
	if ok and alive and particle_world() == a.world then
		pcall(game.global("World").stop_spawning_particles, a.world, a.particles)
	end
	return true
end

function M.clear_decals()
	local manager = game.global("SurfaceEffectManager")
	if not (manager and manager.clear) then return false, "not_in_mission" end
	manager:clear()
	return true
end

-- The taken camera's pose, and what of it reached the engine.
local held = nil

local function finite_or(n, default)
	if finite(n) then return n end
	return default
end

local function viewport_camera(cm)
	local vp = cm and cm.viewport
	if not vp then return nil end
	return vp, vp:get_camera(), vp.camera_unit
end

local function rotation_of(yaw, pitch, roll)
	local Q, V3 = game.global("Quaternion"), game.global("Vector3")
	local q = Q(V3(0, 0, 1), math.rad(yaw))
	q = Q.multiply(q, Q(V3(1, 0, 0), math.rad(pitch)))
	if roll ~= 0 then q = Q.multiply(q, Q(V3(0, 1, 0), math.rad(roll))) end
	return q
end

-- The way a yaw and a pitch look, as { x, y, z }.
function M.camera.forward(yaw, pitch)
	local y, p = math.rad(yaw or 0), math.rad(pitch or 0)
	return { x = -math.sin(y) * math.cos(p), y = math.cos(y) * math.cos(p), z = math.sin(p) }
end

-- Where the camera is now, as set() takes it: { position, yaw, pitch, roll, fov }. Roll reads 0.
function M.camera.get()
	local cm = camera()
	local _, cam = viewport_camera(cm)
	if not cam then return nil, "not_in_mission" end
	if held then
		return { position = { x = held.position.x, y = held.position.y, z = held.position.z }, yaw = held.yaw, pitch = held.pitch,
			roll = held.roll, fov = held.fov, ortho = held.ortho, far = held.far }
	end
	local C, Q = game.global("Camera"), game.global("Quaternion")
	local pos, rot = C.world_position(cam), C.world_rotation(cam)
	local f = Q.forward(rot)
	return { position = { x = pos.x, y = pos.y, z = pos.z }, yaw = math.deg(math.atan2(-f.x, f.y)),
		pitch = math.deg(math.asin(math.max(-1, math.min(1, f.z)))), roll = 0, fov = math.deg(C.vertical_fov(cam)) }
end

-- Takes the camera where it is: the game stops moving it, and it goes where set() puts it, every frame,
-- until release() or a change of screen. This player's only, in a mission. Poses are plain numbers, kept
-- from frame to frame (the engine's vectors last a frame): position { x, y, z } in metres, and angles in
-- degrees. yaw turns about the up axis, 0 looking along +y, the level's north, and grows turning left
-- seen from above; pitch looks up when positive and down when negative; roll tips the picture. fov is
-- the vertical field of view. ortho, a width in metres, draws without perspective, as a plan does; far
-- is how far the camera sees, in metres. In a mission or on the ship. Answers true, or false and why not.
function M.camera.take()
	if not (game.in_mission() or game.on_ship()) then return false, "not_in_mission" end
	if held then return true end
	local cm = camera()
	local _, cam = viewport_camera(cm)
	if not cam then return false, "not_in_mission" end
	local pose = M.camera.get()
	local C = game.global("Camera")
	local ok, far = pcall(C.far_range, cam)
	held = { state = game.state(), position = pose.position, yaw = pose.yaw, pitch = pose.pitch, roll = 0, fov = pose.fov,
		game_far = ok and far or nil, applied = {} }
	return true
end

-- Where the taken camera goes. pose: any of position, yaw, pitch, roll, fov (from 5 to 150), ortho
-- (false or nil for perspective) and far, as get() answers them.
function M.camera.set(pose)
	if not held then return false, "not_available" end
	if type(pose) ~= "table" then return false, "bad_type" end
	local p = pose.position
	if type(p) == "table" and finite(p.x) and finite(p.y) and finite(p.z) then held.position = { x = p.x, y = p.y, z = p.z } end
	held.yaw = finite_or(pose.yaw, held.yaw)
	held.pitch = math.max(-89.9, math.min(89.9, finite_or(pose.pitch, held.pitch)))
	held.roll = finite_or(pose.roll, held.roll)
	held.fov = math.max(5, math.min(150, finite_or(pose.fov, held.fov)))
	if pose.ortho ~= nil then held.ortho = finite(pose.ortho) and pose.ortho > 0 and pose.ortho or nil end
	if pose.far ~= nil then held.far = finite(pose.far) and pose.far > 1 and pose.far or nil end
	return true
end

-- Whether a mod has the camera.
function M.camera.taken()
	return held ~= nil
end

local function give_back(cm)
	local h = held
	held = nil
	if not h then return end
	local _, cam = viewport_camera(cm)
	if not cam then return end
	local C = game.global("Camera")
	if h.applied.ortho then pcall(C.set_projection_type, cam, C.PERSPECTIVE) end
	if h.applied.far and h.game_far then pcall(C.set_far_range, cam, h.game_far) end
	-- The game sets the field of view only when its own changes.
	if cm.fov then pcall(C.set_vertical_fov, cam, cm.fov) end
end

-- Gives the camera back to the game, which goes on from where it left it.
function M.camera.release()
	if not held then return true end
	local ok, err = pcall(give_back, camera())
	held = nil
	if not ok then obsidian.log("camera: " .. tostring(err)) end
	return true
end

-- In place of the game's camera update while the camera is taken: the pose, the grass and the like
-- around what the camera sees, and the camera's own scene node.
local function drive(cm)
	local vp, cam, unit = viewport_camera(cm)
	local C, V3, W = game.global("Camera"), game.global("Vector3"), game.global("World")
	local h = held
	local pos = V3(h.position.x, h.position.y, h.position.z)
	C.set_local_position(cam, unit, pos)
	C.set_local_rotation(cam, unit, rotation_of(h.yaw, h.pitch, h.roll))
	if h.applied.fov ~= h.fov then
		C.set_vertical_fov(cam, math.rad(h.fov))
		h.applied.fov = h.fov
	end
	if (h.ortho ~= nil) ~= (h.applied.ortho == true) then
		C.set_projection_type(cam, h.ortho and C.ORTHOGRAPHIC or C.PERSPECTIVE)
		h.applied.ortho = h.ortho ~= nil
	end
	if h.ortho then
		local w, hh = game.global("Application").resolution()
		local half = h.ortho / 2
		local tall = half * hh / math.max(1, w)
		C.set_orthographic_view(cam, -half, half, -tall, tall)
	end
	local far = h.far or h.game_far
	if far and h.applied.far ~= far then
		C.set_far_range(cam, far)
		h.applied.far = far
	end
	local proxy = vp:get_world_proxy()
	if vp:is_active() and proxy:is_active() then W.update_unit(proxy:get_world(), unit) end
	local scatter = game.global("ScatterSystem")
	if scatter and cm.scatter_system and cm.observer_id then
		local f = M.camera.forward(h.yaw, h.pitch)
		local ground = h.position
		if f.z < -0.05 then
			local d = math.min(h.position.z / -f.z, 200)
			ground = { x = h.position.x + f.x * d, y = h.position.y + f.y * d, z = h.position.z + f.z * d }
		end
		scatter.move_observer(cm.scatter_system, cm.observer_id, V3(ground.x, ground.y, ground.z + 10))
	end
end

-- The unit a light is made of, a beacon flare in every mission's packages, and the name of its light.
M.LIGHT_UNIT = "gameobjects/flare_01"
M.LIGHT_NAME = "red_light"
local LightHandle = {}
LightHandle.__index = LightHandle

-- A light in the level that only this player sees: a beacon flare, hidden, with no physics, and its light
-- taken over. pos: { x, y, z } or a vector. opts: color { r, g, b } from 0 to 1, intensity, range (metres
-- the light reaches), shadows (true casts them), spot (an angle in degrees makes it a spotlight, nil an
-- all-round light) with yaw and pitch for where a spotlight points. Answers a light with :set(opts),
-- :move(pos), :alive() and :remove(), or nil and a reason.
function M.light(pos, opts)
	local at = vector(pos)
	if not at then return nil, "bad_type" end
	local st = game.state()
	local proxy = type(st) == "table" and st.world_proxy
	if not (proxy and game.in_mission()) then return nil, "not_in_mission" end
	local U, W = game.global("Unit"), game.global("World")
	local world = proxy:get_world()
	local ok, unit = pcall(W.spawn_unit, world, M.LIGHT_UNIT, at)
	if not ok or not unit then return nil, "unknown" end
	pcall(U.set_unit_visibility, unit, false)
	pcall(U.disable_physics, unit)
	local light = nil
	local found, has = pcall(U.has_light, unit, M.LIGHT_NAME)
	if found and has then
		light = U.light(unit, M.LIGHT_NAME)
	else
		local counted, n = pcall(U.num_lights, unit)
		if counted and type(n) == "number" and n > 0 then
			local got, l = pcall(U.light, unit, 0)
			if got then light = l end
		end
	end
	if not light then
		pcall(W.destroy_unit, world, unit)
		return nil, "no_light"
	end
	local h = setmetatable({ unit = unit, world = world, light = light, opts = {} }, LightHandle)
	pcall(game.global("Light").set_enabled, light, true)
	h:set(opts or {})
	-- A stopped world never places a new unit's scene node, and the light would stay where the unit's
	-- own space starts until the first move.
	h:settle()
	return h
end

function LightHandle:alive()
	if not self.unit then return false end
	local ok, alive = pcall(game.global("Unit").alive, self.unit)
	return ok and alive == true
end

-- Changes any of the light's opts, as M.light takes them.
function LightHandle:set(opts)
	if type(opts) ~= "table" or not self:alive() then return false end
	local L, V3 = game.global("Light"), game.global("Vector3")
	local o = self.opts
	for k, v in pairs(opts) do o[k] = v end
	local c = type(o.color) == "table" and o.color or { 1, 1, 1 }
	local r, g, b = finite_or(c[1] or c.r, 1), finite_or(c[2] or c.g, 1), finite_or(c[3] or c.b, 1)
	pcall(L.set_color, self.light, V3(r, g, b))
	pcall(L.set_intensity, self.light, math.max(0, finite_or(o.intensity, 1)))
	pcall(L.set_falloff_start, self.light, 0)
	pcall(L.set_falloff_end, self.light, math.max(0.5, finite_or(o.range, 8)))
	pcall(L.set_casts_shadows, self.light, o.shadows == true)
	local spot = finite(o.spot) and o.spot > 0 and o.spot or nil
	if (spot ~= nil) ~= (self.spot_set == true) then
		pcall(L.set_type, self.light, spot and L.SPOT or L.OMNI)
		self.spot_set = spot ~= nil
	end
	if spot then
		pcall(L.set_spot_angle_start, self.light, 0)
		pcall(L.set_spot_angle_end, self.light, math.rad(math.min(spot, 170) / 2))
		local U = game.global("Unit")
		pcall(U.teleport_local_rotation, self.unit, 0, rotation_of(finite_or(o.yaw, 0), finite_or(o.pitch, -45), 0))
		self:settle()
	end
	return true
end

-- The unit's scene node at once, as a stopped world doesn't move it. move() and set() do it themselves.
function LightHandle:settle()
	pcall(game.global("World").update_unit, self.world, self.unit)
end

function LightHandle:move(pos)
	local at = vector(pos)
	if not at or not self:alive() then return false end
	game.global("Unit").teleport_local_position(self.unit, 0, at)
	self:settle()
	return true
end

function LightHandle:remove()
	if self:alive() then pcall(game.global("World").destroy_unit, self.world, self.unit) end
	self.unit = nil
end

local slowed = nil

-- How fast this player's game runs: 0 stops it, 1 is normal speed, anything between is slow motion. Only
-- with nobody else in the lobby, as another player's game would part from this one. A change of screen
-- sets it back to 1.
-- opts.lobby: slow or stop time with other players in the lobby too. The game's time scale is only
-- this machine's (it sets GAME_DT; the network and the game's update still run), so a mod passing it
-- must do the same on every machine at once, or the machines drift apart while it holds.
function M.time_scale(scale, opts)
	if not finite(scale) or scale < 0 or scale > 1 then return false, "out_of_range" end
	local lobby = type(opts) == "table" and opts.lobby == true
	if scale < 1 and not lobby and not game.alone() then return false, "solo_only" end
	if scale >= 1 then
		if slowed then
			rawset(_G, "PAUSED", false)
			rawset(_G, "TIME_SCALE", 1)
		end
		slowed = nil
		return true
	end
	slowed = { state = game.state(), scale = scale }
	rawset(_G, "PAUSED", scale == 0)
	rawset(_G, "TIME_SCALE", scale == 0 and 1 or scale)
	return true
end

-- 1 unless time_scale changed it.
function M.time_now()
	return slowed and slowed.scale or 1
end

-- What a Helldiver is drawn with. The avatar's own unit is never drawn (customization_component.lua:34):
-- the armour, helmet, cape and boots are units of their own, linked to it, and so are the weapons and
-- the backpack it carries (equipment_component.lua:94).
M.AVATAR_PARTS = { "heavy_armor_unit", "all_terrain_boots_unit", "helmet_unit", "cape_unit", "body_unit" }

local function linked_units(unit, out, seen)
	local U = game.global("Unit")
	if seen[unit] then return end
	seen[unit] = true
	out[#out + 1] = unit
	if type(U.children) == "function" then
		local list = {}
		if pcall(U.children, unit, list) then
			for _, child in ipairs(list) do linked_units(child, out, seen) end
		end
	end
end

-- The unit and every unit linked to it that draws as part of it: children, and for a Helldiver the
-- armour parts and what it carries.
function M.parts_of(unit)
	local out, seen = {}, {}
	linked_units(unit, out, seen)
	local custom = game.slaves("customization")[unit]
	local state = type(custom) == "table" and custom.state
	if type(state) == "table" then
		for _, key in ipairs(M.AVATAR_PARTS) do
			if state[key] then linked_units(state[key], out, seen) end
		end
	end
	for item, ctx in pairs(game.slaves("equipment")) do
		if type(ctx) == "table" and type(ctx.state) == "table" and ctx.state.wielder == unit then linked_units(item, out, seen) end
	end
	return out
end

-- Hidden Helldivers: unit -> the size it had.
local shrunk = setmetatable({}, { __mode = "k" })
M.SHRUNK = 1e-4

local function settle_parts(unit)
	local st = game.state()
	local proxy = type(st) == "table" and st.world_proxy
	local world = proxy and proxy:get_world()
	if not world then return end
	local W = game.global("World")
	for _, part in ipairs(M.parts_of(unit)) do pcall(W.update_unit, world, part) end
end

-- A Helldiver's cape: cloth, which doesn't follow a change of size, so it's hidden on its own.
function M.cape_of(unit)
	local custom = game.slaves("customization")[unit]
	local state = type(custom) == "table" and custom.state
	return type(state) == "table" and state.cape_unit or nil
end

-- Whether a unit is drawn, on this machine only: false hides it, shadow and all. Nothing else about it
-- changes. A Helldiver hides whole, armour and what it carries too, by shrinking to nothing and growing
-- back to the size it had: making a unit visible again would also show the meshes the game keeps
-- hidden, such as the stratagem radio. Its cape is cloth and hides on its own.
function M.visible(unit, on)
	local U, V3 = game.global("Unit"), game.global("Vector3")
	local ok, alive = pcall(U.alive, unit)
	if not (ok and alive) then return false, "no_target" end
	if not game.slaves("customization")[unit] then
		return (pcall(U.set_unit_visibility, unit, on ~= false))
	end
	local cape = M.cape_of(unit)
	if on == false then
		if not shrunk[unit] then
			local got, s = pcall(U.local_scale, unit, 0)
			if not got then return false, "no_target" end
			shrunk[unit] = { x = s.x, y = s.y, z = s.z }
		end
		pcall(U.set_local_scale, unit, 0, V3(M.SHRUNK, M.SHRUNK, M.SHRUNK))
		if cape then pcall(U.set_unit_visibility, cape, false) end
	else
		local s = shrunk[unit]
		shrunk[unit] = nil
		if s then pcall(U.set_local_scale, unit, 0, V3(s.x, s.y, s.z)) end
		if cape then pcall(U.set_unit_visibility, cape, true) end
	end
	settle_parts(unit)
	return true
end

-- Whether visible() has a Helldiver hidden.
function M.hidden(unit)
	return shrunk[unit] ~= nil
end

-- How far the engine keeps the most detailed models, as a multiple of the game's own (lod_object_
-- multiplier, a renderer setting). A camera further out than the game's own would see units drop their
-- models, and some vanish. nil gives the game's back. This player's only, and back at a change of screen.
effects.define({ id = "detail",
	apply = function(_, value)
		local app = game.global("Application")
		pcall(app.set_renderer_setting, "lod_object_multiplier", tostring(value))
	end,
	remove = function()
		local app = game.global("Application")
		local ok, own = pcall(app.user_setting, "render_settings", "lod_object_multiplier")
		pcall(app.set_renderer_setting, "lod_object_multiplier", tostring(ok and own or 1))
	end,
})

function M.detail(multiplier)
	if multiplier == nil then return effects.set("detail", false) end
	if not (finite(multiplier) and multiplier >= 1 and multiplier <= 100) then return false, "out_of_range" end
	return effects.set("detail", multiplier)
end

-- A value of the planet's look as the mission set it, before any change through shading(): a number, or
-- a list of 2 or 3. nil where it can't be read.
function M.planet_shading(name)
	local kind = shading_kind(name)
	if not kind then return nil, "unknown_shading" end
	local v = viewport()
	local SE = game.global("ShadingEnvironment")
	local env = v and type(v.get_shading_environment) == "function" and v:get_shading_environment() or nil
	if not (SE and env and SE[kind]) then return nil end
	local set = type(v.variable_values) == "table" and v.variable_values[name]
	if set then
		-- What shading() set is in the environment now: the planet's comes back for a frame without it.
		return nil, "changed"
	end
	local ok, value = pcall(SE[kind], env, name)
	if not ok or value == nil then return nil end
	if kind == "scalar" then return tonumber(value) end
	local out = { tonumber(value.x) or tonumber(value[1]), tonumber(value.y) or tonumber(value[2]) }
	if kind == "vector3" then out[3] = tonumber(value.z) or tonumber(value[3]) end
	if not (out[1] and out[2]) then return nil end
	return out
end

-- Which way the sunlight comes from in this player's view, as a unit vector pointing at the sun, or
-- nil where there's no sun to read: a sun_direction set through shading() first, else the planet's.
function M.sun()
	local v = viewport()
	if not v then return nil end
	local dir = nil
	-- What shading() set waits in the viewport's own list until the next frame (viewport_proxy.lua:104).
	local set = type(v.variable_values) == "table" and v.variable_values.sun_direction
	if type(set) == "table" and tonumber(set[1]) and tonumber(set[2]) and tonumber(set[3]) then dir = { x = set[1], y = set[2], z = set[3] } end
	if not dir then
		local SE = game.global("ShadingEnvironment")
		local env = type(v.get_shading_environment) == "function" and v:get_shading_environment() or nil
		if not (SE and env and SE.vector3) then return nil end
		local ok, d = pcall(SE.vector3, env, "sun_direction")
		if not (ok and d) then return nil end
		dir = { x = d.x, y = d.y, z = d.z }
	end
	local len = math.sqrt(dir.x * dir.x + dir.y * dir.y + dir.z * dir.z)
	if not (len > 1e-6) then return nil end
	-- The variable points the way the light travels: the sun is the other way.
	return { x = -dir.x / len, y = -dir.y / len, z = -dir.z / len }
end

local TIMES = { dawn = true, day = true, dusk = true, night = true }
local SWAMP = { swamp = true, swamp_dawn = true, swamp_day = true, swamp_dusk = true, swamp_night = true }

local function time_known(name, level)
	return TIMES[name] or (SWAMP[name] and type(level) == "table" and level.environment_name == "forest")
end

-- The time of day of the mission's look: "dawn", "day", "dusk" or "night", or nil for the mission's own.
-- blend, from 0 to 1, mixes in a second one, `towards`: dusk part way to night, say. Forest planets also
-- have "swamp", "swamp_dawn", "swamp_day", "swamp_dusk" and "swamp_night". This player's only.
function M.time_of_day(name, towards, blend)
	local st = game.state()
	local vp = type(st) == "table" and st.viewport
	local level = type(st) == "table" and st.generated_level
	if not (vp and game.in_mission()) then return false, "not_in_mission" end
	if name == nil then
		local own = type(level) == "table" and level.shading_environment_setting
		if own then vp:set_shading_environment_settings(own, 1) end
		return true
	end
	if not time_known(name, level) then return false, "wrong_environment" end
	if towards ~= nil and not time_known(towards, level) then return false, "wrong_environment" end
	local w = finite_or(blend, 0)
	w = math.max(0, math.min(1, w))
	if towards and w > 0 then
		vp:set_shading_environment_settings(name, 1, towards, w)
	else
		vp:set_shading_environment_settings(name, 1)
	end
	return true
end

-- From main.lua, once a frame: what a change of screen gives back.
-- The parts of a Helldiver that show or hide on their own, by name: the armour pieces the
-- customization state holds, the weapon in hand, the other weapons carried, and equipment that isn't
-- a weapon (a backpack). body is the whole figure under the armour.
M.HELLDIVER_PARTS = {
	helmet = { custom = "helmet_unit" }, heavy_armor = { custom = "heavy_armor_unit" }, boots = { custom = "all_terrain_boots_unit" },
	cape = { custom = "cape_unit" }, body = { custom = "body_unit" },
	weapon = { carried = "current" }, holstered = { carried = "holstered" }, backpack = { carried = "pack" },
}

-- The units of one part of a Helldiver (a name of HELLDIVER_PARTS), with what's linked to them, such as
-- a weapon's sights. Empty when the Helldiver has none.
function M.part_units(unit, part)
	local spec = M.HELLDIVER_PARTS[part]
	if not (spec and unit) then return {} end
	local units = {}
	if spec.custom then
		local custom = game.slaves("customization")[unit]
		local s = type(custom) == "table" and custom.state or {}
		if s[spec.custom] then units[1] = s[spec.custom] end
	else
		local inv = game.master(unit, "inventory")
		local current = inv and inv.current_weapon
		local weapons = {}
		for _, key in ipairs({ "primary_weapon", "sidearm_weapon", "current_weapon" }) do
			if inv and inv[key] then weapons[inv[key]] = true end
		end
		if spec.carried == "current" then
			units[1] = current
		else
			for item, ctx in pairs(game.slaves("equipment")) do
				if type(ctx) == "table" and type(ctx.state) == "table" and ctx.state.wielder == unit and item ~= current then
					if (spec.carried == "holstered") == (weapons[item] == true) then units[#units + 1] = item end
				end
			end
		end
	end
	local out, seen = {}, {}
	for _, u in ipairs(units) do linked_units(u, out, seen) end
	return out
end

-- Meshes hidden by part_visible: unit -> { [mesh index] = whether it showed before }.
local part_meshes = setmetatable({}, { __mode = "k" })

-- Shows or hides one part of a Helldiver, on this machine only. It hides mesh by mesh and gives each
-- mesh back as it was, so meshes the game keeps hidden stay hidden; a part hangs on a node of the
-- Helldiver, so the size of the part can't hide it. Answers false and "no_target" when the Helldiver has none.
function M.part_visible(unit, part, on)
	local U = game.global("Unit")
	local units = M.part_units(unit, part)
	if #units == 0 then return false, "no_target" end
	for _, u in ipairs(units) do
		if on == false then
			if not part_meshes[u] then
				local kept = {}
				local ok, n = pcall(U.num_meshes, u)
				for i = 0, (ok and n or 0) - 1 do
					local got, vis = pcall(U.mesh_visibility, u, i)
					kept[i] = not got or vis ~= false
					pcall(U.set_mesh_visibility, u, i, false)
				end
				part_meshes[u] = kept
			end
		else
			local kept = part_meshes[u]
			part_meshes[u] = nil
			for i, vis in pairs(kept or {}) do pcall(U.set_mesh_visibility, u, i, vis) end
		end
	end
	return true
end

-- Whether part_visible has a part of a Helldiver hidden.
function M.part_hidden(unit, part)
	for _, u in ipairs(M.part_units(unit, part)) do
		if part_meshes[u] then return true end
	end
	return false
end

-- Where a Helldiver stands and the way it faces, in degrees (the character's rotation_angle).
function M.placement(unit)
	local U, EA = game.global("Unit"), game.global("EntityAux")
	local ok, p = pcall(U.local_position, unit, 0)
	if not ok then return nil end
	local got, cs = pcall(EA.state_master, unit, "character")
	local angle = got and type(cs) == "table" and tonumber(cs.rotation_angle) or nil
	return { x = p.x, y = p.y, z = p.z }, angle and math.deg(angle) or nil
end

-- Puts a Helldiver at pos facing `angle` degrees (nil keeps the way it faces), on this machine only,
-- in a stopped game too. Every frame the game puts a Helldiver at the mover component's position and
-- turns it to the character's rotation_angle (character_component.lua:1000), so both the master and the slave
-- states change, as the game's own teleport changes them (mover_component.lua). The physics mover goes
-- along, never below `floor` (a height; nil for none): a mover under the ground falls out of the
-- level, and the game removes what falls out. The Helldiver itself goes as low as asked. A running
-- game carries on from the mover.
function M.place(unit, pos, angle, floor)
	local at = vector(pos)
	if not at then return false, "bad_type" end
	local U, V3, EA, box, Mover = game.global("Unit"), game.global("Vector3"), game.global("EntityAux"), game.global("Vector3Aux"), game.global("Mover")
	local ok, alive = pcall(U.alive, unit)
	if not (ok and alive) then return false, "no_target" end
	local x, y, z = V3.x(at), V3.y(at), V3.z(at)
	pcall(U.set_local_position, unit, 0, at)
	local got, mover = pcall(U.mover, unit)
	if got and mover and Mover then pcall(Mover.set_position, mover, V3(x, y, floor and math.max(z, floor) or z)) end
	for _, getter in ipairs({ "state_master", "state" }) do
		local has, ms = pcall(EA[getter], unit, "mover")
		if has and type(ms) == "table" then
			for _, key in ipairs({ "position", "previous_position", "last_position" }) do
				if ms[key] then ms[key] = box.box(ms[key], at) end
			end
			ms.position_x, ms.position_y, ms.position_z = x, y, z
		end
		if angle then
			local found, cs = pcall(EA[getter], unit, "character")
			if found and type(cs) == "table" and type(cs.rotation_angle) == "number" then cs.rotation_angle = math.rad(angle) end
		end
	end
	-- The rotation the game makes from a rotation_angle (character_component.lua:1000).
	local turn = rawget(math, "normalized_angle_to_quaternion")
	if angle and turn then pcall(U.set_local_rotation, unit, 0, turn(math.rad(angle))) end
	settle_parts(unit)
	return true
end

-- Poses that hold until the game ends them, and how each is left; every pose is then cleared with
-- no_animation_fullbody, which ends what a full-body animation left (at_ease has no way out of the pose).
M.POSE_EXITS = { radio_activate = "radio_deactivate", map_open = "map_close", sit = "stand", on_enter_stratagem_input = "on_exit_stratagem_input" }
M.POSE_CLEAR = "no_animation_fullbody"
local posed = setmetatable({}, { __mode = "k" })

-- Ends the pose pose() sent last to a Helldiver. Answers whether there was one. A stopped game shows
-- the change once it runs for a moment.
function M.end_pose(unit)
	local was = posed[unit]
	posed[unit] = nil
	if not was then return false end
	local U = game.global("Unit")
	if M.POSE_EXITS[was] then pcall(U.animation_event, unit, M.POSE_EXITS[was]) end
	pcall(U.animation_event, unit, M.POSE_CLEAR)
	return true
end

-- Sends one of a Helldiver's animation events as a pose, on this machine only, after ending the pose
-- sent before it, so poses don't pile up. Answers false and "no_event" when the unit hasn't that event.
-- A stopped game plays it once it runs for a moment.
function M.pose(unit, event)
	local U = game.global("Unit")
	local ok, has = pcall(U.has_animation_event, unit, event)
	if not (ok and has) then return false, "no_event" end
	M.end_pose(unit)
	if not pcall(U.animation_event, unit, event) then return false, "no_event" end
	posed[unit] = event
	return true
end

local function has_own_light(unit)
	local U = game.global("Unit")
	for _, part in ipairs(M.parts_of(unit)) do
		local ok, n = pcall(U.num_lights, part)
		if ok and n > 0 then return true end
	end
	return false
end

-- A Helldiver's flashlight, on this machine only, as the game lights it on a night mission. Only the
-- night armour carries one (a light in the armour's units): anywhere else this answers false and
-- "no_flashlight".
function M.flashlight(unit, on)
	local U = game.global("Unit")
	local ok, alive = pcall(U.alive, unit)
	if not (ok and alive) then return false, "no_target" end
	if not has_own_light(unit) then return false, "no_flashlight" end
	return (pcall(U.flow_event, unit, on and "flashlight_on" or "flashlight_off"))
end

-- Things lying about that a Helldiver picks up: a dropped support weapon, a backpack, an ammo box.
local PICKUP_KINDS = { "weapon_pickup", "backpack_pickup", "ammo_pickup" }
local function catalog() return catalog_lib end
local PICKUP_KIND = { weapon_pickup = true, backpack_pickup = true, ammo_pickup = true }

local function live(unit)
	local ok, is = pcall(game.global("Unit").alive, unit)
	return ok and is == true
end

local function pickup_kind(unit)
	for _, kind in ipairs(PICKUP_KINDS) do
		if game.slaves(kind)[unit] then return kind end
	end
	return nil
end

-- The pickups lying on the ground within radius of pos, nearest first: { unit, kind, position, enabled,
-- owned, opening, weapon } each. kind is "weapon_pickup", "backpack_pickup" or "ammo_pickup"; kinds: a list of
-- those to keep, or nil for all. pos and radius may both be nil for every pickup on the map. owned: this machine holds
-- it, so remove_pickup can take it at once. opening: true while it waits in the crate that brought it; a dropped
-- weapon or a corpse's starts without. weapon: the unit path of the weapon it gives, for a weapon or a backpack.
-- backpack: the unit path of the pack it gives. stratagem: the name of the stratagem whose crate holds it, or nil.
-- Free to client mods.
function M.pickups(pos, radius, kinds)
	local out = {}
	if not game.in_mission() then return out end
	local units, aux = game.global("Unit"), game.global("EntityAux")
	local px, py
	if pos then
		local ok
		ok, px, py = pcall(function() return pos.x, pos.y end)
		if not (ok and type(px) == "number" and type(py) == "number") then return out end
		radius = tonumber(radius) or 15
	end
	local want
	if type(kinds) == "table" then
		want = {}
		for _, k in ipairs(kinds) do want[k] = true end
	end
	local seen = {}
	for _, kind in ipairs(PICKUP_KINDS) do
		if not want or want[kind] then
			for unit, ctx in pairs(game.slaves(kind)) do
				if not seen[unit] and live(unit) then
					local at = units.world_position(unit, 0)
					local d = px and math.sqrt((at.x - px) ^ 2 + (at.y - py) ^ 2) or 0
					if not px or d <= radius then
						seen[unit] = true
						local state = type(ctx) == "table" and (ctx.state or ctx) or {}
						local master = game.masters(kind)[unit]
						local mine = type(master) == "table" and master.state or nil
						local info = type(ctx) == "table" and type(ctx.settings) == "table" and ctx.settings.pickup_info
						info = type(info) == "table" and info or {}
						local s = catalog().stratagem_of(info.weapon_path or info.backpack_path)
						out[#out + 1] = { unit = unit, kind = kind, position = { x = at.x, y = at.y, z = at.z }, enabled = state.enabled ~= false,
							owned = aux.owned(unit) == true, opening = (mine and (tonumber(mine.hide_time) or 0) > 0) or false,
							weapon = info.weapon_path, backpack = info.backpack_path, stratagem = s and s.name or nil, distance = d }
					end
				end
			end
		end
	end
	table.sort(out, function(a, b) return a.distance < b.distance end)
	for _, p in ipairs(out) do p.distance = nil end
	return out
end

-- What the host asks the machines that own pickups to remove: a list shared as lobby member data, as
-- api.player.damage shares hits. Only the machine that owns a pickup may destroy it, as the game asserts in
-- EntitySpawner.despawn_entity, and the destruction reaches every machine through the game object.
local REMOVE_KEY = "obsidian.api:remove_pickup"
local REMOVE_KEPT = 24
local REMOVE_SHARED_MAX = 200
local REMOVE_EVERY = 0.25
local removal = { seq = 0, list = {}, mission = nil, top = nil, wait = 0 }

local function mission_of(st)
	return tostring(type(st) == "table" and st.mission_seed or 0)
end

local function share_removals(st)
	local lobby = game.lobby()
	if not lobby then return false end
	while true do
		local parts = {}
		for i, r in ipairs(removal.list) do parts[i] = r.seq .. "@" .. r.id end
		local text = mission_of(st) .. ";" .. table.concat(parts, "|")
		if #text <= REMOVE_SHARED_MAX or #removal.list == 0 then
			local ok = pcall(lobby.set_member_data, lobby, REMOVE_KEY, text)
			return ok
		end
		table.remove(removal.list, 1)
	end
end

-- Removes a pickup from the ground for every player in the mission, through the game's own destruction of the
-- entity. unit: from pickups or api.bots.usables. The machine that owns it takes it at once; the host asks the
-- owner for one held by another machine, which takes it a moment later. Any other client is refused: only the
-- host and the owner may remove a pickup, so each machine sees the same game. Answers true, or true and "asked"
-- when it went to the owner; false and "not_in_mission", "gone", "not_a_pickup", "not_owner" or "not_available".
function M.remove_pickup(unit)
	local st = game.state()
	if not game.in_mission() or type(st) ~= "table" or not st.entity_spawner then return false, "not_in_mission" end
	if not live(unit) then return false, "gone" end
	if not pickup_kind(unit) then return false, "not_a_pickup" end
	if game.global("EntityAux").owned(unit) then
		local ok, why = pcall(st.entity_spawner.despawn_entity, st.entity_spawner, unit)
		if not ok then return false, tostring(why) end
		return true
	end
	if not game.is_host() then return false, "not_owner" end
	if type(st.entity_storage) ~= "table" or not game.lobby() then return false, "not_available" end
	local ok, id = pcall(st.entity_storage.go_id, st.entity_storage, unit)
	if not (ok and type(id) == "number") then return false, "not_available" end
	if removal.mission ~= mission_of(st) then removal.mission, removal.list = mission_of(st), {} end
	removal.seq = removal.seq + 1
	removal.list[#removal.list + 1] = { seq = removal.seq, id = id }
	while #removal.list > REMOVE_KEPT do table.remove(removal.list, 1) end
	if not share_removals(st) then return false, "not_available" end
	return true, "asked"
end

-- The requests in the host's shared text: mission, then { { seq, id } }.
local function decode_removals(text)
	if type(text) ~= "string" then return nil end
	local mission, rest = text:match("^([^;]*);(.*)$")
	if not mission then return nil end
	local out = { mission = mission, list = {} }
	for seq, id in rest:gmatch("(%d+)@(%d+)") do out.list[#out.list + 1] = { seq = tonumber(seq), id = tonumber(id) } end
	return out
end

-- The owner's side: what the host asked for and this machine owns goes, once. A new request counts by the
-- number it carries, so a game object id used again later is left alone.
local function pickup_requests(st)
	if not game.in_mission() or game.is_host() then return end
	removal.wait = removal.wait - (game.global("ENGINE_DT") or 0.016)
	if removal.wait > 0 then return end
	removal.wait = REMOVE_EVERY
	local lobby = game.lobby()
	if not lobby then return end
	local ok, host = pcall(lobby.lobby_host, lobby)
	if not (ok and host) then return end
	local got, text = pcall(lobby.member_data, lobby, host, REMOVE_KEY)
	local e = got and decode_removals(text)
	local mission = mission_of(st)
	if not e or e.mission ~= mission then return end
	if removal.mission ~= mission then removal.mission, removal.list, removal.top = mission, {}, nil end
	local top = removal.top
	local most = top or 0
	local storage = type(st) == "table" and st.entity_storage
	for _, r in ipairs(e.list) do
		if top and r.seq > top and type(storage) == "table" then
			local found, unit = pcall(storage.unit, storage, r.id)
			if found and unit and live(unit) and pickup_kind(unit) and game.global("EntityAux").owned(unit) then
				M.remove_pickup(unit)
			end
		end
		most = math.max(most, r.seq)
	end
	removal.top = most
end

function M.tick()
	local st = game.state()
	-- Effects whose unit or mission went: the game removed them with it.
	if next(attached) ~= nil then
		local U, world = game.global("Unit"), particle_world()
		for handle, a in pairs(attached) do
			local ok, alive = pcall(U.alive, a.unit)
			if not (ok and alive) or a.world ~= world then attached[handle] = nil end
		end
	end
	if next(props) ~= nil then
		local U = game.global("Unit")
		for p in pairs(props) do
			local ok, alive = pcall(U.alive, p.on)
			if not (ok and alive) then p:remove() end
		end
	end
	if held and held.state ~= st then
		held = nil
	end
	if slowed and slowed.state ~= st then
		slowed = nil
		rawset(_G, "PAUSED", false)
		rawset(_G, "TIME_SCALE", 1)
	end
	pickup_requests(st)
end

-- From main.lua: the wrap that moves a taken camera. A wrap, so it runs in any lobby, for client mods.
function M.install()
	local wrap = obsidian.wrap or obsidian.hook
	wrap("CameraManager", "update", function(original, self, ...)
		if held then
			if held.state ~= game.state() then
				held = nil
			else
				local ok, err = pcall(drive, self)
				if ok then return end
				obsidian.log("camera: " .. tostring(err))
				pcall(give_back, self)
				held = nil
			end
		end
		return original(self, ...)
	end)
end

return M
