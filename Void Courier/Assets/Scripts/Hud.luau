--!strict
-- Everything drawn over the game: the title, the run's HUD (score, multiplier, shield,
-- boost, dash, speed), the floating call-outs, the hit flash and the results after a run.
-- Made from code when the game starts; the Game script drives it.
local Hud = GameScript()

Hud.display_font = Font()
Hud.label_font = Font()
Hud.body_font = Font()

local CYAN = vector.create(0.3, 0.95, 1)
local MAGENTA = vector.create(1, 0.25, 0.8)
local GOLD = vector.create(1, 0.78, 0.25)
local WHITE = vector.create(1, 1, 1)
local INK = vector.create(0.02, 0.02, 0.05)
local RED = vector.create(1, 0.2, 0.3)

local function v2(x: number, y: number): vector
	return vector.create(x, y, 0)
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

-- A score as a readout whose digits don't jump about as they change.
local function digits(n: number): string
	return `<mspace=0.72em>{math.max(0, math.floor(n))}</mspace>`
end

type Popup = { e: Entity, text: any, born: number, life: number, rise: number, x: number, y: number }

function Hud:init()
	self._display = guid(self.display_font)
	self._label = guid(self.label_font)
	self._body = guid(self.body_font)
	self._popups = {} :: { Popup }
	self._t = 0.0
	self._state = "title"
	self._flash = 0.0
	self._flash_color = RED
	self._shown_score = 0.0
	self._target_score = 0.0
	self._over_at = 0.0
	self._group_alpha = { title = 1.0, run = 0.0, over = 0.0 }
	self:build()
	self:show("title")
end

function Hud:text(parent: Entity, props: { [string]: any }): Entity
	props.font = props.font or self._label
	props.vertical_align = props.vertical_align or "Middle"
	props.align = props.align or "Left"
	return UI.text(parent, props)
end

-- A thin bracket in a corner: two strokes meeting.
local function bracket(parent: Entity, anchor: string, flip_x: boolean, flip_y: boolean, size: number, color: vector, alpha: number)
	local sx, sy = if flip_x then -1 else 1, if flip_y then -1 else 1
	local box = UI.element(parent, { anchor = anchor, size = v2(size, size), pivot = v2(if flip_x then 1 else 0, if flip_y then 1 else 0) })
	local ox, oy = if flip_x then size else 0, if flip_y then size else 0
	UI.line(box, {
		anchor = "stretch",
		space = "Pixels",
		points = { v2(ox, oy + sy * size), v2(ox, oy), v2(ox + sx * size, oy) },
		width = 2,
		color = color,
		alpha = alpha,
	})
	return box
end

function Hud:build()
	local canvas = UI.canvas({ name = "HUD", sort_order = 10 })
	self._canvas = canvas

	-- The hit flash, under everything else of the HUD's.
	self._flash_img = UI.image(canvas, { name = "Flash", anchor = "stretch", color = RED, alpha = 0, raycast_target = false })

	-- The frame: brackets in the corners, always.
	local frame = UI.element(canvas, { name = "Frame", anchor = "stretch", size = v2(-56, -56) })
	bracket(frame, "top_left", false, false, 46, CYAN, 0.45)
	bracket(frame, "top_right", true, false, 46, CYAN, 0.45)
	bracket(frame, "bottom_left", false, true, 46, CYAN, 0.45)
	bracket(frame, "bottom_right", true, true, 46, CYAN, 0.45)

	self:build_title(canvas)
	self:build_run(canvas)
	self:build_over(canvas)
	self._popup_root = UI.element(canvas, { name = "Popups", anchor = "stretch" })
end

function Hud:group(canvas: Entity, name: string): (Entity, any)
	local root = UI.element(canvas, { name = name, anchor = "stretch" })
	local g = root:add_component("UI Group")
	return root, g
end

-- ---------------------------------------------------------------- the title

function Hud:build_title(canvas: Entity)
	local root, g = self:group(canvas, "Title")
	self._title, self._title_group = root, g
	g.blocks_pointer = false

	local block = UI.element(root, { name = "Block", anchor = "left", pivot = v2(0, 0.5), position = v2(150, -60), size = v2(1100, 520) })
	self._title_block = block
	self:text(block, {
		name = "Kicker",
		anchor = "top_left",
		position = v2(6, 0),
		size = v2(900, 40),
		text = "BELT  COURIER  SERVICE  //  NIGHT  SHIFT",
		font_size = 24,
		character_spacing = 38,
		color = CYAN,
		alpha = 0.85,
	})
	local logo = self:text(block, {
		name = "Logo",
		anchor = "top_left",
		position = v2(0, 44),
		size = v2(1200, 300),
		text = "VOID\nCOURIER",
		font = self._display,
		font_size = 148,
		line_spacing = -18,
		character_spacing = 4,
		align = "Left",
		color = WHITE,
		effects = {
			shadow = false,
			glow = true,
			glow_color = MAGENTA,
			glow_alpha = 0.55,
			glow_size = 26,
			gradient = true,
			gradient_colors = Maths.gradient({ { 0, CYAN, 1 } :: { any }, { 0.55, WHITE, 1 }, { 1, MAGENTA, 1 } }),
			gradient_angle = 0,
		},
	})
	self._logo = logo
	UI.image(block, { name = "Rule", anchor = "top_left", position = v2(6, 356), size = v2(560, 3), color = MAGENTA, alpha = 0.9, raycast_target = false,
		effects = { shadow = false, glow = true, glow_color = MAGENTA, glow_alpha = 0.8, glow_size = 10 } })
	UI.image(block, { name = "Rule Tip", anchor = "top_left", position = v2(578, 356), size = v2(40, 3), color = CYAN, raycast_target = false })
	self:text(block, {
		name = "Tagline",
		anchor = "top_left",
		position = v2(6, 374),
		size = v2(1000, 40),
		text = "THREAD THE DEBRIS BELT.  GRAB THE CELLS.  DELIVER THE PARCELS.",
		font = self._body,
		font_size = 28,
		character_spacing = 10,
		color = WHITE,
		alpha = 0.8,
	})
	self._prompt = self:text(block, {
		name = "Prompt",
		anchor = "top_left",
		position = v2(6, 452),
		size = v2(1000, 56),
		text = "PRESS  SPACE  /  (A)  TO  LAUNCH",
		font = self._display,
		font_size = 34,
		character_spacing = 8,
		color = CYAN,
		effects = { shadow = false, glow = true, glow_color = CYAN, glow_alpha = 0.6, glow_size = 8 },
	})

	-- The best run, top right.
	local best = UI.element(root, { name = "Best", anchor = "top_right", pivot = v2(1, 0), position = v2(-110, 96), size = v2(500, 110) })
	self:text(best, { name = "Label", anchor = "stretch_top", size = v2(0, 30), text = "BEST DELIVERY", font_size = 24, character_spacing = 30, align = "Right", color = MAGENTA })
	self._title_best = self:text(best, {
		name = "Value",
		anchor = "stretch_top",
		position = v2(0, 30),
		size = v2(0, 70),
		text = digits(0),
		font = self._display,
		font_size = 58,
		align = "Right",
		color = WHITE,
		effects = { shadow = false, glow = true, glow_color = MAGENTA, glow_alpha = 0.5, glow_size = 12 },
	})

	-- The controls, along the bottom.
	local controls = UI.element(root, { name = "Controls", anchor = "bottom", pivot = v2(0.5, 1), position = v2(0, -96), size = v2(1500, 64) })
	local keys = {
		{ "MOVE", "WASD  /  ARROWS  /  L-STICK" },
		{ "BOOST", "SPACE  /  A  /  RT" },
		{ "DASH", "SHIFT  /  X  /  LB" },
		{ "PAUSE", "ESC  /  START" },
	}
	for i, k in keys do
		local cell = UI.element(controls, { name = k[1], anchor = "left", pivot = v2(0, 0.5), position = v2((i - 1) * 375, 0), size = v2(360, 64) })
		UI.image(cell, { name = "Tick", anchor = "left", pivot = v2(0, 0.5), size = v2(3, 46), color = CYAN, alpha = 0.8, raycast_target = false })
		self:text(cell, { name = "Action", anchor = "top_left", position = v2(16, 2), size = v2(340, 28), text = k[1], font_size = 22, character_spacing = 30, color = CYAN })
		self:text(cell, { name = "Keys", anchor = "top_left", position = v2(16, 30), size = v2(340, 30), text = k[2], font = self._body, font_size = 22, character_spacing = 6, color = WHITE, alpha = 0.75 })
	end
end

-- ---------------------------------------------------------------- the run's HUD

function Hud:build_run(canvas: Entity)
	local root, g = self:group(canvas, "Run")
	self._run, self._run_group = root, g
	g.blocks_pointer = false

	-- Score, top left.
	local score = UI.element(root, { name = "Score", anchor = "top_left", position = v2(92, 70), size = v2(560, 150) })
	self:text(score, { name = "Label", anchor = "top_left", size = v2(300, 28), text = "SCORE", font_size = 24, character_spacing = 40, color = CYAN, alpha = 0.9 })
	self._score = self:text(score, {
		name = "Value",
		anchor = "top_left",
		position = v2(-4, 26),
		size = v2(560, 78),
		text = digits(0),
		font = self._display,
		font_size = 66,
		color = WHITE,
		effects = { shadow = false, glow = true, glow_color = CYAN, glow_alpha = 0.55, glow_size = 14 },
	})
	self._best = self:text(score, { name = "Best", anchor = "top_left", position = v2(0, 108), size = v2(500, 30), text = "BEST 0", font = self._body, font_size = 24, character_spacing = 12, color = WHITE, alpha = 0.55 })

	-- Multiplier, top right: xN and the time left to keep it.
	local mult = UI.element(root, { name = "Multiplier", anchor = "top_right", pivot = v2(1, 0), position = v2(-92, 70), size = v2(360, 150) })
	self:text(mult, { name = "Label", anchor = "stretch_top", size = v2(0, 28), text = "MULTIPLIER", font_size = 24, character_spacing = 40, align = "Right", color = MAGENTA, alpha = 0.95 })
	self._combo = self:text(mult, {
		name = "Value",
		anchor = "stretch_top",
		position = v2(0, 26),
		size = v2(0, 78),
		text = "x1",
		font = self._display,
		font_size = 66,
		align = "Right",
		color = WHITE,
		effects = { shadow = false, glow = true, glow_color = MAGENTA, glow_alpha = 0.6, glow_size = 14 },
	})
	UI.image(mult, { name = "Track", anchor = "top_right", pivot = v2(1, 0), position = v2(0, 114), size = v2(240, 6), color = WHITE, alpha = 0.12, raycast_target = false })
	self._combo_bar = UI.image(mult, {
		name = "Timer",
		anchor = "top_right",
		pivot = v2(1, 0),
		position = v2(0, 114),
		size = v2(240, 6),
		color = MAGENTA,
		raycast_target = false,
		image_type = "Filled",
		fill_method = "Horizontal",
		fill_origin = "Right",
		fill_amount = 0,
		effects = { shadow = false, glow = true, glow_color = MAGENTA, glow_alpha = 0.7, glow_size = 8 },
	})

	-- Shield, bottom left: three cells.
	local shield = UI.element(root, { name = "Shield", anchor = "bottom_left", pivot = v2(0, 1), position = v2(92, -76), size = v2(400, 90) })
	self:text(shield, { name = "Label", anchor = "top_left", size = v2(300, 28), text = "SHIELD", font_size = 24, character_spacing = 40, color = CYAN })
	self._pips = {} :: { Entity }
	for i = 1, 3 do
		local pip = UI.image(shield, {
			name = `Cell {i}`,
			anchor = "top_left",
			position = v2((i - 1) * 92, 40),
			size = v2(80, 22),
			color = CYAN,
			corner_radius = 3,
			raycast_target = false,
			effects = { shadow = false, glow = true, glow_color = CYAN, glow_alpha = 0.7, glow_size = 10 },
		})
		table.insert(self._pips, pip)
	end

	-- Boost, bottom middle: the energy bar and the speed over it.
	local boost = UI.element(root, { name = "Boost", anchor = "bottom", pivot = v2(0.5, 1), position = v2(0, -70), size = v2(640, 110) })
	self._speed = self:text(boost, {
		name = "Speed",
		anchor = "stretch_top",
		size = v2(0, 52),
		text = "0",
		font = self._display,
		font_size = 44,
		align = "Center",
		color = WHITE,
		effects = { shadow = false, glow = true, glow_color = CYAN, glow_alpha = 0.4, glow_size = 8 },
	})
	self:text(boost, { name = "Label", anchor = "top_left", position = v2(0, 56), size = v2(300, 26), text = "BOOST", font_size = 22, character_spacing = 40, color = CYAN })
	self._energy_label = self:text(boost, { name = "Percent", anchor = "top_right", pivot = v2(1, 0), position = v2(0, 56), size = v2(300, 26), text = "100%", font = self._body, font_size = 22, character_spacing = 10, align = "Right", color = WHITE, alpha = 0.7 })
	UI.image(boost, { name = "Track", anchor = "top_left", position = v2(0, 88), size = v2(640, 12), color = WHITE, alpha = 0.1, raycast_target = false })
	self._energy = UI.image(boost, {
		name = "Energy",
		anchor = "top_left",
		position = v2(0, 88),
		size = v2(640, 12),
		color = CYAN,
		raycast_target = false,
		image_type = "Filled",
		fill_method = "Horizontal",
		fill_origin = "Left",
		fill_amount = 1,
		effects = { shadow = false, glow = true, glow_color = CYAN, glow_alpha = 0.7, glow_size = 10 },
	})

	-- Dash, bottom right.
	local dash = UI.element(root, { name = "Dash", anchor = "bottom_right", pivot = v2(1, 1), position = v2(-92, -76), size = v2(300, 90) })
	self:text(dash, { name = "Label", anchor = "stretch_top", size = v2(0, 28), text = "DASH", font_size = 24, character_spacing = 40, align = "Right", color = CYAN })
	UI.image(dash, { name = "Track", anchor = "top_right", pivot = v2(1, 0), position = v2(0, 40), size = v2(200, 22), color = WHITE, alpha = 0.1, corner_radius = 3, raycast_target = false })
	self._dash = UI.image(dash, {
		name = "Charge",
		anchor = "top_right",
		pivot = v2(1, 0),
		position = v2(0, 40),
		size = v2(200, 22),
		color = CYAN,
		corner_radius = 3,
		raycast_target = false,
		image_type = "Filled",
		fill_method = "Horizontal",
		fill_origin = "Left",
		fill_amount = 1,
		effects = { shadow = false, glow = true, glow_color = CYAN, glow_alpha = 0.6, glow_size = 8 },
	})
	self._dash_text = self:text(dash, { name = "State", anchor = "top_right", pivot = v2(1, 0), position = v2(-8, 40), size = v2(184, 22), text = "READY", font = self._label, font_size = 18, character_spacing = 30, align = "Center", color = INK })

	-- The distance, top middle.
	self._distance = self:text(root, {
		name = "Distance",
		anchor = "top",
		pivot = v2(0.5, 0),
		position = v2(0, 70),
		size = v2(600, 40),
		text = "0.00 KM",
		font = self._body,
		font_size = 28,
		character_spacing = 20,
		align = "Center",
		color = WHITE,
		alpha = 0.6,
	})

	-- The countdown and the big call-outs, in the middle.
	self._center = self:text(root, {
		name = "Center",
		anchor = "center",
		position = v2(0, -170),
		size = v2(1400, 140),
		text = "",
		font = self._display,
		font_size = 96,
		align = "Center",
		color = WHITE,
		effects = { shadow = false, glow = true, glow_color = CYAN, glow_alpha = 0.7, glow_size = 20 },
	})
end

-- ---------------------------------------------------------------- the results

function Hud:build_over(canvas: Entity)
	local root, g = self:group(canvas, "Results")
	self._over, self._over_group = root, g

	UI.image(root, {
		name = "Shade",
		anchor = "stretch",
		color = INK,
		alpha = 0.45,
		raycast_target = false,
		effects = { shadow = false, background_blur = "Blur", blur_radius = 6, backdrop_saturation = 1.2, tint_color = INK, tint_alpha = 0.3 },
	})
	local panel = UI.image(root, {
		name = "Panel",
		anchor = "center",
		size = v2(980, 700),
		color = INK,
		alpha = 0.82,
		corner_radius = 4,
		raycast_target = true,
		effects = {
			shadow = true,
			shadow_color = vector.create(0, 0, 0),
			shadow_alpha = 0.6,
			shadow_offset = v2(0, 20),
			shadow_softness = 60,
			outline = true,
			outline_color = CYAN,
			outline_alpha = 0.5,
			outline_width = 1.5,
			outline_position = "Inside",
			glow = true,
			glow_color = CYAN,
			glow_alpha = 0.18,
			glow_size = 24,
		},
	})
	self._panel = panel
	-- A magenta tab on top.
	UI.image(panel, { name = "Tab", anchor = "top_left", position = v2(56, -3), size = v2(180, 6), color = MAGENTA, raycast_target = false,
		effects = { shadow = false, glow = true, glow_color = MAGENTA, glow_alpha = 0.8, glow_size = 10 } })
	self._over_kicker = self:text(panel, { name = "Kicker", anchor = "top_left", position = v2(56, 36), size = v2(800, 30), text = "SIGNAL LOST", font_size = 26, character_spacing = 46, color = MAGENTA })
	self:text(panel, { name = "Title", anchor = "top_left", position = v2(52, 66), size = v2(880, 80), text = "DELIVERY FAILED", font = self._display, font_size = 64, color = WHITE })

	self:text(panel, { name = "Score Label", anchor = "top_left", position = v2(56, 170), size = v2(400, 28), text = "FINAL SCORE", font_size = 24, character_spacing = 40, color = CYAN })
	self._over_score = self:text(panel, {
		name = "Score",
		anchor = "top_left",
		position = v2(50, 196),
		size = v2(700, 110),
		text = digits(0),
		font = self._display,
		font_size = 96,
		color = WHITE,
		effects = { shadow = false, glow = true, glow_color = CYAN, glow_alpha = 0.55, glow_size = 18 },
	})
	self._record = UI.image(panel, {
		name = "Record",
		anchor = "top_right",
		pivot = v2(1, 0),
		position = v2(-56, 222),
		size = v2(220, 50),
		color = GOLD,
		corner_radius = 3,
		raycast_target = false,
		effects = { shadow = false, glow = true, glow_color = GOLD, glow_alpha = 0.7, glow_size = 16 },
	})
	self:text(self._record, { name = "Text", anchor = "stretch", text = "NEW RECORD", font_size = 24, character_spacing = 30, align = "Center", color = INK })
	self._over_best = self:text(panel, { name = "Best", anchor = "top_right", pivot = v2(1, 0), position = v2(-56, 170), size = v2(400, 28), text = "BEST 0", font = self._body, font_size = 24, character_spacing = 12, align = "Right", color = WHITE, alpha = 0.6 })

	UI.image(panel, { name = "Rule", anchor = "stretch_top", pivot = v2(0.5, 0), position = v2(0, 326), size = v2(-112, 2), color = WHITE, alpha = 0.12, raycast_target = false })
	-- Five stats in a row.
	self._stats = {} :: { Entity }
	local names = { "DISTANCE", "CELLS", "PARCELS", "CLOSE CALLS", "BEST COMBO" }
	for i, n in names do
		local cell = UI.element(panel, { name = n, anchor = "top_left", position = v2(56 + (i - 1) * 176, 348), size = v2(170, 90) })
		self:text(cell, { name = "Label", anchor = "stretch_top", size = v2(0, 26), text = n, font_size = 19, character_spacing = 16, color = CYAN, alpha = 0.85 })
		table.insert(self._stats, self:text(cell, { name = "Value", anchor = "stretch_top", position = v2(0, 28), size = v2(0, 50), text = "0", font = self._label, font_size = 44, color = WHITE }))
	end
	UI.image(panel, { name = "Rule 2", anchor = "stretch_top", pivot = v2(0.5, 0), position = v2(0, 456), size = v2(-112, 2), color = WHITE, alpha = 0.12, raycast_target = false })

	-- Buttons.
	self._again = self:button(panel, "PLAY AGAIN", v2(56, 500), v2(420, 76), CYAN, true)
	self._to_title = self:button(panel, "TITLE", v2(500, 500), v2(240, 76), WHITE, false)
	self._over_hint = self:text(panel, { name = "Hint", anchor = "top_left", position = v2(56, 608), size = v2(860, 40), text = "SPACE / ENTER / (A)  PLAY AGAIN", font = self._body, font_size = 22, character_spacing = 12, color = WHITE, alpha = 0.5 })
end

function Hud:button(parent: Entity, label: string, at: vector, size: vector, color: vector, primary: boolean): Entity
	local b = UI.button(parent, {
		name = label,
		anchor = "top_left",
		position = at,
		size = size,
		text = "",
		normal_color = WHITE,
		hover_color = vector.create(1.15, 1.15, 1.15),
		pressed_color = vector.create(0.7, 0.7, 0.7),
		disabled_color = WHITE,
		on_click = function()
			local game: any = self.entity:get_component("Game")
			if game then
				game:on_button(label)
			end
		end,
	})
	local img: any = b:get_component("UI Image")
	img.color = if primary then color else INK
	img.alpha = if primary then 1 else 0.6
	img.corner_radius = 3
	local fx = b:add_component("UI Effects")
	if fx then
		fx.shadow = false
		fx.outline = true
		fx.outline_color = color
		fx.outline_width = 2
		fx.outline_position = "Inside"
		fx.glow = primary
		fx.glow_color = color
		fx.glow_alpha = 0.5
		fx.glow_size = 14
	end
	self:text(b, {
		name = "Label",
		anchor = "stretch",
		text = label,
		font = self._display,
		font_size = 30,
		character_spacing = 10,
		align = "Center",
		color = if primary then INK else color,
	})
	return b
end

-- ---------------------------------------------------------------- driving it

function Hud:show(state: string)
	self._state = state
	self._state_at = self._t
	if state == "over" then
		self._over_at = self._t
		self._again:get_component("UI Button").interactable = false
		self._to_title:get_component("UI Button").interactable = false
		self._buttons_ready = false
	end
	if state ~= "over" then
		UI.focus(nil)
	end
end

function Hud:set_best(best: number)
	self._title_best:get_component("UI Text").text = if best > 0 then digits(best) else "<alpha=#66>---</alpha>"
	self._best:get_component("UI Text").text = `BEST {math.floor(best)}`
	self._best_value = best
end

function Hud:set_score(score: number)
	self._score:get_component("UI Text").text = digits(score)
end

function Hud:set_combo(combo: number, left: number)
	local t = self._combo:get_component("UI Text")
	local s = `x{combo}`
	if t.text ~= s then
		t.text = s
		self._combo_pop = 1
	end
	self._combo_bar:get_component("UI Image").fill_amount = math.clamp(left, 0, 1)
end

function Hud:set_shield(n: number)
	for i, p in self._pips do
		local img = p:get_component("UI Image")
		local fx = p:get_component("UI Effects")
		if i <= n then
			img.color = if n == 1 then RED else CYAN
			img.alpha = 1
			if fx then
				fx.glow = true
				fx.glow_color = if n == 1 then RED else CYAN
			end
		else
			img.color = WHITE
			img.alpha = 0.1
			if fx then
				fx.glow = false
			end
		end
	end
end

function Hud:set_energy(e: number, boosting: boolean)
	local img = self._energy:get_component("UI Image")
	img.fill_amount = math.clamp(e, 0, 1)
	img.color = if boosting then MAGENTA elseif e < 0.12 then RED else CYAN
	self._energy_label:get_component("UI Text").text = `{math.floor(e * 100 + 0.5)}%`
end

function Hud:set_speed(mps: number, boosting: boolean)
	local t = self._speed:get_component("UI Text")
	-- Arcade units: the belt's couriers count in kilometres a second.
	t.text = `{math.floor(mps * 40 + 0.5)}<size=24><alpha=#99> KM/S</alpha></size>`
	t.color = if boosting then MAGENTA else WHITE
end

function Hud:set_dash(ready: number)
	self._dash:get_component("UI Image").fill_amount = ready
	self._dash:get_component("UI Image").alpha = if ready >= 1 then 1 else 0.45
	self._dash_text:get_component("UI Text").text = if ready >= 1 then "READY" else ""
end

function Hud:set_distance(m: number)
	self._distance:get_component("UI Text").text = string.format("%.2f KM", m / 1000)
end

function Hud:center(text: string, color: vector?)
	local t = self._center:get_component("UI Text")
	t.text = text
	local fx = self._center:get_component("UI Effects")
	if fx then
		fx.glow_color = color or CYAN
	end
	self._center_at = self._t
end

-- A call-out that rises and fades: "+50 CLOSE CALL", "x4".
function Hud:popup(text: string, color: vector, size: number?, x: number?, y: number?)
	local px, py = x or 0, y or -40
	local e = self:text(self._popup_root, {
		name = "Popup",
		anchor = "center",
		position = v2(px, py),
		size = v2(900, 60),
		text = text,
		font = self._display,
		font_size = size or 38,
		align = "Center",
		color = WHITE,
		effects = { shadow = false, glow = true, glow_color = color, glow_alpha = 0.8, glow_size = 12, outline = true, outline_color = color, outline_width = 1 },
	})
	table.insert(self._popups, { e = e, text = e:get_component("UI Text"), born = self._t, life = 1.1, rise = 70, x = px, y = py })
	-- Not too many at once.
	if #self._popups > 6 then
		local old = table.remove(self._popups, 1)
		if old then
			old.e:destroy()
		end
	end
end

function Hud:flash(color: vector, strength: number)
	self._flash_color = color
	self._flash = math.max(self._flash, strength)
end

function Hud:show_results(score: number, best: number, new_best: boolean, stats: { string })
	self._target_score = score
	self._shown_score = 0
	self._over_best:get_component("UI Text").text = `BEST {math.floor(best)}`
	self._record.active = new_best
	self._over_kicker:get_component("UI Text").text = if new_best then "SIGNAL LOST  //  RECORD RUN" else "SIGNAL LOST"
	for i, s in stats do
		if self._stats[i] then
			self._stats[i]:get_component("UI Text").text = s
		end
	end
end

function Hud:update(dt: number)
	local rdt = Time.unscaled_dt
	self._t += rdt
	local t = self._t

	-- Each group fades towards whether it shows.
	local function fade(root: Entity, g: any, key: string, on: boolean)
		local a = self._group_alpha[key]
		a = Maths.move_towards(a, if on then 1 else 0, rdt * 3.5)
		self._group_alpha[key] = a
		g.alpha = a
		root.active = a > 0.001
	end
	fade(self._title, self._title_group, "title", self._state == "title")
	fade(self._run, self._run_group, "run", self._state == "run")
	fade(self._over, self._over_group, "over", self._state == "over" and t - self._over_at > 0.15)

	if self._state == "title" then
		local a = 0.6 + 0.4 * math.sin(t * 3.2)
		self._prompt:get_component("UI Text").alpha = a
		local fx = self._prompt:get_component("UI Effects")
		if fx then
			fx.glow_alpha = 0.6 * a * a
		end
		-- The block slides in a little as the title shows.
		local f = math.clamp(self._group_alpha.title, 0, 1)
		self._title_block:get_component("UI Rect").position = v2(150 - (1 - f) * 60, -60)
	end

	if self._state == "over" then
		-- The panel rises in; the score counts up.
		local f = math.clamp((t - self._over_at) / 0.35, 0, 1)
		local e = 1 - (1 - f) ^ 3
		self._panel:get_component("UI Rect").position = v2(0, 40 * (1 - e))
		if self._shown_score < self._target_score then
			local step = math.max(self._target_score * rdt / 1.1, 1)
			self._shown_score = math.min(self._target_score, self._shown_score + step)
			self._over_score:get_component("UI Text").text = digits(self._shown_score)
		end
		if not self._buttons_ready and t - self._over_at > 0.9 then
			self._buttons_ready = true
			self._again:get_component("UI Button").interactable = true
			self._to_title:get_component("UI Button").interactable = true
			UI.focus(self._again)
		end
		if self._record.active then
			self._record:get_component("UI Image").alpha = 0.75 + 0.25 * math.sin(t * 6)
		end
	end

	-- The multiplier pops when it changes.
	if self._combo_pop and self._combo_pop > 0 then
		self._combo_pop = math.max(0, self._combo_pop - rdt * 4)
		local s = 66 * (1 + self._combo_pop * 0.35)
		self._combo:get_component("UI Text").font_size = s
	end

	-- The centre text fades after a moment.
	if self._center_at then
		local age = t - self._center_at
		local tt = self._center:get_component("UI Text")
		tt.alpha = math.clamp(1.4 - age, 0, 1)
		tt.font_size = 96 * (1 + math.max(0, 0.25 - age) * 1.2)
	end

	-- Popups rise and fade.
	local i = 1
	while i <= #self._popups do
		local p = self._popups[i]
		local age = (t - p.born) / p.life
		if age >= 1 then
			p.e:destroy()
			table.remove(self._popups, i)
		else
			local e = 1 - (1 - age) ^ 2
			p.e:get_component("UI Rect").position = v2(p.x, p.y - p.rise * e)
			p.text.alpha = math.clamp((1 - age) * 2.2, 0, 1)
			i += 1
		end
	end

	-- The flash.
	self._flash = math.max(0, self._flash - rdt * 2.8)
	local img = self._flash_img:get_component("UI Image")
	img.color = self._flash_color
	img.alpha = self._flash * 0.45
end

return Hud
