-- Messages and map marks, through the game's own HUD.
local game = obsidian.module("lib/game")
local map = obsidian.module("lib/map")

local M = {}

-- A hint shows a text key. Its parameters are pattern and value pairs that the game's formatter runs
-- over the text, so a pattern matching all of it shows a mod's own words. The icon and the sound are
-- those of this hint.
local CARRIER = "hint_alarm"
local WHOLE_TEXT = "^.*$"

-- text: a hint name from HintSettings, or words to show. seconds: nil for the game's 7. It shows
-- with the game's hints turned off too.
function M.hint(text, seconds)
	local st = game.state()
	local hints = type(st) == "table" and st.hint_manager
	if not hints then return false, "not_in_mission" end
	if type(text) ~= "string" or text == "" then return false, "bad_type" end
	if seconds ~= nil and not (type(seconds) == "number" and seconds > 0) then return false, "out_of_range" end
	local known = game.global("HintSettings")
	if known and known[text] then
		hints:add_hint(text, true, nil, nil, seconds, true)
	elseif obsidian.capabilities.notify then
		-- The loader's own box for a mod's words, where Obsidian's messages go first and a mod can only
		-- have so many waiting.
		return obsidian.notify(text, seconds)
	else
		hints:add_hint(CARRIER, true, { WHOLE_TEXT, (string.gsub(text, "%%", "%%%%")) }, nil, seconds, true)
	end
	return true
end

-- A menu of the ship by name, as a terminal opens it: "armory", "encyclopedia", "training", "main",
-- "loadout" and so on. A menu reads the player who opened it, and Loadout and the briefing read the
-- mission, so opts.seed gives them one. opts.pad is a pad number, nil for the main player's.
function M.open(name, opts)
	local st = game.state()
	if type(st) ~= "table" or type(st.show_menu) ~= "function" or type(st.screens) ~= "table" then return false, "not_on_ship" end
	if not st.screens[name] then return false, "unknown" end
	opts = opts or {}
	if opts.seed ~= nil and type(opts.seed) ~= "number" then return false, "bad_type" end
	local settings = game.global("GameSettings")
	local params = { user_pad_number = opts.pad or settings.get_main_pad_number() }
	if opts.seed then
		st.mission_seed = opts.seed
		params.mission_seed = opts.seed
		game.global("SaveManager"):set("next_mission_seed", opts.seed)
	end
	st:show_menu(name, params)
	return true
end

-- Closes the top menu.
function M.close()
	local st = game.state()
	if type(st) ~= "table" or type(st.pop_menu) ~= "function" then return false, "not_on_ship" end
	if not (type(st.active_screens) == "table" and #st.active_screens > 0) then return false, "out_of_range" end
	st:pop_menu()
	return true
end

-- The name of every menu this state can open.
function M.menus()
	local st = game.state()
	local out = {}
	for name in pairs(type(st) == "table" and type(st.screens) == "table" and st.screens or {}) do out[#out + 1] = name end
	table.sort(out)
	return out
end

local NO_PING = map.NO_PING

local function clamp(n)
	return math.max(NO_PING + 1, math.min(n, -NO_PING - 1))
end

-- The player's map mark at a world position, or off with nil. Every player sees it.
function M.ping(pos)
	local st = game.state()
	local record = game.me(st)
	local level = type(st) == "table" and st.generated_level
	if not (record and level and level.map_size and game.in_mission()) then return false, "not_in_mission" end
	if pos == nil then
		record.player_go:set("map_ping", { NO_PING, NO_PING })
		return true
	end
	local x, y = map.to_map(pos, level)
	if not x then return false, "bad_type" end
	record.player_go:set("map_ping", { clamp(x), clamp(y) })
	return true
end

-- A line in the game's text chat from this player, as if typed: every player sees it under this
-- player's name, players without the mod too. Answers false, "not_available" where the game has no
-- chat (the main menu, a game with no player of this machine).
function M.chat(text)
	if type(text) ~= "string" or text == "" then return false, "bad_type" end
	if #text > 200 then return false, "out_of_range" end
	local st = game.state()
	local chat = type(st) == "table" and st.text_chat
	if type(chat) ~= "table" or not chat.network_router then return false, "not_available" end
	local ok, player = pcall(chat.get_typing_player, chat)
	if not (ok and type(player) == "table" and player.player_index) then return false, "not_available" end
	local sent, err = pcall(chat.network_router.transmit_to_all, chat.network_router, "rpc_text_chat", player.player_index, text)
	if not sent then return false, tostring(err) end
	return true
end

local function pack(...) return { n = select("#", ...), ... } end

-- Runs fn with some of the game's text keys showing other words, as LocalizationManager gives them:
-- texts is { key = words }. Only while fn runs, so a screen of the game can be reused with a mod's
-- words and nothing else changes. Answers what fn answers; an error in fn is raised again after.
function M.with_texts(texts, fn, ...)
	if type(texts) ~= "table" or type(fn) ~= "function" then error("with_texts(texts, fn): bad_type", 2) end
	local lm = game.global("LocalizationManager")
	if type(lm) ~= "table" or type(lm.string) ~= "function" then return fn(...) end
	local real = lm.string
	lm.string = function(self, key, ...)
		local own = texts[key]
		if own ~= nil then return own end
		return real(self, key, ...)
	end
	local r = pack(pcall(fn, ...))
	lm.string = real
	if not r[1] then error(r[2], 0) end
	return unpack(r, 2, r.n)
end

-- Speech over a Helldiver: the words the game shows over a player who uses a quick message (Yes, No,
-- Wait, Move). The game keeps the one showing in the customization component's state of each unit
-- (current_communication_event = { time, duration, event_info = { text = <text key> } }) and draws it
-- in CustomizationComponent.draw_ui, through LocalizationManager:string. A mod's words go under a key of
-- the API's own, which shows them while draw_ui runs.
local SPEECH_KEY = "obsidian_speech_"
local speech = { texts = {}, n = 0, hooked = false }

local function hook_speech()
	if speech.hooked then return end
	speech.hooked = true
	obsidian.hook("CustomizationComponent", "draw_ui", function(original, ...)
		if next(speech.texts) == nil then return original(...) end
		return M.with_texts(speech.texts, original, ...)
	end)
end

-- Shows `text` over the Helldiver `unit` (any player's, this machine only, with no voice or gesture) for
-- `seconds` (the game's 3 when nil), in the look of the game's quick messages, replacing one that shows.
-- Answers false and "no_avatar" for a unit without the game's customization state.
function M.speech(unit, text, seconds)
	if type(text) ~= "string" or text == "" then return false, "bad_type" end
	if seconds ~= nil and not (type(seconds) == "number" and seconds > 0 and seconds <= 30) then return false, "out_of_range" end
	local ctx = unit and game.slaves("customization")[unit]
	local state = type(ctx) == "table" and ctx.state
	if type(state) ~= "table" then return false, "no_avatar" end
	hook_speech()
	-- One key per unit, so words over two players don't overwrite each other.
	local key = state.obsidian_speech_key
	if not key then
		speech.n = speech.n + 1
		key = SPEECH_KEY .. speech.n
		state.obsidian_speech_key = key
	end
	speech.texts[key] = text
	state.current_communication_event = { time = 0, duration = seconds or 3, event_info = { text = key } }
	return true
end

-- AN ON-SCREEN KEYBOARD, for a player on a gamepad: numbers, letters, some marks, and a row of keys with icons.

local KEY_H, KEY_GAP, COLUMNS = 38, 4, 10
local ICONS = { material = "obsidian/keyboard", name = "obsidian_keyboard", cells = 8, clear = 0, cancel = 1, confirm = 2, caps = 3, erase = 4, side = 20 }
-- The gamepad's button for a key, as the game names it in its texts: its symbol is the one of the player's pad.
local BUTTONS, BUTTON_SIDE = { caps = "#triangle", erase = "#square", cancel = "#circle" }, 26
local GREY, GOLD = { 255, 198, 198, 198 }, { 255, 240, 175, 80 }
-- Each key: id (what it types, or what it does), col, wide (in columns).
local ROWS, KEYS = {}, {}
for r, line in ipairs({ "1234567890", "qwertyuiop", "asdfghjkl-", "zxcvbnm.'!", "?&" }) do
	ROWS[r] = {}
	for c in line:gmatch(".") do table.insert(ROWS[r], { id = c, col = #ROWS[r] + 1, wide = 1 }) end
end
table.insert(ROWS[5], { id = " ", col = 3, wide = 8 })
ROWS[6] = {}
for i, id in ipairs({ "caps", "erase", "clear", "cancel", "confirm" }) do ROWS[6][i] = { id = id, col = i * 2 - 1, wide = 2 } end
for r, row in ipairs(ROWS) do for i, k in ipairs(row) do KEYS[k.id] = { row = r, at = i } end end

-- At load, as a gui takes its list of materials when it is made.
ICONS.listed = type(obsidian.ui) == "table" and type(obsidian.ui.list_with) == "function" and obsidian.ui.list_with(ICONS.material, "menu/menu") == true

local Keyboard = {}
Keyboard.__index = Keyboard

local function letters(text) return select(2, text:gsub("[^\128-\191]", "")) end

-- How high a keyboard is.
function M.keyboard_height() return #ROWS * (KEY_H + KEY_GAP) - KEY_GAP end

-- An on-screen keyboard, for a text box of a mod in a menu of the ship. Answers nil and "keyboard" for the player on mouse
-- and keyboard, who types with the real one. opts: pad (the pad number of the player, the main player's when left out), text
-- (what is there already), max (the most letters, 24 when left out). Each frame, give it the menu's input and draw it. Its
-- text is in `text`, which the mod can also set.
function M.keyboard(opts)
	if opts ~= nil and type(opts) ~= "table" then return nil, "bad_type" end
	opts = opts or {}
	local max = opts.max or 24
	if (opts.text ~= nil and type(opts.text) ~= "string") or type(max) ~= "number" then return nil, "bad_type" end
	if max < 1 then return nil, "out_of_range" end
	local settings = game.global("GameSettings")
	local pad = opts.pad or (settings and settings.get_main_pad_number())
	if pad == game.global("KEYBOARD_MOUSE_PAD_NUMBER") then return nil, "keyboard" end
	return setmetatable({ pad = pad, text = opts.text or "", max = max, caps = false, row = 2, key = 1, col = 1, time = 0 }, Keyboard)
end

-- The key chosen: what it types, in small letters, or "caps", "erase", "clear", "cancel" or "confirm".
function Keyboard:at() return ROWS[self.row][self.key].id end

-- Chooses a key by what at() answers for it.
function Keyboard:go_to(id)
	local k = KEYS[id]
	if not k then return false, "unknown" end
	self.row, self.key, self.col = k.row, k.at, ROWS[k.row][k.at].col
	return true
end

-- A letter at the start of a word is a capital, and with caps lock all are.
local function capitals(self) return self.caps or self.text == "" or self.text:find("[ %-]$") ~= nil end

local function press(self, id)
	if id == "confirm" or id == "cancel" then return id end
	if id == "caps" then
		self.caps = not self.caps
		return "moved"
	end
	if id == "clear" or id == "erase" then
		if self.text == "" then return "full" end
		self.text = id == "clear" and "" or self.text:gsub("[^\128-\191][\128-\191]*$", "")
		return "typed"
	end
	if letters(self.text) >= self.max then return "full" end
	self.text = self.text .. (capitals(self) and id:upper() or id)
	return "typed"
end

-- Takes a frame of a menu's input: the arrows and `select`, and the buttons shown on their keys: `back` to cancel, `square` (X)
-- to erase one letter, and `triangle` (Y) for caps lock. Answers "confirm" or "cancel" when the player is done, "typed" when the text
-- changed, "moved" when the choice did, "full" when a press could do nothing, or nil.
function Keyboard:input(input)
	local id = input.back and "cancel" or input.triangle and "caps" or input.square and "erase"
	if id then return press(self, id) end
	if input.left or input.right then
		local row = ROWS[self.row]
		self.key = (self.key - 1 + (input.left and -1 or 1)) % #row + 1
		self.col = row[self.key].col
		return "moved"
	end
	if input.up or input.down then
		self.row = (self.row - 1 + (input.up and -1 or 1)) % #ROWS + 1
		for i, k in ipairs(ROWS[self.row]) do
			if self.col >= k.col and self.col < k.col + k.wide then self.key = i end
		end
		return "moved"
	end
	return input.select and press(self, self:at()) or nil
end

-- Draws it in the gui of a menu of the ship, inside the layout the mod has begun, and answers how high it is. x is its left
-- edge, y its top, w its width, z its depth (it takes 5), dt the frame's seconds.
function Keyboard:draw(gui, x, y, w, z, dt)
	local V2, V3, Color = game.global("Vector2"), game.global("Vector3"), game.global("Color")
	local font = game.global("FontSettings").fonts.body_large
	self.time = self.time + (dt or 0)
	local column, upper = (w + KEY_GAP) / COLUMNS, capitals(self)
	local lm = game.global("LocalizationManager")
	local function paint(c) return Color(c[1], c[2], c[3], c[4]) end
	for r, row in ipairs(ROWS) do
		for i, k in ipairs(row) do
			local kw = k.wide * column - KEY_GAP
			local kx, ky = x + (k.col - 1) * column, y - r * (KEY_H + KEY_GAP) + KEY_GAP
			gui:draw_texture("listbox_01", V3(kx, ky, z), V2(kw, KEY_H), "color", Color(255, 255, 255, 255))
			if r == self.row and i == self.key then
				gui:draw_texture("selectionbox_01", V3(kx, ky, z + 1), V2(kw, KEY_H), "color", Color(160 + 40 * math.cos(self.time * 6), 255, 255, 255))
			end
			local icon = ICONS[k.id]
			if icon then
				local s, c = ICONS.side, k.id == "caps" and self.caps and GOLD or GREY
				-- The symbol of its button, then the icon, both in the middle.
				local button = BUTTONS[k.id] and lm:get_modified_string(BUTTONS[k.id], "pad" .. tostring(self.pad))
				local bw = button and gui:get_text_bounds(button, BUTTON_SIDE, font.class) + 8 or 0
				local from = kx + (kw - s - bw) / 2
				if button then
					gui:draw_text(button, V3(from, ky + KEY_H / 2 - BUTTON_SIDE * 0.235, z + 3), "color", Color(255, 255, 255, 255), "font_size", BUTTON_SIDE, "font_name", font.class)
				end
				if ICONS.listed then
					gui:draw_texture(ICONS.name, V3(from + bw, ky + (KEY_H - s) / 2, z + 3), V2(s, s), "color", paint(c),
						"uv", { V2(icon / ICONS.cells, 0), V2((icon + 1) / ICONS.cells, 1) })
				end
			elseif k.id == " " then
				gui:draw_rect(V3(kx + kw / 2, ky + 13, z + 3), V2(kw * 0.5, 2), paint(GREY))
			else
				local s = upper and k.id:upper() or k.id
				gui:draw_text(s, V3(kx + (kw - gui:get_text_bounds(s, font.font_size, font.class)) / 2, ky + KEY_H / 2 - 6, z + 3), "color", Color(255, 255, 255, 255),
					"font_size", font.font_size, "font_name", font.class)
			end
		end
	end
	return M.keyboard_height()
end

return M
