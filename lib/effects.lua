-- Effects: named switches that stay on across respawns and missions. The game rebuilds component
-- flags per mission and avatar state per spawn, so an effect is applied again whenever the state
-- or the avatar changes. An effect has a value: false when off, true or a number when on.
--
-- define{ id, apply = fn(ctx, value), remove = fn(ctx, value), frame = fn(ctx, value, dt), per_player = true }
-- ctx: state, name (of the state), record (the player's), unit (their avatar, or nil) and pad (their pad's number).
--
-- An effect with per_player can also be set for another player of this machine, by the number of their pad
-- (record.pad_number). Each player has values of their own, and the functions run once for each.
local game = obsidian.module("lib/game")

-- values: the main player's, which is also where effects on the whole game are kept. others: by pad,
-- { values, last_state, last_unit }. pads: those pads in a list, which can grow while it is gone through.
local M = { defs = {}, order = {}, values = {}, others = {}, pads = {}, paused = false, last_state = nil, last_unit = nil }

local function main_pad()
	local settings = game.global("GameSettings")
	return settings and settings.get_main_pad_number and settings.get_main_pad_number()
end

-- The pad of a player who isn't the main one, or nil.
local function other(pad)
	if pad ~= nil and pad ~= main_pad() then return pad end
end

local function record_of(st, pad)
	for _, p in ipairs(type(st) == "table" and st.players or {}) do
		if p.pad_number == pad and p.player_go and p.player_go:owned() then return p end
	end
end

local function context(pad)
	local st, name = game.state()
	local record
	if pad then record = record_of(st, pad) else record = game.me(st) end
	return { state = st, name = name, record = record, unit = game.avatar(record), pad = pad or main_pad() }
end

local function call(def, what, ...)
	local fn = def[what]
	if not fn then return end
	local ok, err = pcall(fn, ...)
	if not ok then obsidian.log("effect " .. def.id .. " " .. what .. ": " .. tostring(err)) end
end

function M.define(def)
	if type(def) ~= "table" or def.id == nil then return nil, "bad_type" end
	-- Defined again, as by a mod that loads twice: the new one takes the place of the old.
	if not M.defs[def.id] then M.order[#M.order + 1] = def.id end
	M.defs[def.id] = def
	return def
end

-- pad: another player of this machine, by the number of their pad; the main player without it.
function M.get(id, pad)
	pad = other(pad)
	local of = pad and M.others[pad]
	if pad then return of and of.values[id] or false end
	return M.values[id] or false
end

function M.is_on(id, pad)
	return M.get(id, pad) and true or false
end

-- value false or nil switches it off. A changed value applies again. pad: another player of this machine, by the
-- number of their pad. Answers false, "not_per_player" for an effect on the whole game.
function M.set(id, value, pad)
	local def = M.defs[id]
	if not def then return false end
	pad = other(pad)
	if pad and not def.per_player then return false, "not_per_player" end
	if value == nil then value = false end
	local before = M.get(id, pad)
	if before == value then return true end
	local values = M.values
	if pad then
		if not M.others[pad] then
			M.others[pad] = { values = {} }
			M.pads[#M.pads + 1] = pad
		end
		values = M.others[pad].values
	end
	values[id] = value or nil
	if M.paused then return true end
	local ctx = context(pad)
	if before and not value then
		call(def, "remove", ctx, before)
	elseif value then
		call(def, "apply", ctx, value)
	end
	return true
end

function M.toggle(id, pad)
	return M.set(id, not M.is_on(id, pad), pad)
end

local function each_active(values, fn)
	for _, id in ipairs(M.order) do
		local value = values[id]
		if value then fn(M.defs[id], value) end
	end
end

-- fn(def, ctx, value) for every effect that is on, each player's in turn.
local function everyone(fn)
	if next(M.values) ~= nil then
		local ctx = context()
		each_active(M.values, function(def, value) fn(def, ctx, value) end)
	end
	for _, pad in ipairs(M.pads) do
		local of = M.others[pad]
		if next(of.values) ~= nil then
			local ctx = context(pad)
			each_active(of.values, function(def, value) fn(def, ctx, value) end)
		end
	end
end

-- One player's frame. of: where their values and what was last seen are kept.
local function frame(of, pad, dt)
	if next(of.values) == nil then return end
	local ctx = context(pad)
	if ctx.state ~= of.last_state or ctx.unit ~= of.last_unit then
		of.last_state, of.last_unit = ctx.state, ctx.unit
		each_active(of.values, function(def, value) call(def, "apply", ctx, value) end)
	end
	each_active(of.values, function(def, value) call(def, "frame", ctx, value, dt) end)
end

-- From the frame callback, which the loader runs only in a cleared session.
function M.tick(dt)
	if M.paused then return end
	frame(M, nil, dt)
	for _, pad in ipairs(M.pads) do frame(M.others[pad], pad, dt) end
end

-- The session stopped being cleared: every effect comes off, and remembers it was on.
function M.pause()
	if M.paused then return end
	everyone(function(def, ctx, value) call(def, "remove", ctx, value) end)
	M.paused = true
end

function M.resume()
	if not M.paused then return end
	M.paused = false
	M.last_state, M.last_unit = nil, nil
	for _, of in pairs(M.others) do of.last_state, of.last_unit = nil, nil end
end

-- Every effect off, of every player of this machine.
function M.clear()
	if not M.paused then everyone(function(def, ctx, value) call(def, "remove", ctx, value) end) end
	M.values = {}
	for _, of in pairs(M.others) do of.values = {} end
end

function M.active(pad)
	pad = other(pad)
	local values = M.values
	if pad then values = M.others[pad] and M.others[pad].values or {} end
	local out = {}
	each_active(values, function(def) out[#out + 1] = def.id end)
	return out
end

return M
