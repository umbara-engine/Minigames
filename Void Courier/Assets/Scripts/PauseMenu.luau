--!strict
-- The pause menu. Esc (or a gamepad's Start) stops the game (`Time.time_scale` 0: the ship,
-- the belt and the effects' sounds stand still) and opens SETTINGS over it, the game blurred
-- behind; Esc, Start, a gamepad's B or RESUME close it and the run goes on.
--
-- - AUDIO: the game's volume (a slider) and the music's;
-- - GAMEPLAY: screen shake on or off;
-- - DISPLAY: borderless (full screen at the display's size) or a window, the window's size,
--   VSync and a frame rate limit;
-- - GRAPHICS: the render resolution.
--
-- Up and down (the arrows, the d-pad, the left stick, W and S) move along the rows; left and
-- right (or A and D) change the row's setting, as clicking its arrows does (a click on the
-- row moves on to the next). What's chosen holds at once (the window's mode and size half a
-- second after the last change, so leafing through sizes doesn't jump the window about) and is
-- saved (`Save`, key "settings"): the next game starts with it. QUIT GAME asks once more, then
-- quits (in the editor: stops playing).
--
-- It makes its own canvas over the HUD when the game starts; nothing to set up but an entity
-- with this script and its fonts and click.
local PauseMenu = GameScript()

PauseMenu.accent = Field(Color(0.3, 0.95, 1), {
	tooltip = "The menu's accent: its frame, the focus bar, the volume's fill.",
})
PauseMenu.warning = Field(Color(1, 0.25, 0.8), {
	tooltip = "QUIT GAME's colour, and PAUSED.",
})
PauseMenu.sort_order = Field(50, {
	tooltip = "The menu's canvas's sort order: over the HUD's.",
})
PauseMenu.title_font = Font()
PauseMenu.label_font = Font()
PauseMenu.body_font = Font()
PauseMenu.click = AudioClip()

local SAVE_KEY = "settings"

-- The panel (reference pixels), its margins, a row's height and the controls' width.
local W, H = 1080, 820
local PAD = 64
local ROW_H = 48
local CONTROL_W = 400
local SECTION_H = 42

local WHITE = vector.create(1, 1, 1)
local INK = vector.create(0.02, 0.02, 0.05)

-- Settings that are choices among options: each option's text and value.
type Option = { text: string, value: any }
type Row = {
	name: string,
	entity: any,
	value_text: any,
	label: any,
	options: { Option },
	index: number,
	apply: ((any) -> ())?,
	pips: { any },
	left: any,
	right: any,
	slider: any,
	enabled: boolean,
	bar: any,
}

local function v2(x: number, y: number): vector
	return vector.create(x, y, 0)
end

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function guid(a: any): string
	if a == nil then
		return ""
	end
	if typeof(a) == "string" then
		return a
	end
	return a.guid
end

-- The option whose value is nearest `v` (numbers) or equal to it.
local function nearest(options: { Option }, v: any): number
	local best, best_d = 1, math.huge
	for i, o in options do
		local d = if type(v) == "number" and type(o.value) == "number"
			then math.abs(o.value - v)
			elseif o.value == v then 0
			else math.huge
		if d < best_d then
			best, best_d = i, d
		end
	end
	return best
end

local function on_off(): { Option }
	return { { text = "OFF", value = false }, { text = "ON", value = true } }
end

-- The display's sizes, each once (the largest refresh rate of each), largest first, and the
-- window's own size if the display doesn't list it.
local function resolutions(): { Option }
	local out: { Option } = {}
	local seen = {}
	for _, r in Screen.resolutions() do
		local key = `{r.width}x{r.height}`
		if not seen[key] then
			seen[key] = true
			table.insert(out, { text = `{r.width} × {r.height}`, value = { r.width, r.height } })
		end
	end
	local now = Screen.resolution
	local key = `{now.width}x{now.height}`
	if not seen[key] and now.width > 0 then
		table.insert(out, { text = `{now.width} × {now.height}`, value = { now.width, now.height } })
		table.sort(out, function(a, b)
			return a.value[1] * a.value[2] > b.value[1] * b.value[2]
		end)
	end
	if #out == 0 then
		out = { { text = "1920 × 1080", value = { 1920, 1080 } } }
	end
	return out
end

function PauseMenu:start()
	self._open = false
	self._rows = {} :: { Row }
	self._arrows = {} :: { [number]: Row }
	self._stick = { x = { dir = 0, next = 0 }, y = { dir = 0, next = 0 } }
	self._focus_id = nil :: number?
	self._display_at = nil :: number?
	self._quit_armed = nil :: number?
	self._scale = 1
	self._scheme = ""
	self._bold = guid(self.title_font)
	self._semibold = guid(self.label_font)
	self._music = 1.0
	self._shake = true
	self:load()
	self:build()
	self._root.active = false
end

function PauseMenu:is_open(): boolean
	return self._open
end

-- What was saved the last time, set before anything is shown.
function PauseMenu:load()
	local s = Save.get(SAVE_KEY)
	if type(s) ~= "table" then
		return
	end
	self._saved = s
	if type(s.volume) == "number" then
		Audio.volume = clamp01(s.volume)
	end
	if type(s.music) == "number" then
		self._music = clamp01(s.music)
		Audio.set_bus_volume("music", self._music)
	end
	if type(s.shake) == "boolean" then
		self._shake = s.shake
		self:apply_shake()
	end
	if type(s.vsync) == "boolean" then
		Graphics.vsync = s.vsync
	end
	if type(s.fps) == "number" then
		App.target_fps = s.fps
	end
	if type(s.render_scale) == "number" then
		Graphics.render_scale = s.render_scale
	end
	if type(s.borderless) == "boolean" then
		if s.borderless then
			Screen.fullscreen = true
		elseif type(s.width) == "number" and type(s.height) == "number" then
			Screen.set_resolution(s.width, s.height, false)
		else
			Screen.fullscreen = false
		end
	end
end

-- Everything as it is now, kept for the next game.
function PauseMenu:save()
	local r = Screen.resolution
	local want = self._window_size
	Save.set(SAVE_KEY, {
		volume = Audio.volume,
		music = self._music,
		shake = self._shake,
		borderless = Screen.fullscreen,
		width = if want then want[1] else r.width,
		height = if want then want[2] else r.height,
		vsync = Graphics.vsync,
		fps = App.target_fps,
		render_scale = Graphics.render_scale,
	})
	Save.write()
end

function PauseMenu:apply_shake()
	local rig: any = Scene.find_object("CameraRig")
	if rig then
		rig.shake_enabled = self._shake
	end
end

-- A text in the menu's fonts.
function PauseMenu:text(parent: any, props: { [string]: any }): any
	props.font = props.font or self._semibold
	props.vertical_align = props.vertical_align or "Middle"
	props.align = props.align or "Left"
	return UI.text(parent, props)
end

-- A button drawn as `color` at `alpha`, brighter under the pointer, darker pressed; its own
-- label left empty (the menu writes its texts itself).
local function button(parent: any, props: { [string]: any }, color: vector, alpha: number, radius: number): any
	props.text = ""
	props.normal_color = WHITE
	props.hover_color = WHITE
	props.pressed_color = vector.create(0.8, 0.8, 0.8)
	props.disabled_color = WHITE
	local b = UI.button(parent, props)
	local img: any = b:get_component("UI Image")
	img.color = color
	img.alpha = alpha
	img.corner_radius = radius
	return b
end

function PauseMenu:build()
	local accent: vector = self.accent
	local warning: vector = self.warning
	local canvas = UI.canvas({ name = "Pause Menu", sort_order = self.sort_order })
	local root = UI.element(canvas, { name = "Menu", anchor = "stretch" })
	self._root = root
	self._group = root:add_component("UI Group")

	-- The game behind, darkened and blurred; it takes the clicks.
	UI.image(root, {
		name = "Shade",
		anchor = "stretch",
		color = vector.create(0.01, 0.005, 0.03),
		alpha = 0.55,
		raycast_target = true,
		effects = { background_blur = "Blur", blur_radius = 16, backdrop_saturation = 0.8 },
	})

	local panel = UI.image(root, {
		name = "Panel",
		anchor = "center",
		size = v2(W, H),
		color = INK,
		alpha = 0.9,
		corner_radius = 4,
		raycast_target = true,
		effects = {
			shadow = true,
			shadow_color = vector.create(0, 0, 0),
			shadow_alpha = 0.55,
			shadow_offset = v2(0, 22),
			shadow_softness = 70,
			outline = true,
			outline_color = accent,
			outline_alpha = 0.45,
			outline_width = 1.5,
			outline_position = "Inside",
			glow = true,
			glow_color = accent,
			glow_alpha = 0.15,
			glow_size = 24,
		},
	})
	self._panel = panel
	-- A tab of the accent on the top edge, as the results' panel has.
	UI.image(panel, { name = "Tab", anchor = "top_left", position = v2(PAD, -3), size = v2(180, 6), color = warning,
		effects = { shadow = false, glow = true, glow_color = warning, glow_alpha = 0.8, glow_size = 10 } })

	-- The header: PAUSED over SETTINGS; QUIT GAME on the right.
	self:text(panel, {
		name = "Paused",
		anchor = "top_left",
		position = v2(PAD, 44),
		size = v2(400, 26),
		text = "PAUSED",
		font_size = 22,
		character_spacing = 46,
		color = warning,
	})
	self:text(panel, {
		name = "Title",
		anchor = "top_left",
		position = v2(PAD - 2, 72),
		size = v2(600, 58),
		text = "SETTINGS",
		font = self._bold,
		font_size = 52,
		character_spacing = 4,
		color = WHITE,
	})
	local quit = button(panel, {
		name = "Quit",
		anchor = "top_right",
		pivot = v2(1, 0),
		position = v2(-PAD, 60),
		size = v2(270, 56),
		on_click = function()
			self:quit()
		end,
	}, INK, 1, 3)
	local qfx = quit:add_component("UI Effects")
	if qfx then
		qfx.shadow = false
		qfx.outline = true
		qfx.outline_color = warning
		qfx.outline_width = 2
		qfx.outline_position = "Inside"
	end
	self._quit = quit
	self._quit_text = self:text(quit, {
		name = "Text",
		anchor = "stretch",
		text = "QUIT GAME",
		font = self._bold,
		font_size = 22,
		character_spacing = 10,
		align = "Center",
		color = warning,
	})
	UI.image(panel, { name = "Rule", anchor = "stretch_top", pivot = v2(0.5, 0), position = v2(0, 152), size = v2(-2 * PAD, 2), color = WHITE, alpha = 0.12 })

	-- The rows.
	local y = 168
	local function section(name: string)
		self:text(panel, {
			name = name,
			anchor = "top_left",
			position = v2(PAD, y + 8),
			size = v2(400, SECTION_H - 8),
			text = name,
			font_size = 20,
			character_spacing = 40,
			color = accent,
			alpha = 0.75,
		})
		y += SECTION_H
	end
	local function row(name: string): Row
		local r: Row = {
			name = name,
			entity = nil,
			value_text = nil,
			label = nil,
			options = {},
			index = 1,
			apply = nil,
			pips = {},
			left = nil,
			right = nil,
			slider = nil,
			enabled = true,
			bar = nil,
		}
		local e = button(panel, {
			name = name,
			anchor = "stretch_top",
			pivot = v2(0.5, 0),
			position = v2(0, y),
			size = v2(-2 * PAD + 28, ROW_H),
			on_click = function()
				self:step(r, 1, true)
			end,
		}, WHITE, 0, 3)
		-- Faint, brighter under the pointer and focused.
		e:get_component("UI Button").normal_alpha = 0
		e:get_component("UI Button").hover_alpha = 0.06
		e:get_component("UI Button").pressed_alpha = 0.1
		e:get_component("UI Image").alpha = 1
		r.entity = e
		r.bar = UI.image(e, {
			name = "Focus",
			anchor = "left",
			pivot = v2(0, 0.5),
			position = v2(0, 0),
			size = v2(4, ROW_H - 16),
			color = accent,
			effects = { shadow = false, glow = true, glow_color = accent, glow_alpha = 0.8, glow_size = 8 },
		})
		r.bar.active = false
		r.label = self:text(e, {
			name = "Label",
			anchor = "left",
			pivot = v2(0, 0.5),
			position = v2(16, 0),
			size = v2(460, ROW_H),
			text = name,
			font_size = 25,
			character_spacing = 8,
			color = WHITE,
			alpha = 0.78,
		})
		y += ROW_H
		table.insert(self._rows, r)
		return r
	end
	-- An arrow either side of a row's value, a chevron in a square button.
	local function arrow(r: Row, control: any, dir: number): any
		local a = button(control, {
			name = if dir < 0 then "Previous" else "Next",
			anchor = if dir < 0 then "left" else "right",
			pivot = v2(if dir < 0 then 0 else 1, 0.5),
			size = v2(40, 40),
			on_click = function()
				self:step(r, dir)
			end,
		}, WHITE, 1, 3)
		a:get_component("UI Button").normal_alpha = 0
		a:get_component("UI Button").hover_alpha = 0.12
		a:get_component("UI Button").pressed_alpha = 0.2
		local x0, x1 = if dir < 0 then 23 else 17, if dir < 0 then 15 else 25
		UI.line(a, {
			name = "Chevron",
			anchor = "stretch",
			space = "Pixels",
			points = { v2(x0, 12), v2(x1, 20), v2(x0, 28) },
			width = 3,
			color = accent,
			alpha = 0.9,
		})
		self._arrows[a.id] = r
		return a
	end
	-- A row choosing among `options`; `apply(value)` when one is chosen.
	local function choice(name: string, options: { Option }, index: number, apply: (any) -> ()): Row
		local r = row(name)
		r.options = options
		r.index = index
		r.apply = apply
		local control = UI.element(r.entity, {
			name = "Control",
			anchor = "right",
			pivot = v2(1, 0.5),
			position = v2(-8, 0),
			size = v2(CONTROL_W, ROW_H),
		})
		r.left = arrow(r, control, -1)
		r.right = arrow(r, control, 1)
		r.value_text = self:text(control, {
			name = "Value",
			anchor = "stretch",
			position = v2(0, -3),
			size = v2(-96, 0),
			text = "",
			font_size = 25,
			character_spacing = 6,
			align = "Center",
			color = WHITE,
		})
		-- A pip for each option (when there are few), the chosen one lit.
		if #options <= 6 then
			local pip_w, gap = 22, 6
			local span = #options * pip_w + (#options - 1) * gap
			for i = 1, #options do
				table.insert(r.pips, UI.image(control, {
					name = `Pip {i}`,
					anchor = "bottom",
					pivot = v2(0, 1),
					position = v2(-span / 2 + (i - 1) * (pip_w + gap), -4),
					size = v2(pip_w, 3),
					color = accent,
					alpha = 0.2,
				}))
			end
		end
		self:show(r)
		return r
	end

	section("AUDIO")
	do
		local r = row("MASTER VOLUME")
		local control = UI.element(r.entity, {
			name = "Control",
			anchor = "right",
			pivot = v2(1, 0.5),
			position = v2(-8, 0),
			size = v2(CONTROL_W, ROW_H),
		})
		r.slider = UI.slider(control, {
			name = "Volume",
			anchor = "left",
			pivot = v2(0, 0.5),
			position = v2(10, 0),
			size = v2(CONTROL_W - 104, 28),
			min = 0,
			max = 100,
			whole_numbers = true,
			value = math.round(Audio.volume * 100),
			track_color = WHITE,
			track_alpha = 0.16,
			fill_color = accent,
			handle_color = WHITE,
			on_value_changed = function(v: number)
				self:set_volume(v / 100)
			end,
		})
		r.value_text = self:text(control, {
			name = "Value",
			anchor = "right",
			pivot = v2(1, 0.5),
			position = v2(-12, -2),
			size = v2(80, ROW_H),
			text = "",
			font_size = 25,
			align = "Right",
			color = WHITE,
		})
		self._volume = r
		self:set_volume(Audio.volume)
	end
	local levels = {
		{ text = "OFF", value = 0 },
		{ text = "25%", value = 0.25 },
		{ text = "50%", value = 0.5 },
		{ text = "75%", value = 0.75 },
		{ text = "100%", value = 1 },
	}
	choice("MUSIC", levels, nearest(levels, self._music), function(v)
		self._music = v
		Audio.set_bus_volume("music", v, 0.2)
	end)

	section("GAMEPLAY")
	choice("SCREEN SHAKE", on_off(), if self._shake then 2 else 1, function(v)
		self._shake = v
		self:apply_shake()
	end)

	section("DISPLAY")
	self._mode = choice("DISPLAY MODE", {
		{ text = "BORDERLESS", value = true },
		{ text = "WINDOWED", value = false },
	}, if Screen.fullscreen then 1 else 2, function()
		self:display_later()
	end)
	local sizes = resolutions()
	local now = Screen.resolution
	local saved: any = self._saved
	local want = if saved and type(saved.width) == "number" then { saved.width, saved.height } else { now.width, now.height }
	local at = 1
	for i, o in sizes do
		if o.value[1] == want[1] and o.value[2] == want[2] then
			at = i
		end
	end
	self._size = choice("RESOLUTION", sizes, at, function()
		self:display_later()
	end)
	self._window_size = sizes[at].value
	choice("VSYNC", on_off(), if Graphics.vsync then 2 else 1, function(v)
		Graphics.vsync = v
	end)
	local fps = {
		{ text = "UNLIMITED", value = 0 },
		{ text = "30", value = 30 },
		{ text = "60", value = 60 },
		{ text = "120", value = 120 },
		{ text = "144", value = 144 },
		{ text = "240", value = 240 },
	}
	choice("FRAME RATE LIMIT", fps, nearest(fps, App.target_fps), function(v)
		App.target_fps = v
	end)
	local scales = {
		{ text = "50%", value = 0.5 },
		{ text = "67%", value = 0.67 },
		{ text = "75%", value = 0.75 },
		{ text = "85%", value = 0.85 },
		{ text = "100%", value = 1 },
	}
	choice("RENDER RESOLUTION", scales, nearest(scales, Graphics.render_scale), function(v)
		Graphics.render_scale = v
	end)

	-- The footer: how to use it on the left, RESUME on the right.
	UI.image(panel, { name = "Rule", anchor = "stretch_bottom", pivot = v2(0.5, 1), position = v2(0, -98), size = v2(-2 * PAD, 2), color = WHITE, alpha = 0.12 })
	self._hint = self:text(panel, {
		name = "Hint",
		anchor = "bottom_left",
		pivot = v2(0, 1),
		position = v2(PAD, -30),
		size = v2(640, 56),
		text = "",
		font = guid(self.body_font),
		font_size = 21,
		character_spacing = 8,
		color = WHITE,
		alpha = 0.55,
	})
	local resume = button(panel, {
		name = "Resume",
		anchor = "bottom_right",
		pivot = v2(1, 1),
		position = v2(-PAD, -30),
		size = v2(250, 56),
		on_click = function()
			self:close()
		end,
	}, accent, 1, 3)
	local rfx = resume:add_component("UI Effects")
	if rfx then
		rfx.shadow = false
		rfx.glow = true
		rfx.glow_color = accent
		rfx.glow_alpha = 0.5
		rfx.glow_size = 14
	end
	self._resume = resume
	self:text(resume, {
		name = "Text",
		anchor = "stretch",
		text = "RESUME",
		font = self._bold,
		font_size = 24,
		character_spacing = 10,
		align = "Center",
		color = INK,
	})
end

-- A row's value as chosen: its text, its pips, its arrows (none past the ends).
function PauseMenu:show(r: Row)
	local o = r.options[r.index]
	if not o then
		return
	end
	local t = r.value_text:get_component("UI Text")
	t.text = if r.enabled then o.text else "NATIVE"
	t.alpha = if r.enabled then 1 else 0.4
	r.label:get_component("UI Text").alpha = if r.enabled then 0.78 else 0.35
	for i, p in r.pips do
		p.active = r.enabled
		p:get_component("UI Image").alpha = if i == r.index then 1 else 0.2
	end
	r.left.active = r.enabled and r.index > 1
	r.right.active = r.enabled and r.index < #r.options
end

-- Moves a row's setting `dir` options along (the volume by 5), and uses it; `round`: past
-- the last option back to the first (a click on the row).
function PauseMenu:step(r: Row, dir: number, round: boolean?)
	if r == self._volume then
		self:set_volume(Audio.volume + 0.05 * dir)
		return
	end
	if not r.enabled or #r.options == 0 then
		return
	end
	local i = r.index + dir
	-- A click on the row goes round; arrows and keys stop at the ends.
	if round and i > #r.options then
		i = 1
	end
	i = math.clamp(i, 1, #r.options)
	if i == r.index then
		return
	end
	r.index = i
	self:show(r)
	if r.apply then
		r.apply(r.options[i].value)
	end
	self._dirty = true
	self:tick(if dir > 0 then 1320 else 1180)
end

-- A soft click (an interface sound: heard while the game is paused).
function PauseMenu:tick(pitch: number)
	if self.click then
		Audio.play_clip(self.click, 0.3, 1, { pitch = pitch, hold = 0.025 })
	end
end

function PauseMenu:set_volume(v: number)
	v = clamp01(math.round(v * 100) / 100)
	Audio.volume = v
	local r: Row = self._volume
	local s = r.slider:get_component("UI Slider")
	local pct = math.round(v * 100)
	if s.value ~= pct then
		s.value = pct
	end
	r.value_text:get_component("UI Text").text = `{pct}`
	self._dirty = true
end

-- The window's mode and size, half a second after they last changed.
function PauseMenu:display_later()
	local borderless = self._mode.options[self._mode.index].value
	self._size.enabled = not borderless
	self:show(self._size)
	self._window_size = self._size.options[self._size.index].value
	self._display_at = Time.unscaled_time + 0.5
end

function PauseMenu:apply_display()
	self._display_at = nil
	local borderless = self._mode.options[self._mode.index].value
	if borderless then
		Screen.fullscreen = true
	else
		local s = self._window_size
		Screen.set_resolution(s[1], s[2], false)
	end
end

function PauseMenu:open()
	self._open = true
	self._opened_at = Time.unscaled_time
	self._scale = if Time.time_scale > 0 then Time.time_scale else 1
	Time.time_scale = 0
	Input.rumble(0, 0)
	self._quit_armed = nil
	self._quit_text:get_component("UI Text").text = "QUIT GAME"
	-- As things are now (the window may have been resized by hand).
	local borderless = Screen.fullscreen
	self._mode.index = if borderless then 1 else 2
	self._size.enabled = not borderless
	self:show(self._mode)
	self:show(self._size)
	self:set_volume(Audio.volume)
	self._dirty = false
	self._root.active = true
	self._group.alpha = 0
	self._previous_focus = UI.focused
	UI.focus(self._rows[1].entity)
	self._focus_id = self._rows[1].entity.id
	self:tick(900)
end

function PauseMenu:close()
	self._open = false
	self._closed_at = Time.unscaled_time
	self._root.active = false
	-- Back to what had the focus (the results' PLAY AGAIN), if anything.
	local prev: any = self._previous_focus
	UI.focus(if prev and prev.exists then prev else nil)
	Time.time_scale = self._scale
	if self._display_at then
		self:apply_display()
	end
	if self._dirty then
		self:save()
	end
	self:tick(700)
end

-- Whether it closed a moment ago (the key that closed it shouldn't also start a run).
function PauseMenu:just_closed(): boolean
	return self._closed_at ~= nil and Time.unscaled_time - self._closed_at < 0.25
end

function PauseMenu:quit()
	local now = Time.unscaled_time
	if self._quit_armed and now < self._quit_armed then
		if self._dirty then
			self:save()
		end
		App.quit()
		return
	end
	self._quit_armed = now + 3
	self._quit_text:get_component("UI Text").text = "PRESS AGAIN"
end

-- A stick held one way: once at first, then again and again after a moment.
function PauseMenu:flick(s: any, v: number, now: number): number
	local d = if v > 0.6 then 1 elseif v < -0.6 then -1 else 0
	if d == 0 then
		s.dir = 0
		return 0
	end
	if d ~= s.dir then
		s.dir = d
		s.next = now + 0.4
		return d
	end
	if now >= s.next then
		s.next = now + 0.11
		return d
	end
	return 0
end

-- The rows and buttons in order, top to bottom, for moving up and down without the arrows.
function PauseMenu:order(): { any }
	local out = { self._quit }
	for _, r in self._rows do
		table.insert(out, r.entity)
	end
	table.insert(out, self._resume)
	return out
end

function PauseMenu:navigate(now: number)
	local focused = UI.focused
	local was: number? = self._focus_id
	local row: Row? = nil
	for _, r in self._rows do
		if r.entity.id == was then
			row = r
		end
	end
	-- Left and right change the row the focus was on (the interface may have moved the
	-- focus off it that way: it's put back).
	local lr = 0
	if Input.key_pressed("left") or Input.key_pressed("a") or Input.gamepad_button_pressed("dpad_left") then
		lr = -1
	elseif Input.key_pressed("right") or Input.key_pressed("d") or Input.gamepad_button_pressed("dpad_right") then
		lr = 1
	end
	lr = if lr ~= 0 then lr else self:flick(self._stick.x, Input.gamepad_axis("left_x"), now)
	local ud = 0
	if Input.key_pressed("w") then
		ud = -1
	elseif Input.key_pressed("s") then
		ud = 1
	end
	ud = if ud ~= 0 then ud else -self:flick(self._stick.y, Input.gamepad_axis("left_y"), now)
	if lr ~= 0 and row and not (focused and row.slider and focused.id == row.slider.id) then
		self:step(row, lr)
		UI.focus(row.entity)
		focused = row.entity
	elseif ud ~= 0 then
		local order = self:order()
		local at = 0
		for i, e in order do
			if focused and e.id == focused.id then
				at = i
			end
		end
		local to = order[math.clamp(if at == 0 then 2 else at + ud, 1, #order)]
		UI.focus(to)
		focused = to
	elseif focused and self._arrows[focused.id] then
		-- Moved onto an arrow with the keys: its row is what's focused.
		local nav = Input.key_pressed("up") or Input.key_pressed("down") or Input.key_pressed("left") or Input.key_pressed("right")
			or Input.gamepad_button_pressed("dpad_up") or Input.gamepad_button_pressed("dpad_down")
		if nav then
			focused = self._arrows[focused.id].entity
			UI.focus(focused)
		end
	end
	self._focus_id = if focused then focused.id else nil
	-- The focused row lit: its label, a bar at its left, a soft background.
	for _, r in self._rows do
		local lit = focused ~= nil and (focused.id == r.entity.id or (r.slider and focused.id == r.slider.id))
		if lit ~= r.bar.active then
			r.bar.active = lit
			r.entity:get_component("UI Button").normal_alpha = if lit then 0.06 else 0
		end
		r.label:get_component("UI Text").alpha = if not r.enabled then 0.35 elseif lit then 1 else 0.78
	end
end

function PauseMenu:update(_dt: number)
	local now = Time.unscaled_time
	local toggle = Input.key_pressed("escape") or Input.gamepad_button_pressed("start")
	if self._open then
		if toggle or Input.gamepad_button_pressed("east") then
			self:close()
			return
		end
		self:navigate(now)
		-- Fading in, rising a little.
		local f = clamp01((now - self._opened_at) / 0.2)
		local e = 1 - (1 - f) ^ 3
		self._group.alpha = e
		self._panel:get_component("UI Rect").position = v2(0, 26 * (1 - e))
		-- How to use it, as the player plays.
		local scheme = Input.scheme()
		if scheme ~= self._scheme then
			self._scheme = scheme
			self._hint:get_component("UI Text").text = if scheme == "Gamepad"
				then "D-PAD  MOVE     ◀ ▶  CHANGE     B  BACK"
				else "↑ ↓  MOVE     ← →  CHANGE     ESC  BACK"
		end
		if self._quit_armed and now >= self._quit_armed then
			self._quit_armed = nil
			self._quit_text:get_component("UI Text").text = "QUIT GAME"
		end
	elseif toggle then
		self:open()
	end
	if self._display_at and now >= self._display_at then
		self:apply_display()
	end
end

return PauseMenu
