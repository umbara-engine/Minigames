-- Putt Party: the game. A title, four holes of mini golf, a scorecard.
--
-- On each hole the ball waits on the tee; the player aims (the mouse pointer on the course,
-- or A/D, the arrows or the left stick), holds the left button (Space, a gamepad's A) while
-- the power meter swings up and down, and lets go to putt. The ball rolls on physics
-- (Ball.luau); once it rests, the next shot. In the cup: a celebration and the next hole.
-- Off the course: a stroke's penalty and back to where it was. After the last hole, the
-- scorecard and PLAY AGAIN.
--
-- The camera (CameraRig.luau) orbits the ball: right-drag, Q/E or the right stick turn it,
-- the wheel zooms; Tab (or the gamepad's Y) shows the whole hole from above.
local Course = require("./Course")

local Golf = GameScript()

Golf.title_font = Font()
Golf.body_font = Font()
Golf.putt_sound = AudioClip()
Golf.bounce_sound = AudioClip()
Golf.cup_sound = AudioClip()
Golf.fanfare_sound = AudioClip()
Golf.click_sound = AudioClip()
Golf.splash_sound = AudioClip()
Golf.charge_sound = AudioClip()

Golf.max_speed = Field(8.5, { header = "Putting", tooltip = "The ball's speed at full power (m/s)." })
Golf.min_speed = Field(0.45, { tooltip = "Its speed at the least power (m/s)." })
Golf.charge_time = Field(1.0, { tooltip = "Seconds the meter takes to fill (and as long to empty again)." })
Golf.max_strokes = Field(10, { tooltip = "Strokes on a hole before the ball is picked up." })

-- The look: pastel, warm.
local CREAM = Maths.hex("#fff7e8")
local INK = Maths.hex("#3b2f5c")
local CORAL = Maths.hex("#ff7a6b")
local SUN = Maths.hex("#ffcd4d")
local MINT = Maths.hex("#5fd6a4")
local SKY = Maths.hex("#6fb6ff")
local LILAC = Maths.hex("#b48cff")
local WHITE = vector.create(1, 1, 1)

local UP = vector.create(0, 1, 0)
local ZERO = vector.create(0, 0, 0)

local function v2(x: number, y: number): vector
	return vector.create(x, y, 0)
end

-- Which way is ahead for a yaw in degrees: 0 north (-Z), 90 west (-X).
local function ahead(yaw: number): vector
	local r = math.rad(yaw)
	return vector.create(-math.sin(r), 0, -math.cos(r))
end

local function yaw_of(d: vector): number
	return math.deg(math.atan2(-d.x, -d.z))
end

local function flat(v: vector): vector
	return vector.create(v.x, 0, v.z)
end

-- Eases: out with a little overshoot, and out smoothly.
local function back_out(t: number): number
	t = math.clamp(t, 0, 1)
	local s = 1.9
	local u = t - 1
	return 1 + (s + 1) * u * u * u + s * u * u
end

local function ease_out(t: number): number
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) * (1 - t) * (1 - t)
end

-- What a score is called, and its colour.
local function verdict(strokes: number, par: number): (string, vector)
	if strokes == 1 then
		return "HOLE IN ONE!", SUN
	end
	local d = strokes - par
	if d <= -3 then
		return "ALBATROSS!", SUN
	elseif d == -2 then
		return "EAGLE!", SUN
	elseif d == -1 then
		return "BIRDIE!", MINT
	elseif d == 0 then
		return "PAR", SKY
	elseif d == 1 then
		return "BOGEY", LILAC
	elseif d == 2 then
		return "DOUBLE BOGEY", CORAL
	elseif d == 3 then
		return "TRIPLE BOGEY", CORAL
	end
	return `+{d}`, CORAL
end

local function signed(n: number): string
	if n == 0 then
		return "E"
	elseif n > 0 then
		return `+{n}`
	end
	return `{n}`
end

-- ------------------------------------------------------------------ start

function Golf:start()
	self._ball_e = Scene.find("Ball") :: Entity
	self.ball = self._ball_e:get_component("Ball")
	self.radius = self.ball.radius
	self.rig = (Scene.find("Main Camera") :: Entity):get_component("CameraRig")
	self._aim_line = Scene.find("Aim Line")
	self._aim_bounce = Scene.find("Aim Bounce")
	self._marker = Scene.find("Marker")
	self._confetti = Scene.find("Confetti")
	self._confetti_colors = {}
	for k = 1, 6 do
		local e = Scene.find(`Confetti {k}`)
		if e then
			table.insert(self._confetti_colors, e)
		end
	end
	self._sparkles = Scene.find("Sparkles")
	self._puff = Scene.find("Puff")
	self._charge = Scene.find("Charge Tone")
	self._flags = {}
	self._flag_home = {}
	for i = 1, #Course.holes do
		local hole_e = Scene.find(`Hole {i}`)
		local flag = hole_e and hole_e:find("Flag")
		self._flags[i] = flag
		self._flag_home[i] = if flag then flag.transform.position else ZERO
	end
	self._mask = Layers.mask("Default")
	self:_marker_points()

	self.state = "title"
	self.hole = 1
	self.strokes = 0
	self.scores = {} :: { number }
	self._yaw = 0
	self._cam_yaw = 0
	self._cam_pitch = 32
	self._cam_dist = 4.2
	self._power = 0
	self._charging = false
	self._charge_t = 0
	self._mouse_was = false
	self._last_mouse = v2(-1, -1)
	self._mouse_aim = false
	self._state_t = 0
	self._last_rest = ZERO
	self._knock_at = 0
	self._flag_lift = {}
	self._pops = {}

	self:build_ui()
	self:enter_title()
end

function Golf:_marker_points()
	local pts = {}
	for k = 0, 31 do
		local a = k / 32 * math.pi * 2
		table.insert(pts, vector.create(math.cos(a) * 0.16, math.sin(a) * 0.16, 0))
	end
	self._marker.line.points = pts
end

-- ------------------------------------------------------------------ the interface

function Golf:text(parent: Entity, props: { [string]: any }): Entity
	props.font = props.font or self.body_font
	props.align = props.align or "Center"
	props.vertical_align = props.vertical_align or "Middle"
	props.color = props.color or INK
	return UI.text(parent, props)
end

-- A rounded cream card with a soft shadow.
function Golf:card(parent: Entity, props: { [string]: any }): Entity
	props.color = props.color or CREAM
	props.alpha = props.alpha or 0.94
	props.corner_radius = props.corner_radius or 26
	props.effects = props.effects or {
		shadow = true,
		shadow_color = INK,
		shadow_alpha = 0.28,
		shadow_offset = v2(0, 8),
		shadow_softness = 26,
		outline = true,
		outline_color = WHITE,
		outline_alpha = 0.9,
		outline_width = 3,
		outline_position = "Inside",
	}
	return UI.image(parent, props)
end

-- Big friendly words with a white rim and a shadow.
local function loud(rim: number): { [string]: any }
	return {
		outline = true,
		outline_color = WHITE,
		outline_width = rim,
		outline_position = "Outside",
		shadow = true,
		shadow_color = INK,
		shadow_alpha = 0.45,
		shadow_offset = v2(0, 7),
		shadow_softness = 6,
	}
end

function Golf:build_ui()
	local canvas = UI.canvas({ name = "Interface", sort_order = 10 })
	self._canvas = canvas

	-- ---- The HUD.
	local hud = UI.element(canvas, { name = "HUD", anchor = "stretch" })
	self._hud = hud
	local info = self:card(hud, { name = "Hole Card", anchor = "top_left", position = v2(36, 30), size = v2(470, 112) })
	self._hole_no = self:text(info, {
		name = "Number", anchor = "top_left", position = v2(30, 14), size = v2(300, 30),
		text = "HOLE 1 OF 4", font_size = 22, align = "Left", color = LILAC, character_spacing = 10,
	})
	self._hole_name = self:text(info, {
		name = "Name", anchor = "top_left", position = v2(28, 42), size = v2(330, 56),
		text = "", font = self.title_font, font_size = 44, align = "Left",
	})
	local par = UI.image(info, {
		name = "Par", anchor = "right", pivot = v2(1, 0.5), position = v2(-22, 0), size = v2(92, 72),
		color = SKY, corner_radius = 20,
	})
	self:text(par, { name = "Label", anchor = "stretch_top", position = v2(0, 8), size = v2(0, 22), text = "PAR", font_size = 19, color = WHITE })
	self._par = self:text(par, {
		name = "Value", anchor = "stretch_bottom", pivot = v2(0.5, 1), position = v2(0, -4), size = v2(0, 44),
		text = "2", font = self.title_font, font_size = 42, color = WHITE,
	})

	local score = self:card(hud, { name = "Score Card", anchor = "top_right", position = v2(-36, 30), size = v2(300, 112) })
	self:text(score, {
		name = "Label", anchor = "top_left", position = v2(28, 14), size = v2(200, 30),
		text = "STROKES", font_size = 22, align = "Left", color = LILAC, character_spacing = 10,
	})
	self._strokes = self:text(score, {
		name = "Strokes", anchor = "top_left", position = v2(26, 40), size = v2(120, 62),
		text = "0", font = self.title_font, font_size = 58, align = "Left",
	})
	self._total = self:text(score, {
		name = "Total", anchor = "right", pivot = v2(1, 0.5), position = v2(-24, 10), size = v2(140, 60),
		text = "", font_size = 24, align = "Right", color = INK, alpha = 0.7, line_spacing = -8,
	})

	-- The power meter.
	local meter = self:card(hud, {
		name = "Power", anchor = "bottom", pivot = v2(0.5, 1), position = v2(0, -44), size = v2(560, 78), corner_radius = 39,
	})
	self._meter = meter
	self._meter_group = meter:add_component("UI Group")
	self:text(meter, {
		name = "Label", anchor = "left", pivot = v2(0, 0.5), position = v2(28, 0), size = v2(110, 40),
		text = "POWER", font_size = 22, align = "Left", color = LILAC, character_spacing = 8,
	})
	local track = UI.image(meter, {
		name = "Track", anchor = "left", pivot = v2(0, 0.5), position = v2(140, 0), size = v2(392, 34),
		color = INK, alpha = 0.1, corner_radius = 17,
		effects = { inner_shadow = true, inner_shadow_color = INK, inner_shadow_alpha = 0.25, inner_shadow_size = 6 },
	})
	self._fill = UI.image(track, {
		name = "Fill", anchor = "left", pivot = v2(0, 0.5), position = v2(0, 0), size = v2(34, 34),
		color = MINT, corner_radius = 17,
	})
	self._fill_w = 392

	-- How to play, small, over the meter.
	self._hint = self:text(hud, {
		name = "Hint", anchor = "bottom", pivot = v2(0.5, 1), position = v2(0, -134), size = v2(1700, 34),
		text = "", font_size = 22, align = "Center", color = WHITE, alpha = 0.95,
		effects = { shadow = true, shadow_color = INK, shadow_alpha = 0.7, shadow_offset = v2(0, 2), shadow_softness = 4 },
	})

	-- The hole's banner as it starts.
	local banner = UI.element(canvas, { name = "Banner", anchor = "center", position = v2(0, -170), size = v2(1200, 300) })
	self._banner = banner
	self._banner_group = banner:add_component("UI Group")
	self._banner_top = self:text(banner, {
		name = "Number", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 0), size = v2(1200, 60),
		text = "HOLE 1", font = self.title_font, font_size = 54, color = SUN, character_spacing = 12,
		effects = loud(5),
	})
	self._banner_name = self:text(banner, {
		name = "Name", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 62), size = v2(1200, 130),
		text = "", font = self.title_font, font_size = 116, color = WHITE,
		effects = { shadow = true, shadow_color = INK, shadow_alpha = 0.5, shadow_offset = v2(0, 8), shadow_softness = 8,
			outline = true, outline_color = INK, outline_width = 6, outline_position = "Outside" },
	})
	local chip = UI.image(banner, {
		name = "Par", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 204), size = v2(200, 58),
		color = SKY, corner_radius = 29,
		effects = { outline = true, outline_color = WHITE, outline_width = 4, outline_position = "Inside",
			shadow = true, shadow_color = INK, shadow_alpha = 0.3, shadow_offset = v2(0, 5), shadow_softness = 12 },
	})
	self._banner_par = self:text(chip, { name = "Text", anchor = "stretch", text = "PAR 2", font_size = 32, color = WHITE, character_spacing = 6 })

	-- The big word when the ball drops (and smaller news: out of bounds).
	self._pop = self:text(canvas, {
		name = "Pop", anchor = "center", position = v2(0, -120), size = v2(1600, 200),
		text = "", font = self.title_font, font_size = 140, color = SUN, effects = loud(8),
	})
	self._pop_sub = self:text(canvas, {
		name = "Pop Sub", anchor = "center", position = v2(0, 0), size = v2(1400, 70),
		text = "", font_size = 40, color = WHITE,
		effects = { shadow = true, shadow_color = INK, shadow_alpha = 0.7, shadow_offset = v2(0, 3), shadow_softness = 6,
			outline = true, outline_color = INK, outline_width = 3, outline_position = "Outside" },
	})

	-- ---- The title.
	local title = UI.element(canvas, { name = "Title", anchor = "stretch" })
	self._title = title
	self._title_group = title:add_component("UI Group")
	local logo = "<color=#ff7a6b>P</color><color=#ffcd4d>U</color><color=#5fd6a4>T</color><color=#6fb6ff>T</color>"
		.. "  <color=#b48cff>P</color><color=#ff8fc8>A</color><color=#ff7a6b>R</color><color=#ffcd4d>T</color><color=#5fd6a4>Y</color>"
	self._logo = self:text(title, {
		name = "Logo", anchor = "center", position = v2(0, -190), size = v2(1700, 260),
		text = `<wave=0.14>{logo}</wave>`, font = self.title_font, font_size = 230, color = WHITE,
		effects = { outline = true, outline_color = WHITE, outline_width = 14, outline_position = "Outside",
			shadow = true, shadow_color = INK, shadow_alpha = 0.55, shadow_offset = v2(0, 14), shadow_softness = 10 },
	})
	UI.image(title, {
		name = "Tagline Back", anchor = "center", position = v2(0, 6), size = v2(1060, 70),
		color = INK, alpha = 0.32, corner_radius = 35,
	})
	self:text(title, {
		name = "Tagline", anchor = "center", position = v2(0, 5), size = v2(1400, 60),
		text = "a sunny little mini golf tour  ·  4 holes", font_size = 44, color = WHITE,
		effects = { shadow = true, shadow_color = INK, shadow_alpha = 0.75, shadow_offset = v2(0, 3), shadow_softness = 5 },
	})
	local prompt = self:card(title, {
		name = "Prompt", anchor = "center", position = v2(0, 140), size = v2(640, 92), corner_radius = 46, color = CORAL, alpha = 1,
	})
	self._prompt = prompt
	self._prompt_text = self:text(prompt, {
		name = "Text", anchor = "stretch", text = "CLICK TO PLAY", font = self.title_font, font_size = 50, color = WHITE, character_spacing = 6,
	})
	self._best = self:text(title, {
		name = "Best", anchor = "center", position = v2(0, 240), size = v2(1000, 50),
		text = "", font_size = 32, color = WHITE,
		effects = { shadow = true, shadow_color = INK, shadow_alpha = 0.7, shadow_offset = v2(0, 2), shadow_softness = 5 },
	})
	self:text(title, {
		name = "Credits", anchor = "bottom", pivot = v2(0.5, 1), position = v2(0, -26), size = v2(1600, 36),
		text = "Minigolf Kit by Kenney (CC0)  ·  Lilita One & Sniglet fonts (OFL)  ·  made with Umbara",
		font_size = 22, color = WHITE, alpha = 0.9,
		effects = { shadow = true, shadow_color = INK, shadow_alpha = 0.6, shadow_offset = v2(0, 2), shadow_softness = 4 },
	})

	-- ---- The scorecard.
	local results = UI.element(canvas, { name = "Results", anchor = "stretch" })
	self._results = results
	self._results_group = results:add_component("UI Group")
	UI.image(results, { name = "Shade", anchor = "stretch", color = INK, alpha = 0.25 })
	local panel = self:card(results, { name = "Panel", anchor = "center", size = v2(1180, 700), corner_radius = 40 })
	self._panel = panel
	self:text(panel, {
		name = "Heading", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 34), size = v2(1000, 90),
		text = "SCORECARD", font = self.title_font, font_size = 84, color = CORAL, character_spacing = 8,
	})
	self._verdict = self:text(panel, {
		name = "Verdict", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 128), size = v2(1000, 50),
		text = "", font_size = 36, color = INK, alpha = 0.8,
	})
	-- The table: a column per hole and the total; rows for the par and the player.
	local n = #Course.holes
	local col_w, label_w = 150, 190
	local table_w = label_w + (n + 1) * col_w
	local grid = UI.element(panel, { name = "Table", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 206), size = v2(table_w, 300) })
	local function cell(x: number, y: number, w: number, text: string, props: { [string]: any }?): Entity
		local p = props or {}
		p.name = p.name or text
		p.anchor = "top_left"
		p.position = v2(x, y)
		p.size = v2(w, 80)
		p.text = text
		p.font_size = p.font_size or 34
		return self:text(grid, p)
	end
	cell(0, 0, label_w, "HOLE", { align = "Left", color = LILAC, font_size = 28 })
	cell(0, 96, label_w, "PAR", { align = "Left", color = LILAC, font_size = 28 })
	cell(0, 200, label_w, "YOU", { align = "Left", color = LILAC, font_size = 28 })
	self._card_cells = {}
	for i = 1, n + 1 do
		local x = label_w + (i - 1) * col_w
		local last = i == n + 1
		cell(x, 0, col_w, if last then "TOTAL" else `{i}`, { font = self.title_font, font_size = if last then 34 else 44 })
		self._card_cells[i] = {
			par = cell(x, 96, col_w, "", { font = self.title_font, font_size = 44, alpha = 0.7 }),
			chip = UI.image(grid, {
				name = `Chip {i}`, anchor = "top_left", position = v2(x + 22, 200 + 4), size = v2(col_w - 44, 72),
				color = SKY, corner_radius = 36,
			}),
		}
		self._card_cells[i].you = self:text(self._card_cells[i].chip, {
			name = "Strokes", anchor = "stretch", text = "", font = self.title_font, font_size = 46, color = WHITE,
		})
	end
	UI.image(grid, { name = "Rule", anchor = "top_left", position = v2(0, 88), size = v2(table_w, 3), color = INK, alpha = 0.1, corner_radius = 1.5 })
	UI.image(grid, { name = "Rule 2", anchor = "top_left", position = v2(0, 188), size = v2(table_w, 3), color = INK, alpha = 0.1, corner_radius = 1.5 })
	self._best_line = self:text(panel, {
		name = "Best", anchor = "bottom", pivot = v2(0.5, 1), position = v2(0, -150), size = v2(1000, 44),
		text = "", font_size = 30, color = INK, alpha = 0.7,
	})
	local again = UI.button(panel, {
		name = "Play Again", anchor = "bottom", pivot = v2(0.5, 1), position = v2(0, -44), size = v2(440, 92),
		text = "", normal_color = WHITE, hover_color = vector.create(1.08, 1.08, 1.08), pressed_color = vector.create(0.85, 0.85, 0.85),
		on_click = function()
			self:play_again()
		end,
	})
	local again_img = again:get_component("UI Image")
	again_img.color = MINT
	again_img.corner_radius = 46
	self:text(again, { name = "Label", anchor = "stretch", text = "PLAY AGAIN", font = self.title_font, font_size = 50, color = WHITE, character_spacing = 6 })
	self._again = again
end

-- ------------------------------------------------------------------ states

function Golf:set_state(s: string)
	self.state = s
	self._state_t = 0
end

function Golf:enter_title()
	self:set_state("title")
	self._hud.active = false
	self._results.active = false
	self._banner.active = false
	self._title.active = true
	self._title_group.alpha = 1
	self:show_aim(false)
	local best = Save.get("best_round")
	local text = self._best:get_component("UI Text")
	if type(best) == "number" then
		text.text = `Best round: {best} strokes ({signed(best - self:par_total())})`
	else
		text.text = ""
	end
	self.rig.blend = 0.8
	-- The ball waits on the first tee.
	self.ball:place(Course.holes[1].tee + UP * self.radius)
	Log.info("title")
end

function Golf:par_total(): number
	local t = 0
	for _, h in Course.holes do
		t += h.par
	end
	return t
end

function Golf:start_round()
	self.scores = {}
	self._title.active = false
	self._results.active = false
	self:click(1.2)
	self:start_hole(1)
end

function Golf:play_again()
	if self.state ~= "results" then
		return
	end
	self:start_round()
end

function Golf:start_hole(i: number)
	self.hole = i
	self.strokes = 0
	local h = Course.holes[i]
	self.ball:place(h.tee + UP * self.radius)
	self._last_rest = h.tee + UP * self.radius
	self._yaw = 0
	self._cam_yaw = 0
	self._cam_pitch = 30
	self._cam_dist = 4.4
	self._hud.active = true
	self._banner.active = true
	self._banner_group.alpha = 0
	self._banner_top:get_component("UI Text").text = `HOLE {i}`
	self._banner_name:get_component("UI Text").text = h.name
	self._banner_par:get_component("UI Text").text = `PAR {h.par}`
	self._hole_no:get_component("UI Text").text = `HOLE {i} OF {#Course.holes}`
	self._hole_name:get_component("UI Text").text = h.name
	self._par:get_component("UI Text").text = `{h.par}`
	self:update_score()
	self:set_state("intro")
	self:show_aim(false)
	self._flag_lift[i] = 0
	-- From high over the hole, down to the tee.
	self.rig.blend = 0.7
	self.rig:look(self:overview_pos(h), h.center)
	Log.info(`hole {i} "{h.name}" par {h.par}`)
end

function Golf:overview_pos(h): vector
	return h.center + vector.create(0, h.radius * 1.45 + 4, h.radius * 0.9 + 3.5)
end

function Golf:update_score()
	self._strokes:get_component("UI Text").text = `{self.strokes}`
	local done, over = 0, 0
	for i, s in self.scores do
		done += s
		over += s - Course.holes[i].par
	end
	local t = self._total:get_component("UI Text")
	t.text = if #self.scores > 0 then `TOTAL\n<size=34><b>{signed(over)}</b></size>` else ""
end

-- The next shot: aim at the cup if nothing's in the way, else as before.
function Golf:ready()
	self:set_state("aim")
	local h = Course.holes[self.hole]
	local p = self:ball_pos()
	self._last_rest = p
	local to_cup = flat(h.cup - p)
	local d = vector.magnitude(to_cup)
	if d > 0.3 then
		local dir = to_cup / d
		local hit = Physics.spherecast(p + UP * 0.02, self.radius * 0.9, dir, d, self._mask)
		if not hit or hit.distance > d - 0.4 then
			self._yaw = yaw_of(dir)
		end
	end
	self._cam_yaw = self._yaw
	self._mouse_aim = false
	self._power = 0
	self._charging = false
	self.rig.blend = 0.35
	self:show_aim(true)
	Log.info(string.format("ready: stroke %d of hole %d, ball at (%.2f, %.2f, %.2f), aiming %.1f", self.strokes + 1, self.hole, p.x, p.y, p.z, self._yaw))
end

function Golf:ball_pos(): vector
	return self._ball_e.transform.world_position
end

-- ------------------------------------------------------------------ input

-- The pointer moved since last time (the mouse aims then).
function Golf:pointer_moved(): boolean
	local x, y = Input.mouse_position()
	local now = v2(x, y)
	local moved = vector.magnitude(now - self._last_mouse) > 0.5
	self._last_mouse = now
	return moved
end

function Golf:confirm_pressed(): boolean
	return Input.key_pressed("space") or Input.key_pressed("enter") or Input.gamepad_button_pressed("south") or self._click
end

function Golf:read_mouse()
	local down = Input.mouse_button(0)
	self._click = down and not self._mouse_was and not UI.pointer_over_ui
	self._release = (not down) and self._mouse_was
	self._mouse_was = down
end

function Golf:orbit_input(dt: number)
	local turn = 0
	if Input.key("q") then
		turn += 1
	end
	if Input.key("e") then
		turn -= 1
	end
	turn -= Input.gamepad_axis("right_x")
	self._cam_yaw += turn * 100 * dt
	self._cam_pitch += Input.gamepad_axis("right_y") * 60 * dt
	if Input.mouse_button(1) then
		local dx, dy = Input.mouse_delta()
		self._cam_yaw -= dx * 0.25
		self._cam_pitch += dy * 0.15
	end
	self._cam_pitch = math.clamp(self._cam_pitch, 10, 75)
	local wheel = Input.mouse_wheel()
	local zoom = Input.gamepad_axis("right_trigger") - Input.gamepad_axis("left_trigger")
	self._cam_dist = math.clamp(self._cam_dist * (1 - wheel * 0.12) * (1 - zoom * dt * 1.2), 1.6, 10)
end

-- ------------------------------------------------------------------ every frame

function Golf:update(dt: number)
	if Time.time_scale == 0 then
		return
	end
	self._state_t += dt
	self:read_mouse()
	self:animate_ui(dt)
	self:animate_flags(dt)

	if self.state == "title" then
		self:update_title(dt)
	elseif self.state == "intro" then
		self:update_intro(dt)
	elseif self.state == "aim" then
		self:update_aim(dt)
	elseif self.state == "roll" then
		self:update_roll(dt)
	elseif self.state == "holed" then
		self:update_holed(dt)
	elseif self.state == "results" then
		self:update_results(dt)
	end
	self:update_hint()
end

function Golf:update_title(_dt: number)
	-- The camera circles the park.
	local t = self._state_t * 0.07 + 0.6
	local center = vector.create(21, 0, 1)
	self.rig.blend = if self._state_t < 0.1 then 0 else 0.8
	self.rig:look(center + vector.create(math.sin(t) * 24, 7 + math.sin(t * 0.7) * 1.5, math.cos(t) * 24), center + vector.create(0, 1.5, 0))
	if self._state_t < 0.1 then
		self.rig:snap()
	end
	-- The prompt breathes.
	local s = 1 + 0.04 * math.sin(self._state_t * 4)
	self._prompt:get_component("UI Rect").size = v2(640 * s, 92 * s)
	self._prompt_text:get_component("UI Text").text = if Input.scheme() == "Gamepad" then "PRESS  A  TO PLAY" else "CLICK TO PLAY"
	if self._state_t > 0.4 and self:confirm_pressed() then
		self:start_round()
	end
end

function Golf:update_intro(_dt: number)
	local t = self._state_t
	self._banner_group.alpha = math.clamp(t / 0.3, 0, 1) * math.clamp((3.0 - t) / 0.4, 0, 1)
	self._banner:get_component("UI Rect").position = v2(0, -170 + 40 * (1 - ease_out(t / 0.5)))
	if t > 1.7 then
		self:follow_ball()
	end
	if t > 3.0 or (t > 0.3 and self:confirm_pressed()) then
		self._banner.active = false
		self:follow_ball()
		self:ready()
	end
end

function Golf:follow_ball()
	self.rig:follow(self:ball_pos(), self._cam_yaw, self._cam_pitch, self._cam_dist)
end

function Golf:update_aim(dt: number)
	local h = Course.holes[self.hole]
	local p = self:ball_pos()
	self:orbit_input(dt)

	-- Look over the whole hole while Tab (or Y) is held.
	local overview = Input.key("tab") or Input.gamepad_button("north")
	if overview then
		self.rig.blend = 0.45
		self.rig:look(self:overview_pos(h), h.center)
	else
		self:follow_ball()
	end

	-- Aiming: keys and the left stick turn the aim (and the camera with it); the mouse
	-- points at where to putt.
	local turn = 0
	if Input.key("a") or Input.key("left") then
		turn += 1
	end
	if Input.key("d") or Input.key("right") then
		turn -= 1
	end
	local stick = Input.gamepad_axis("left_x")
	if math.abs(stick) > 0.15 then
		turn -= stick
	end
	if turn ~= 0 then
		local fine = if Input.key("shift") then 0.3 else 1
		self._yaw += turn * 75 * fine * dt
		self._cam_yaw = self._yaw
		self._mouse_aim = false
	end
	if self:pointer_moved() and not Input.mouse_button(1) and not overview then
		self._mouse_aim = true
	end
	if self._mouse_aim and not overview then
		local mx, my = Input.mouse_position()
		local origin, dir = Camera.screen_to_ray(mx, my)
		local floor = p.y - self.radius
		if dir.y < -0.01 then
			local t = (floor - origin.y) / dir.y
			local at = origin + dir * t
			local d = flat(at - p)
			if vector.magnitude(d) > 0.15 then
				self._yaw = yaw_of(vector.normalize(d))
			end
		end
	end

	-- Charging: the meter swings while the button is held; letting go putts.
	local held = Input.mouse_button(0) or Input.key("space") or Input.gamepad_button("south")
	if not self._charging then
		if self._state_t > 0.25 and (self._click or Input.key_pressed("space") or Input.gamepad_button_pressed("south")) then
			self._charging = true
			self._charge_t = 0
			if self._charge then
				self._charge.audio:play()
			end
		end
	else
		self._charge_t += dt
		self._power = Maths.ping_pong(self._charge_t / self.charge_time, 1)
		if self._charge then
			self._charge.audio:set("power", self._power)
		end
		if Input.mouse_button(1) or Input.key_pressed("escape") or Input.gamepad_button_pressed("east") then
			-- Changed their mind.
			self._charging = false
			self._power = 0
			if self._charge then
				self._charge.audio:stop()
			end
		elseif not held then
			self:putt()
			return
		end
	end
	self:draw_aim(p)
end

function Golf:putt()
	self._charging = false
	if self._charge then
		self._charge.audio:stop()
	end
	local power = math.max(self._power, 0.02)
	local speed = self.min_speed + (self.max_speed - self.min_speed) * math.pow(power, 1.35)
	local dir = ahead(self._yaw)
	self.strokes += 1
	self:update_score()
	self:pop_number()
	self.ball:strike(dir * speed)
	self.audio:play_one_shot(self.putt_sound, 0.9, 0.95 + math.random() * 0.1, { power = power })
	Input.rumble(0.25 + power * 0.5, 0.3, 0.12)
	self:show_aim(false)
	self:set_state("roll")
	self._near_cup = false
	Log.info(string.format("putt %d: power %.2f, %.2f m/s, yaw %.1f", self.strokes, power, speed, self._yaw))
end

function Golf:update_roll(dt: number)
	local h = Course.holes[self.hole]
	local p = self:ball_pos()
	self:orbit_input(dt)
	if Input.key("tab") or Input.gamepad_button("north") then
		self.rig.blend = 0.45
		self.rig:look(self:overview_pos(h), h.center)
	else
		self.rig.blend = 0.35
		self:follow_ball()
	end

	-- In the cup: slow enough to drop, or already down in it.
	local to_cup = flat(p - h.cup)
	local d = vector.magnitude(to_cup)
	local speed = self.ball:speed()
	if d < 0.13 and (p.y < h.cup.y + self.radius - 0.03 or speed < 0.5) then
		self:holed()
		return
	end
	-- Off the course: below every floor, or out past its edges.
	local out = p.y < h.low + self.radius - 0.12
		or p.x < h.min.x - 1.5 or p.x > h.max.x + 1.5 or p.z < h.min.z - 1.5 or p.z > h.max.z + 1.5
	if out and d > 0.3 then
		self:out_of_bounds(p)
		return
	end
	if self.ball.resting or self._state_t > 25 then
		self.ball:hold()
		if self.strokes >= self.max_strokes then
			self:holed(true)
		else
			self:ready()
		end
	end
end

function Golf:out_of_bounds(p: vector)
	self.strokes += 1
	self:update_score()
	self:pop_number()
	self:pop("OUT OF BOUNDS", "+1 stroke, back to where you were", CORAL, 92)
	self.audio:play_one_shot(self.splash_sound, 0.8)
	self._puff.transform.world_position = p
	self._puff.particles:emit(26)
	Log.info(string.format("out of bounds at (%.2f, %.2f, %.2f)", p.x, p.y, p.z))
	self.ball:place(self._last_rest)
	self._puff.transform.world_position = self._last_rest
	self._puff.particles:emit(18)
	if self.strokes >= self.max_strokes then
		self:holed(true)
	else
		self:ready()
	end
end

function Golf:holed(picked_up: boolean?)
	local h = Course.holes[self.hole]
	self:set_state("holed")
	self.scores[self.hole] = self.strokes
	self:update_score()
	local cup = h.cup + UP * 0.05
	if picked_up then
		self:pop("PICKED UP", `{self.strokes} strokes: on to the next one!`, LILAC, 110)
		self.audio:play_one_shot(self.click_sound, 0.6, 1, { pitch = 0.7 })
		Log.info(`hole {self.hole}: picked up after {self.strokes}`)
		return
	end
	local word, color = verdict(self.strokes, h.par)
	local diff = self.strokes - h.par
	local sub = if self.strokes == 1 then "In one! Unbelievable!"
		else `{self.strokes} strokes  ·  par {h.par}`
	self:pop(word, sub, color, if diff <= -1 or self.strokes == 1 then 150 else 120)
	self.audio:play_one_shot(self.cup_sound, 1)
	-- The party: confetti for under par, a little sparkle otherwise.
	local joy = if self.strokes == 1 or diff <= -2 then 3 elseif diff == -1 then 2 elseif diff == 0 then 1 else 0
	if joy > 0 then
		self:invoke(function()
			self.audio:play_one_shot(self.fanfare_sound, 0.75, 1, { joy = joy })
		end, 0.35)
	end
	self._confetti.transform.world_position = cup
	-- Each colour its share; under par, a second volley as the fanfare plays.
	local function volley(each: number)
		for _, emitter in self._confetti_colors do
			emitter.particles:emit(each)
		end
	end
	if joy > 0 then
		volley(14 + joy * 10)
	end
	if joy >= 2 then
		self:invoke(function()
			volley(10 + joy * 8)
		end, 0.45)
	end
	self._sparkles.transform.world_position = cup + UP * 0.15
	self._sparkles.particles:emit(18 + joy * 16)
	Input.rumble(0.4 + joy * 0.2, 0.6, 0.25 + joy * 0.1)
	Log.info(`hole {self.hole}: holed in {self.strokes} (par {h.par}): {word}`)
end

function Golf:update_holed(dt: number)
	-- The camera rises a little over the cup, then on to what's next.
	local h = Course.holes[self.hole]
	self._cam_pitch = math.min(self._cam_pitch + dt * 30, 52)
	self.rig.blend = 0.5
	self.rig:follow(h.cup + UP * 0.6, self._cam_yaw + self._state_t * 10, self._cam_pitch, 4.2)
	if self._state_t > 3.2 or (self._state_t > 1.0 and self:confirm_pressed()) then
		self:clear_pop()
		if self.hole < #Course.holes then
			self:start_hole(self.hole + 1)
		else
			self:show_results()
		end
	end
end

function Golf:show_results()
	self:set_state("results")
	self._hud.active = false
	self._results.active = true
	self._results_group.alpha = 0
	local total, par = 0, 0
	for i, h in Course.holes do
		local s = self.scores[i] or self.max_strokes
		total += s
		par += h.par
		local c = self._card_cells[i]
		c.par:get_component("UI Text").text = `{h.par}`
		c.you:get_component("UI Text").text = `{s}`
		local _, color = verdict(s, h.par)
		c.chip:get_component("UI Image").color = color
	end
	local last = self._card_cells[#Course.holes + 1]
	last.par:get_component("UI Text").text = `{par}`
	last.you:get_component("UI Text").text = `{total}`
	last.chip:get_component("UI Image").color = if total < par then MINT elseif total == par then SKY else CORAL
	local diff = total - par
	local line = if diff <= -3 then "Unreal! The windmill bows to you."
		elseif diff < 0 then "Under par! You're a natural."
		elseif diff == 0 then "Right on par. Lovely putting!"
		elseif diff <= 3 then "Close to par: one more round?"
		else "Every hole a little adventure!"
	self._verdict:get_component("UI Text").text = `{total} strokes ({signed(diff)})  ·  {line}`
	local best = Save.get("best_round")
	local best_text
	if type(best) ~= "number" or total < best then
		Save.set("best_round", total)
		Save.write()
		best_text = if type(best) == "number" then `New best round! (was {best})` else "Your first round: that's the one to beat!"
	else
		best_text = `Best round: {best} strokes`
	end
	self._best_line:get_component("UI Text").text = best_text
	self.audio:play_one_shot(self.fanfare_sound, 0.6, 1, { joy = if diff < 0 then 3 else 1 })
	Log.info(`round over: {total} strokes (par {par}), {best_text}`)
end

function Golf:update_results(_dt: number)
	local t = self._state_t
	self._results_group.alpha = math.clamp(t / 0.35, 0, 1)
	self._panel:get_component("UI Rect").position = v2(0, 50 * (1 - back_out(t / 0.5)))
	-- The camera drifts round the last cup.
	local h = Course.holes[#Course.holes]
	self.rig.blend = 0.8
	self.rig:look(h.cup + vector.create(math.sin(t * 0.2) * 7, 4.5, math.cos(t * 0.2) * 7), h.cup)
	if t > 0.8 and (Input.key_pressed("space") or Input.key_pressed("enter") or Input.gamepad_button_pressed("south")) then
		self:play_again()
	end
end

-- ------------------------------------------------------------------ the aim

function Golf:show_aim(on: boolean)
	self._aim_line.line.enabled = on
	self._aim_bounce.line.enabled = false
	self._marker.line.enabled = on
	self._meter.active = on
end

-- The line along the ground where the putt will go (longer the harder), and where it
-- glances off the first wall.
function Golf:draw_aim(p: vector)
	local dir = ahead(self._yaw)
	local power = if self._charging then self._power else 0
	local reach = 0.8 + 5.2 * power
	local y = p.y - self.radius + 0.012
	local from = p + dir * (self.radius + 0.08)
	local hit = Physics.spherecast(p, self.radius * 0.95, dir, reach, self._mask)
	local line = self._aim_line.line
	local bounce = self._aim_bounce.line
	if hit and math.abs(hit.normal.y) < 0.6 then
		local at = p + dir * hit.distance
		line.points = { vector.create(from.x, y, from.z), vector.create(at.x, y, at.z) }
		local n = vector.normalize(flat(hit.normal))
		local out = dir - n * (2 * vector.dot(dir, n))
		local rest = math.max(reach - hit.distance, 0) * 0.7
		if rest > 0.15 then
			local to = at + out * rest
			bounce.points = { vector.create(at.x, y, at.z), vector.create(to.x, y, to.z) }
			bounce.enabled = true
		else
			bounce.enabled = false
		end
	else
		local to = p + dir * reach
		line.points = { vector.create(from.x, y, from.z), vector.create(to.x, y, to.z) }
		bounce.enabled = false
	end
	line.width = 0.15 + 0.07 * power
	bounce.width = line.width * 0.8
	-- The ring round the ball, breathing; the meter.
	self._marker.transform.world_position = vector.create(p.x, y, p.z)
	local s = 1 + 0.12 * math.sin(Time.time * 5)
	self._marker.transform.scale = vector.create(s, s, s)
	self._meter_group.alpha = if self._charging then 1 else 0.55
	local w = math.max(34, self._fill_w * power)
	self._fill:get_component("UI Rect").size = v2(w, 34)
	local c = if power < 0.5 then vector.lerp(MINT, SUN, power * 2) else vector.lerp(SUN, CORAL, (power - 0.5) * 2)
	self._fill:get_component("UI Image").color = c
end

-- ------------------------------------------------------------------ juice

function Golf:click(pitch: number)
	self.audio:play_one_shot(self.click_sound, 0.7, 1, { pitch = pitch })
end

-- The ball knocked against something (Ball.luau tells): a tick as loud as the knock.
function Golf:ball_knocked(speed: number, at: vector)
	if Time.time - self._knock_at < 0.06 then
		return
	end
	self._knock_at = Time.time
	local power = math.clamp(speed / 6, 0.1, 1)
	self.audio:play_one_shot(self.bounce_sound, 0.5 + power * 0.5, 0.9 + math.random() * 0.2, { power = power })
	if speed > 2 then
		self._puff.transform.world_position = at
		self._puff.particles:emit(math.floor(3 + power * 6))
	end
end

function Golf:pop(word: string, sub: string, color: vector, size: number)
	local t = self._pop:get_component("UI Text")
	t.text = word
	t.color = color
	t.alpha = 1
	self._pop_size = size
	self._pop_sub:get_component("UI Text").text = sub
	self._pop_sub:get_component("UI Text").alpha = 1
	self._pop_t = 0
end

function Golf:clear_pop()
	self._pop_t = nil
	self._pop:get_component("UI Text").text = ""
	self._pop_sub:get_component("UI Text").text = ""
end

-- The strokes counter jumps when it changes.
function Golf:pop_number()
	self._number_t = 0
end

function Golf:animate_ui(dt: number)
	if self._pop_t then
		self._pop_t += dt
		local t = self._pop_t
		local text = self._pop:get_component("UI Text")
		text.font_size = self._pop_size * (0.3 + 0.7 * back_out(t / 0.45))
		local fade = math.clamp((2.6 - t) / 0.4, 0, 1)
		text.alpha = fade
		self._pop_sub:get_component("UI Text").alpha = fade * math.clamp((t - 0.2) / 0.3, 0, 1)
		self._pop:get_component("UI Rect").position = v2(0, -120 - 20 * ease_out(t / 2.6))
		if t > 2.6 then
			self:clear_pop()
		end
	end
	if self._number_t then
		self._number_t += dt
		local k = 1 + 0.45 * math.max(0, 1 - self._number_t / 0.3) * math.sin(math.min(self._number_t / 0.3, 1) * math.pi)
		self._strokes:get_component("UI Text").font_size = 58 * k
		if self._number_t > 0.3 then
			self._number_t = nil
		end
	end
end

-- The flag lifts out of the cup as the ball comes near, as a friend would hold it.
function Golf:animate_flags(dt: number)
	for i, flag in self._flags do
		if flag then
			local want = 0
			if i == self.hole and (self.state == "roll" or self.state == "holed") then
				local d = vector.magnitude(flat(self:ball_pos() - Course.holes[i].cup))
				want = if self.state == "holed" then 1 elseif d < 1.6 then 1 else 0
			end
			local now = self._flag_lift[i] or 0
			now += (want - now) * math.min(1, dt * 6)
			self._flag_lift[i] = now
			local home = self._flag_home[i]
			flag.transform.position = home + UP * (now * 0.9)
			flag.transform.rotation = vector.create(0, 0, now * 12 * math.sin(Time.time * 3))
		end
	end
end

function Golf:update_hint()
	local text: string
	local pad = Input.scheme() == "Gamepad"
	if self.state == "aim" then
		if self._charging then
			text = if pad then "Release  A  to putt   ·   B  cancels" else "Let go to putt   ·   right-click cancels"
		else
			text = if pad then "Left stick: aim   ·   hold  A : power   ·   right stick: look   ·   Y: overview"
				else "Mouse: aim   ·   hold left button or Space: power   ·   right-drag or Q/E: look   ·   Tab: overview"
		end
	elseif self.state == "roll" then
		text = if pad then "Y: overview" else "Tab: overview   ·   right-drag: look"
	elseif self.state == "intro" or self.state == "holed" then
		text = if pad then "A: skip" else "Click: skip"
	else
		text = ""
	end
	local t = self._hint:get_component("UI Text")
	if t.text ~= text then
		t.text = text
		-- Over the meter while it shows, else down at the bottom.
		self._hint:get_component("UI Rect").position = v2(0, if self._meter.active then -134 else -40)
	end
end

return Golf
