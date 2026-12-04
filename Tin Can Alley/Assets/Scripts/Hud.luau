--!strict
-- Everything the game shows over the garden: the title screen, the round's HUD (score, best,
-- balls left, the round's name), the cards between rounds, the floating "+100"s, and the
-- results with their stars. Game.luau makes one (`Hud.new()`) and tells it what happened;
-- `update` animates it (in real time, so it moves on through slow motion).
local Theme = require("./Theme")

local Hud = {}
Hud.__index = Hud

local v2 = Theme.v2
local CREAM, INK, RED, GOLD = Theme.CREAM, Theme.INK, Theme.RED, Theme.GOLD

type Anim = { e: Entity, t: number, dur: number, kind: string, from: vector, to: vector, comp: any }

local function rect(e: Entity): any
	return e:get_component("UI Rect")
end

local function txt(e: Entity): any
	return e:get_component("UI Text")
end

local function group(e: Entity): any
	local g = e:get_component("UI Group")
	if not g then
		g = e:add_component("UI Group")
	end
	return g
end

function Hud.new(): any
	local self = setmetatable({}, Hud) :: any
	self.anims = {} :: { Anim }
	self.canvas = UI.canvas({ name = "HUD", sort_order = 10 })
	self.fades = {} :: { [number]: { g: any, to: number, speed: number } }
	self:build_play()
	self:build_title()
	self:build_cards()
	self:build_results()
	self.popups = UI.element(self.canvas, { name = "Popups", anchor = "stretch" })
	return self
end

-- Fades an element's group towards `to` (0 hidden, 1 shown) at `speed` a second.
function Hud.fade(self: any, e: Entity, to: number, speed: number?)
	local g = group(e)
	if to > 0 then
		e.active = true
	end
	self.fades[e.id] = { g = g, to = to, speed = speed or 4, e = e }
end

function Hud.show_now(self: any, e: Entity, on: boolean)
	local g = group(e)
	g.alpha = if on then 1 else 0
	e.active = on
	self.fades[e.id] = nil
end

-- ---------------------------------------------------------------------------------------
-- The round's HUD.

function Hud.build_play(self: any)
	local play = UI.element(self.canvas, { name = "Play", anchor = "stretch" })
	self.play = play
	-- Top left: the round.
	self.round_label = Theme.label(play, {
		name = "Round Label", anchor = "top_left", pivot = v2(0, 0), position = v2(64, 52), size = v2(600, 26),
		text = "ROUND 1 OF 5", align = "Left", effects = Theme.text_shadow(0.5),
	})
	self.round_name = Theme.text(play, {
		name = "Round Name", anchor = "top_left", pivot = v2(0, 0), position = v2(62, 80), size = v2(800, 64),
		text = "Warm-Up", font = Theme.SERIF_ITALIC, font_size = 50, align = "Left", effects = Theme.text_shadow(0.5),
	})
	-- Top right: the score and the best.
	Theme.label(play, {
		name = "Score Label", anchor = "top_right", pivot = v2(1, 0), position = v2(-64, 52), size = v2(400, 26),
		text = "SCORE", align = "Right", effects = Theme.text_shadow(0.5),
	})
	self.score = Theme.text(play, {
		name = "Score", anchor = "top_right", pivot = v2(1, 0), position = v2(-62, 74), size = v2(500, 90),
		text = "0", font = Theme.SERIF, font_size = 84, align = "Right", effects = Theme.text_shadow(0.5),
	})
	self.best = Theme.label(play, {
		name = "Best", anchor = "top_right", pivot = v2(1, 0), position = v2(-64, 170), size = v2(400, 24),
		text = "BEST 0", font_size = 16, align = "Right", alpha = 0.75, effects = Theme.text_shadow(0.5),
	})
	-- Bottom left: the balls left, a dot each.
	Theme.label(play, {
		name = "Balls Label", anchor = "bottom_left", pivot = v2(0, 1), position = v2(64, -96), size = v2(300, 24),
		text = "BALLS", align = "Left", effects = Theme.text_shadow(0.5),
	})
	self.ball_row = UI.element(play, { name = "Balls", anchor = "bottom_left", pivot = v2(0, 1), position = v2(64, -52), size = v2(400, 34) })
	self.ball_dots = {}
	for i = 1, 6 do
		local dot = UI.image(self.ball_row, {
			name = `Ball {i}`, anchor = "left", pivot = v2(0, 0.5), position = v2((i - 1) * 44, 0), size = v2(30, 30),
			color = CREAM, corner_radius = 15,
			effects = {
				shadow = true, shadow_color = vector.create(0, 0, 0), shadow_alpha = 0.4, shadow_offset = v2(0, 3), shadow_softness = 8,
				outline = true, outline_color = CREAM, outline_alpha = 0.9, outline_width = 2, outline_position = "Inside",
			},
		})
		-- The stitching: two red arcs.
		UI.line(dot, { name = "Seam L", anchor = "stretch", space = "Pixels", points = UI.arc(v2(-3, 15), 11, -50, 50, 10), width = 1.6, color = RED, round_caps = true })
		UI.line(dot, { name = "Seam R", anchor = "stretch", space = "Pixels", points = UI.arc(v2(33, 15), 11, 130, 230, 10), width = 1.6, color = RED, round_caps = true })
		table.insert(self.ball_dots, dot)
	end
	-- Bottom middle: how to play, until the first throw.
	self.help = Theme.label(play, {
		name = "Help", anchor = "bottom", pivot = v2(0.5, 1), position = v2(0, -56), size = v2(1200, 30),
		text = "AIM WITH THE MOUSE  ·  HOLD TO WIND UP  ·  RELEASE TO THROW", font_size = 17, alpha = 0.85,
		effects = Theme.text_shadow(0.6),
	})
	self:show_now(play, false)
end

function Hud.set_round(self: any, i: number, n: number, name: string)
	txt(self.round_label).text = `ROUND {i} OF {n}`
	txt(self.round_name).text = name
end

function Hud.set_score(self: any, score: number)
	txt(self.score).text = Theme.number(score)
	if score ~= self._shown_score then
		self._shown_score = score
		-- A little bump when it changes.
		self:anim(self.score, "bump", 0.35, v2(1, 0), v2(1, 0))
	end
end

function Hud.set_best(self: any, best: number)
	txt(self.best).text = "BEST " .. Theme.number(best)
end

function Hud.set_balls(self: any, left: number, total: number)
	for i, dot in self.ball_dots do
		dot.active = i <= total
		local img: any = dot:get_component("UI Image")
		local fx: any = dot:get_component("UI Effects")
		local full = i <= left
		img.alpha = if full then 1 else 0
		fx.shadow = full
		fx.outline_alpha = if full then 0.9 else 0.45
		for _, c in dot.children do
			c.active = full
		end
	end
end

function Hud.set_help(self: any, text: string?)
	if text then
		txt(self.help).text = text
		self:fade(self.help, 1, 3)
	else
		self:fade(self.help, 0, 1.5)
	end
end

-- ---------------------------------------------------------------------------------------
-- The title screen.

function Hud.build_title(self: any)
	local title = UI.element(self.canvas, { name = "Title", anchor = "stretch" })
	self.title = title
	-- A soft darkening at the bottom-left, under the words.
	UI.image(title, {
		name = "Shade", anchor = "stretch", color = INK, alpha = 0.6,
		effects = {
			gradient = true,
			gradient_kind = "Linear",
			gradient_angle = 0,
			gradient_colors = Maths.gradient({ { 0, vector.create(1, 1, 1), 0.5 }, { 0.4, vector.create(1, 1, 1), 0.1 }, { 0.65, vector.create(1, 1, 1), 0 } }),
		},
	})
	local block = UI.element(title, { name = "Block", anchor = "left", pivot = v2(0, 0.5), position = v2(150, 10), size = v2(1100, 600) })
	self.title_block = block
	Theme.label(block, {
		name = "Kicker", anchor = "top_left", pivot = v2(0, 0), position = v2(6, 40), size = v2(900, 28),
		text = "A BACKYARD FAIRGROUND GAME", font_size = 19, character_spacing = 42, align = "Left", color = GOLD,
		effects = Theme.text_shadow(0.5),
	})
	Theme.text(block, {
		name = "Tin Can", anchor = "top_left", pivot = v2(0, 0), position = v2(0, 76), size = v2(1100, 150),
		text = "Tin Can", font = Theme.SERIF, font_size = 156, align = "Left", effects = Theme.text_shadow(0.45),
	})
	Theme.text(block, {
		name = "Alley", anchor = "top_left", pivot = v2(0, 0), position = v2(0, 222), size = v2(1100, 150),
		text = "Alley", font = Theme.SERIF_ITALIC, font_size = 156, align = "Left", effects = Theme.text_shadow(0.45),
	})
	UI.image(block, { name = "Rule", anchor = "top_left", pivot = v2(0, 0), position = v2(8, 400), size = v2(120, 3), color = RED, corner_radius = 1.5 })
	Theme.text(block, {
		name = "Line", anchor = "top_left", pivot = v2(0, 0), position = v2(6, 420), size = v2(900, 40),
		text = "Five rounds. A handful of baseballs. Every tin off the shelf.", font = Theme.SERIF_ITALIC, font_size = 30,
		align = "Left", alpha = 0.92, effects = Theme.text_shadow(0.5),
	})
	self.title_press = Theme.label(block, {
		name = "Press", anchor = "top_left", pivot = v2(0, 0), position = v2(8, 500), size = v2(900, 30),
		text = "CLICK OR PRESS ENTER TO PLAY", font_size = 20, align = "Left", effects = Theme.text_shadow(0.6),
	})
	self.title_best = Theme.label(title, {
		name = "Best", anchor = "bottom_right", pivot = v2(1, 1), position = v2(-64, -52), size = v2(600, 26),
		text = "", font_size = 17, align = "Right", alpha = 0.85, effects = Theme.text_shadow(0.6),
	})
	self:show_now(title, false)
end

function Hud.show_title(self: any, best: number, stars: number)
	self:show_now(self.play, false)
	self:show_now(self.results, false)
	txt(self.title_best).text = if best > 0 then `BEST  {Theme.number(best)}   ·   {string.rep("★", stars)}{string.rep("☆", 3 - stars)}` else ""
	self:fade(self.title, 1, 1.2)
	self:anim(self.title_block, "slide", 1.2, v2(110, 10), v2(150, 10))
end

function Hud.hide_title(self: any)
	self:fade(self.title, 0, 3)
end

-- ---------------------------------------------------------------------------------------
-- Cards: the round's introduction, banners, the tally between rounds.

function Hud.build_cards(self: any)
	local intro = UI.element(self.canvas, { name = "Intro", anchor = "center", position = v2(0, -262), size = v2(1200, 300) })
	self.intro = intro
	self.intro_label = Theme.label(intro, {
		name = "Label", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 20), size = v2(800, 30),
		text = "ROUND 1", font_size = 22, character_spacing = 60, color = GOLD, effects = Theme.text_shadow(0.6),
	})
	self.intro_name = Theme.text(intro, {
		name = "Name", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 58), size = v2(1200, 130),
		text = "Warm-Up", font = Theme.SERIF, font_size = 118, effects = Theme.text_shadow(0.45),
	})
	UI.image(intro, { name = "Rule", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 196), size = v2(90, 3), color = RED, corner_radius = 1.5 })
	self.intro_line = Theme.text(intro, {
		name = "Line", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 214), size = v2(1200, 44),
		text = "", font = Theme.SERIF_ITALIC, font_size = 32, effects = Theme.text_shadow(0.55),
	})
	self:show_now(intro, false)

	-- A banner in the middle: "Stack cleared!".
	local banner = UI.element(self.canvas, { name = "Banner", anchor = "center", position = v2(0, -300), size = v2(1000, 120) })
	self.banner = banner
	self.banner_text = Theme.text(banner, {
		name = "Text", anchor = "top", pivot = v2(0.5, 0), size = v2(1000, 80),
		text = "", font = Theme.SERIF_ITALIC, font_size = 68, color = CREAM, effects = Theme.text_shadow(0.5),
	})
	self.banner_sub = Theme.label(banner, {
		name = "Sub", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 84), size = v2(1000, 28),
		text = "", font_size = 20, color = GOLD, effects = Theme.text_shadow(0.6),
	})
	self:show_now(banner, false)

	-- The tally after a round.
	local tally = Theme.panel(self.canvas, { name = "Tally", anchor = "center", size = v2(760, 560) })
	self.tally = tally
	self.tally_title = Theme.label(tally, {
		name = "Title", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 56), size = v2(700, 30),
		text = "ROUND CLEARED", font_size = 22, character_spacing = 50, color = GOLD,
	})
	self.tally_name = Theme.text(tally, {
		name = "Name", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 92), size = v2(700, 80),
		text = "", font = Theme.SERIF, font_size = 66,
	})
	self.tally_rows = {}
	for i = 1, 5 do
		local row = UI.element(tally, { name = `Row {i}`, anchor = "top", pivot = v2(0.5, 0), position = v2(0, 196 + (i - 1) * 50), size = v2(600, 44) })
		Theme.text(row, { name = "What", anchor = "left", pivot = v2(0, 0.5), size = v2(420, 44), text = "", font = Theme.SANS, font_size = 26, align = "Left", alpha = 0.85 })
		Theme.text(row, { name = "Points", anchor = "right", pivot = v2(1, 0.5), size = v2(200, 44), text = "", font = Theme.SANS_BOLD, font_size = 26, align = "Right" })
		table.insert(self.tally_rows, row)
	end
	UI.image(tally, { name = "Rule", anchor = "bottom", pivot = v2(0.5, 1), position = v2(0, -118), size = v2(600, 2), color = CREAM, alpha = 0.2 })
	Theme.label(tally, { name = "Total Label", anchor = "bottom_left", pivot = v2(0, 1), position = v2(80, -56), size = v2(300, 50), text = "ROUND TOTAL", font_size = 18, align = "Left" })
	self.tally_total = Theme.text(tally, {
		name = "Total", anchor = "bottom_right", pivot = v2(1, 1), position = v2(-80, -46), size = v2(400, 64),
		text = "", font = Theme.SERIF, font_size = 60, align = "Right", color = GOLD,
	})
	self:show_now(tally, false)
end

function Hud.show_intro(self: any, i: number, n: number, name: string, line: string)
	txt(self.intro_label).text = if i == n then "FINAL ROUND" else `ROUND {i}`
	txt(self.intro_name).text = name
	txt(self.intro_line).text = line
	self:fade(self.intro, 1, 3)
	self:anim(self.intro, "slide", 0.7, v2(0, -238), v2(0, -262))
end

function Hud.hide_intro(self: any)
	self:fade(self.intro, 0, 2.5)
end

function Hud.show_banner(self: any, text: string, sub: string)
	txt(self.banner_text).text = text
	txt(self.banner_sub).text = sub
	self:show_now(self.banner, true)
	self:anim(self.banner, "pop", 0.45, v2(0, -280), v2(0, -300))
	self._banner_until = Time.unscaled_time + 1.6
end

function Hud.show_tally(self: any, title: string, name: string, rows: { { string } }, total: number)
	txt(self.tally_title).text = title
	txt(self.tally_name).text = name
	for i, row in self.tally_rows do
		local r = rows[i]
		row.active = r ~= nil
		if r then
			txt(row:find("What") :: Entity).text = r[1]
			txt(row:find("Points") :: Entity).text = r[2]
		end
	end
	txt(self.tally_total).text = "+" .. Theme.number(total)
	self:fade(self.tally, 1, 4)
	self:anim(self.tally, "slide", 0.5, v2(0, 30), v2(0, 0))
end

function Hud.hide_tally(self: any)
	self:fade(self.tally, 0, 4)
end

-- A "+100" rising from where a tin was, in screen points.
function Hud.popup(self: any, at: vector, text: string, color: vector?, size: number?)
	local scale = Screen.height / 1080
	local p = v2(at.x / scale, at.y / scale)
	local e = Theme.text(self.popups, {
		name = "Popup", anchor = "top_left", pivot = v2(0.5, 0.5), position = p, size = v2(300, 60),
		text = text, font = Theme.SERIF, font_size = size or 44, color = color or CREAM, effects = Theme.text_shadow(0.55),
	})
	self:anim(e, "float", 1.1, p, p - v2(0, 70))
end

-- ---------------------------------------------------------------------------------------
-- Results.

function Hud.build_results(self: any)
	local results = UI.element(self.canvas, { name = "Results", anchor = "stretch" })
	self.results = results
	UI.image(results, {
		name = "Shade", anchor = "stretch", color = INK, alpha = 0.25, raycast_target = true,
		effects = { background_blur = "Blur", blur_radius = 10, backdrop_saturation = 1 },
	})
	local panel = Theme.panel(results, { name = "Panel", anchor = "center", size = v2(860, 860), raycast_target = true })
	self.results_panel = panel
	Theme.label(panel, {
		name = "Kicker", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 58), size = v2(700, 30),
		text = "AN AFTERNOON'S WORK", font_size = 20, character_spacing = 50, color = GOLD,
	})
	Theme.text(panel, {
		name = "Title", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 92), size = v2(760, 90),
		text = "The Final Tally", font = Theme.SERIF, font_size = 74,
	})
	-- Three stars, drawn as outlines, filled one by one.
	self.stars = {}
	for i = 1, 3 do
		local s = UI.element(panel, { name = `Star {i}`, anchor = "top", pivot = v2(0.5, 0), position = v2((i - 2) * 120, 196), size = v2(110, 110) })
		local outline = UI.line(s, {
			name = "Outline", anchor = "stretch", space = "Pixels", points = Theme.star(v2(55, 58), 50), closed = true,
			width = 2.5, color = CREAM, alpha = 0.45, round_caps = true,
		})
		local fill = UI.line(s, {
			name = "Fill", anchor = "stretch", space = "Pixels", points = Theme.star(v2(55, 58), 50), closed = true,
			width = 2.5, color = GOLD, fill = "Inside", fill_color = GOLD, fill_alpha = 1,
		})
		fill.active = false
		table.insert(self.stars, { e = s, outline = outline, fill = fill, base = v2((i - 2) * 120, 196) })
	end
	self.results_total = Theme.text(panel, {
		name = "Total", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 316), size = v2(760, 120),
		text = "0", font = Theme.SERIF, font_size = 120,
	})
	self.results_best = Theme.label(panel, {
		name = "Best", anchor = "top", pivot = v2(0.5, 0), position = v2(0, 440), size = v2(760, 28),
		text = "", font_size = 18, color = GOLD,
	})
	self.results_rows = {}
	for i = 1, 5 do
		local row = UI.element(panel, { name = `Round {i}`, anchor = "top", pivot = v2(0.5, 0), position = v2(0, 488 + (i - 1) * 40), size = v2(620, 36) })
		Theme.text(row, { name = "What", anchor = "left", pivot = v2(0, 0.5), size = v2(460, 36), text = "", font = Theme.SERIF_ITALIC, font_size = 28, align = "Left", alpha = 0.9 })
		Theme.text(row, { name = "Points", anchor = "right", pivot = v2(1, 0.5), size = v2(200, 36), text = "", font = Theme.SANS_BOLD, font_size = 24, align = "Right", alpha = 0.9 })
		table.insert(self.results_rows, row)
	end
	self.again = Theme.button(panel, {
		name = "Play Again", anchor = "bottom", pivot = v2(1, 1), position = v2(-12, -54), size = v2(300, 64),
		on_click = function()
			if self.on_again then
				self.on_again()
			end
		end,
	}, "PLAY AGAIN", CREAM, INK)
	self.quit = Theme.button(panel, {
		name = "Quit", anchor = "bottom", pivot = v2(0, 1), position = v2(12, -54), size = v2(300, 64),
		on_click = function()
			if self.on_quit then
				self.on_quit()
			end
		end,
	}, "QUIT", RED, CREAM)
	self:show_now(results, false)
end

-- `rounds`: each round's name and score; stars appear one by one (`star_sound` each).
function Hud.show_results(self: any, total: number, stars: number, best: number, new_best: boolean, rounds: { { any } })
	self:fade(self.play, 0, 3)
	for i, row in self.results_rows do
		local r = rounds[i]
		row.active = r ~= nil
		if r then
			txt(row:find("What") :: Entity).text = r[1]
			txt(row:find("Points") :: Entity).text = Theme.number(r[2])
		end
	end
	for _, s in self.stars do
		s.fill.active = false
	end
	self._total_target = total
	self._total_shown = 0
	self._stars_to_show = stars
	self._stars_shown = 0
	self._results_t = 0
	txt(self.results_total).text = "0"
	txt(self.results_best).text = if new_best then "A NEW BEST SCORE" else "BEST  " .. Theme.number(best)
	self:fade(self.results, 1, 3)
	self:anim(self.results_panel, "slide", 0.6, v2(0, 40), v2(0, 0))
	UI.focus(self.again)
end

function Hud.hide_results(self: any)
	self:fade(self.results, 0, 4)
	UI.focus(nil)
end

-- ---------------------------------------------------------------------------------------
-- Animation.

function Hud.anim(self: any, e: Entity, kind: string, dur: number, from: vector, to: vector)
	for i = #self.anims, 1, -1 do
		if self.anims[i].e == e and self.anims[i].kind == kind then
			table.remove(self.anims, i)
		end
	end
	table.insert(self.anims, { e = e, t = 0, dur = dur, kind = kind, from = from, to = to, comp = rect(e) })
end

-- Returns how many stars came out this frame (the game rings a bell for each).
function Hud.update(self: any, dt: number): number
	-- Fades.
	for id, f in self.fades do
		local a = f.g.alpha
		local step = f.speed * dt
		if a < f.to then
			a = math.min(f.to, a + step)
		else
			a = math.max(f.to, a - step)
		end
		f.g.alpha = a
		if a == f.to then
			if a == 0 then
				(f :: any).e.active = false
			end
			self.fades[id] = nil
		end
	end
	-- Moves.
	for i = #self.anims, 1, -1 do
		local a = self.anims[i]
		if not a.e.exists then
			table.remove(self.anims, i)
			continue
		end
		a.t += dt
		local k = math.clamp(a.t / a.dur, 0, 1)
		if a.kind == "slide" then
			a.comp.position = a.from + (a.to - a.from) * Theme.ease_out(k)
		elseif a.kind == "pop" then
			local e = Theme.ease_out(k)
			a.comp.position = a.from + (a.to - a.from) * e
			group(a.e).alpha = math.min(1, k * 3)
		elseif a.kind == "float" then
			a.comp.position = a.from + (a.to - a.from) * Theme.ease_out(k)
			local t: any = txt(a.e)
			t.alpha = if k < 0.6 then 1 else 1 - (k - 0.6) / 0.4
			if k >= 1 then
				a.e:destroy()
			end
		elseif a.kind == "bump" then
			local s = 1 + math.sin(k * math.pi) * 0.12
			txt(a.e).font_size = 84 * s
		end
		if k >= 1 then
			table.remove(self.anims, i)
		end
	end
	-- The banner leaves after a moment.
	if self._banner_until and Time.unscaled_time > self._banner_until then
		self._banner_until = nil
		self:fade(self.banner, 0, 3)
	end
	-- The title's prompt breathes.
	if self.title.active then
		txt(self.title_press).alpha = 0.55 + 0.45 * math.sin(Time.unscaled_time * 3)
	end
	-- Results: the total counts up, then the stars come out.
	local new_stars = 0
	if self.results.active and self._total_target then
		self._results_t += dt
		local k = math.clamp((self._results_t - 0.4) / 1.4, 0, 1)
		self._total_shown = self._total_target * Theme.ease_out(k)
		txt(self.results_total).text = Theme.number(self._total_shown)
		if k >= 1 and self._stars_shown < self._stars_to_show then
			local due = math.floor((self._results_t - 1.9) / 0.45) + 1
			while self._stars_shown < math.min(due, self._stars_to_show) do
				self._stars_shown += 1
				local s = self.stars[self._stars_shown]
				s.fill.active = true
				self:anim(s.e, "slide", 0.35, s.base - v2(0, 16), s.base)
				new_stars += 1
			end
		end
	end
	return new_stars
end

return Hud
