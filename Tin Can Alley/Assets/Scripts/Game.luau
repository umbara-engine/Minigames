--!strict
-- Tin Can Alley: the game's flow. The title (the camera drifting round the shelf), then five
-- rounds, each with its stacks of tins and its handful of balls, then the results with their
-- stars and the best score (kept with `Save`).
--
-- Scoring, as it happens: each tin knocked down is worth its points (more for the small and
-- the heavy ones), knocked clean off its stand 50 more, a whole stack down 250, and a round
-- cleared with balls to spare 150 for each. When only one tin is left standing and it starts
-- to go, time slows down to watch it fall.
local Theme = require("./Theme")
local Rounds = require("./Rounds")
local Hud = require("./Hud")

local Game = GameScript()

Game.tin = Prefab()
Game.cleaner = Prefab()
Game.polish = Prefab()
Game.oil = Prefab()
Game.volume = Entity("Volume")
Game.tray = Entity("Slider")
Game.sfx_stack = AudioClip()
Game.sfx_round = AudioClip()
Game.sfx_star = AudioClip()
Game.sfx_best = AudioClip()
Game.sfx_start = AudioClip()
Game.sfx_miss = AudioClip()
Game.sfx_tick = AudioClip()
Game.ambience = Entity("AudioSource")
Game.start_round = Field(1, { tooltip = "For testing: the round a game starts at." })
Game.autostart = Field(false, { tooltip = "For testing: skip the title." })

local CLEAN_OFF = 50
local STACK = 250
local SPARE = 150
local SAVE_BEST = "best"
local SAVE_STARS = "best_stars"

-- Where the thrower stands, and where it looks.
local PLAY_POS = vector.create(0, 1.36, 0.45)

type TinRec = { e: Entity, can: any, stack: number, down: boolean, off: boolean }

function Game:start()
	self._hud = Hud.new()
	self._hud.on_again = function()
		self:play_again()
	end
	self._hud.on_quit = function()
		App.quit()
	end
	self._cam = Camera.main() :: Entity
	self._camera = self._cam:get_component("Camera")
	self._thrower = self._cam:get_component("Thrower")
	self._tins = {} :: { TinRec }
	self._balls = {} :: { Entity }
	self._state = "none"
	self._t = 0
	self._fov = 34
	self._focus = 3.9
	self._slowmo = 0
	self._best = Save.get(SAVE_BEST, 0) :: number
	self._best_stars = Save.get(SAVE_STARS, 0) :: number
	self._hud:set_best(self._best)
	self._title_angle = 0
	if self.autostart then
		self:new_game()
	else
		self:title()
	end
end

-- ---------------------------------------------------------------------------------------
-- Tins.

local KINDS = {
	tin = { width = 0.131, height = 0.151 },
	cleaner = { width = 0.094, height = 0.130 },
	polish = { width = 0.076, height = 0.170 },
	oil = { width = 0.12, height = 0.200 },
}

function Game:prefab(kind: string): any
	if kind == "cleaner" then
		return self.cleaner
	elseif kind == "polish" then
		return self.polish
	elseif kind == "oil" then
		return self.oil
	end
	return self.tin
end

function Game:clear_tins()
	for _, t in self._tins do
		if t.e.exists then
			t.e:destroy()
		end
	end
	self._tins = {}
	for _, b in self._balls do
		if b.exists then
			b:destroy()
		end
	end
	self._balls = {}
end

-- Builds a round's stacks: rows from the bottom up, each centred, all spaced as the bottom
-- row is so every tin sits across the gap below it.
function Game:spawn_stacks(round: Rounds.Round)
	self:clear_tins()
	self._stacks = {} :: { { total: number, cleared: boolean } }
	for si, stack in round.stacks do
		local spot = Scene.find(stack.spot)
		if not spot then
			Log.warn("no spot " .. stack.spot)
			continue
		end
		local base = spot.transform.world_position
		local right = spot.transform.right
		local yaw = spot.transform.world_rotation.y
		local spacing = 0
		for _, kind in stack.rows[1] do
			spacing = math.max(spacing, KINDS[kind].width)
		end
		spacing += 0.005
		local y = base.y + 0.002
		local count = 0
		for _, row in stack.rows do
			local h = 0
			for i, kind in row do
				local offset = stack.x + (i - (#row + 1) / 2) * spacing
				local pos = base + right * offset + vector.create(0, y - base.y, 0)
				local rot = vector.create(0, yaw + math.random() * 360, 0)
				if kind == "oil" then
					rot = vector.create(0, yaw + 90 + (math.random() - 0.5) * 16, 0)
				end
				local e = Scene.instantiate(self:prefab(kind), pos, rot)
				if e then
					local can = e:get_component("Can")
					if can then
						can:setup(base.y)
					end
					table.insert(self._tins, { e = e, can = can, stack = si, down = false, off = false })
					count += 1
				end
				h = math.max(h, KINDS[kind].height)
			end
			y += h + 0.002
		end
		table.insert(self._stacks, { total = count, cleared = false })
	end
end

function Game:standing(): number
	local n = 0
	for _, t in self._tins do
		if not t.down then
			n += 1
		end
	end
	return n
end

function Game:anything_moving(): boolean
	for _, t in self._tins do
		if t.e.exists and t.can and t.can:is_moving() then
			return true
		end
	end
	return false
end

-- ---------------------------------------------------------------------------------------
-- The flow.

function Game:title()
	self._state = "title"
	self._t = 0
	self._thrower.armed = false
	self:spawn_stacks(Rounds[1])
	self:set_tray(false)
	self._hud:show_title(self._best, self._best_stars)
	self._focus = 2.4
	self._fov = 30
end

function Game:new_game()
	self._round = math.clamp(self.start_round, 1, #Rounds)
	self._score = 0
	self._round_scores = {} :: { { any } }
	self._first_throw_done = false
	self._hud:set_score(0)
	self._hud:hide_title()
	self._hud:fade(self._hud.play, 1, 2)
	self._hud:set_help("AIM WITH THE MOUSE  ·  HOLD TO WIND UP  ·  RELEASE TO THROW")
	self._from_pos = self._cam.transform.world_position
	self._from_rot = self._cam.transform.world_quaternion
	self:begin_round()
end

function Game:play_again()
	if self._state ~= "results" then
		return
	end
	Audio.play_clip(self.sfx_start, 0.6)
	self._hud:hide_results()
	self:new_game()
end

function Game:set_tray(on: boolean)
	local tray = self.tray :: Entity?
	if not tray then
		return
	end
	tray.active = on
	local slider = tray:get_component("Slider")
	if slider then
		slider:set_moving(false)
	end
end

function Game:look_target(round: Rounds.Round): vector
	local sum = vector.zero
	local n = 0
	for _, s in round.stacks do
		local spot = Scene.find(s.spot)
		if spot then
			sum += spot.transform.world_position + spot.transform.right * s.x
			n += 1
		end
	end
	local c = if n > 0 then sum / n else vector.create(0, 0.8, -3.5)
	return c + vector.create(0, 0.18, 0)
end

function Game:begin_round()
	local round = Rounds[self._round]
	self._state = "intro"
	self._t = 0
	self._balls_left = round.balls
	self._throws = 0
	self._round_points = 0
	self._counts = { down = 0, off = 0, stacks = 0 }
	self._slowmo_used = false
	self._last_ball = nil :: Entity?
	self._last_throw_at = -10
	self._end_wait = 0
	self:set_tray(round.tray)
	self:spawn_stacks(round)
	self._hud:set_round(self._round, #Rounds, round.name)
	self._hud:set_balls(round.balls, round.balls)
	self._hud:show_intro(self._round, #Rounds, round.name, round.line)
	self._fov = round.fov
	self._focus = round.focus
	self._look = self:look_target(round)
	self._thrower.target_z = self._look.z
	-- The camera's way from where it is to the throwing line.
	self._from_pos = self._cam.transform.world_position
	self._from_rot = self._cam.transform.world_quaternion
	Audio.play_clip(self.sfx_round, 0.5)
	Log.info(`round {self._round}: {round.name}, {#self._tins} tins, {round.balls} balls`)
end

function Game:on_throw(ball: Entity)
	if self._state ~= "play" then
		return
	end
	self._balls_left -= 1
	self._throws += 1
	self._last_ball = ball
	self._last_throw_at = Time.time
	table.insert(self._balls, ball)
	self._hud:set_balls(self._balls_left, Rounds[self._round].balls)
	if not self._first_throw_done then
		self._first_throw_done = true
		self._hud:set_help(nil)
	end
	self._thrower.armed = false
end

function Game:add_points(n: number)
	self._score += n
	self._round_points += n
	self._hud:set_score(self._score)
end

-- Tins going down, off, stacks cleared: points as they happen.
function Game:score_tins()
	local round = Rounds[self._round]
	for _, t in self._tins do
		if not t.e.exists or not t.can then
			continue
		end
		local p = t.e.transform.world_position + vector.create(0, 0.12, 0)
		if not t.down and t.can:is_down() then
			t.down = true
			self._counts.down += 1
			local pts = t.can.points or 100
			self:add_points(pts)
			Log.info(`down: {t.e.name} +{pts} (score {self._score})`)
			local sp = Camera.world_to_screen(p)
			if sp then
				self._hud:popup(sp, "+" .. tostring(pts))
			end
		end
		if t.down and not t.off and t.can:is_off() then
			t.off = true
			self._counts.off += 1
			self:add_points(CLEAN_OFF)
			local sp = Camera.world_to_screen(p)
			if sp then
				self._hud:popup(sp + vector.create(0, -40, 0), "+" .. CLEAN_OFF, Theme.GOLD, 32)
			end
		end
	end
	for si, s in self._stacks do
		if not s.cleared then
			local all = true
			for _, t in self._tins do
				if t.stack == si and not t.down then
					all = false
				end
			end
			if all then
				s.cleared = true
				self._counts.stacks += 1
				self:add_points(STACK)
				local last = self:standing() == 0
				self._hud:show_banner(if last and #self._stacks == 1 then "Clean sweep!" elseif last then "All down!" else "Stack cleared!", "+" .. STACK)
				Audio.play_clip(self.sfx_stack, 0.7)
				Log.info(`stack {si} cleared ({round.name})`)
			end
		end
	end
end

-- The last tin standing starts to go: slow motion, the camera leaning in, the sound muffled.
function Game:watch_slowmo(udt: number)
	if self._slowmo > 0 then
		self._slowmo -= udt
		local last_down = self:standing() == 0
		if self._slowmo <= 0 or (last_down and self._slowmo > 0.5 and self._slowmo_down_at and Time.unscaled_time - self._slowmo_down_at > 0.6) then
			self._slowmo = 0
			Time.time_scale = 1
			Audio.clear_bus_filter("effects", 0.4)
			self._fov_kick = 0
		elseif last_down and not self._slowmo_down_at then
			self._slowmo_down_at = Time.unscaled_time
		end
		return
	end
	if self._slowmo_used or #self._tins < 2 then
		return
	end
	if self:standing() ~= 1 then
		return
	end
	for _, t in self._tins do
		if not t.down and t.can and t.can:is_moving() then
			local v = t.e.rigidbody.velocity
			local w = t.e.rigidbody.angular_velocity
			if vector.magnitude(v) > 0.5 or vector.magnitude(w) > 3 then
				self._slowmo_used = true
				self._slowmo = 1.8
				self._slowmo_down_at = nil
				self._slowmo_target = t.e
				Time.time_scale = 0.22
				Audio.set_bus_filter("effects", "lowpass", 900, 0.15)
				self._fov_kick = -5
				Log.info("slow motion: the last tin")
			end
		end
	end
end

function Game:finish_round()
	local round = Rounds[self._round]
	local cleared = self:standing() == 0
	local spare = if cleared then self._balls_left else 0
	if spare > 0 then
		self:add_points(spare * SPARE)
	end
	local rows = {
		{ `Tins down  {self._counts.down} / {#self._tins}`, "" },
		{ `Knocked clean off  ×{self._counts.off}`, "+" .. Theme.number(self._counts.off * CLEAN_OFF) },
		{ `Stacks cleared  ×{self._counts.stacks}`, "+" .. Theme.number(self._counts.stacks * STACK) },
	}
	local tins_points = self._round_points - self._counts.off * CLEAN_OFF - self._counts.stacks * STACK - spare * SPARE
	rows[1][2] = "+" .. Theme.number(tins_points)
	if spare > 0 then
		table.insert(rows, { `Balls to spare  ×{spare}`, "+" .. Theme.number(spare * SPARE) })
	end
	table.insert(self._round_scores, { round.name, self._round_points })
	self._hud:show_tally(if cleared then "ROUND CLEARED" else "OUT OF BALLS", round.name, rows, self._round_points)
	Audio.play_clip(if cleared then self.sfx_best else self.sfx_miss, 0.55)
	self._state = "tally"
	self._t = 0
	self._thrower.armed = false
	Log.info(`round {self._round} over: {self._counts.down}/{#self._tins} down, {self._counts.off} off, {self._counts.stacks} stacks, spare {spare}, round {self._round_points}, total {self._score}`)
end

-- The most a game could score (for the stars): every tin down and off, every stack, and a
-- ball to spare in each round.
function Game:par(): number
	local par = 0
	local points = { tin = 100, cleaner = 120, polish = 150, oil = 200 }
	for _, r in Rounds do
		for _, s in r.stacks do
			par += STACK
			for _, row in s.rows do
				for _, kind in row do
					par += points[kind] + CLEAN_OFF * 0.5
				end
			end
		end
		par += SPARE
	end
	return par
end

function Game:results()
	self._state = "results"
	self._t = 0
	self._thrower.armed = false
	local par = self:par()
	local share = self._score / par
	local stars = if share >= 0.8 then 3 elseif share >= 0.55 then 2 elseif share >= 0.3 then 1 else 0
	local new_best = self._score > self._best
	if new_best then
		self._best = self._score
		Save.set(SAVE_BEST, self._best)
	end
	if stars > self._best_stars then
		self._best_stars = stars
		Save.set(SAVE_STARS, stars)
	end
	Save.write()
	self._hud:set_best(self._best)
	self._hud:show_results(self._score, stars, self._best, new_best, self._round_scores)
	self._new_best = new_best
	Log.info(`results: {self._score} of par {math.floor(par)}, {stars} stars, best {self._best}{if new_best then " (new)" else ""}`)
end

-- ---------------------------------------------------------------------------------------
-- Every frame.

function Game:pressed_any(): boolean
	return Input.pressed("Fire") or Input.pressed("Submit") or Input.key_pressed("space") or Input.gamepad_button_pressed("south")
end

function Game:update(dt: number)
	local paused = Time.time_scale == 0
	local udt = if paused then 0 else Time.unscaled_dt
	self._t += udt

	local stars = self._hud:update(Time.unscaled_dt)
	for _ = 1, stars do
		Audio.play_clip(self.sfx_star, 0.6, 1 + 0.12 * (self._hud._stars_shown - 1))
	end
	if paused then
		return
	end

	local state = self._state
	if state == "title" then
		if self._t > 0.6 and self:pressed_any() then
			Audio.play_clip(self.sfx_start, 0.6)
			self:new_game()
		end
	elseif state == "intro" then
		if self._t > 1.5 then
			self._hud:hide_intro()
		end
		if self._t > 1.9 then
			self._state = "play"
			self._t = 0
			if self._round == 5 then
				local tray = self.tray :: Entity?
				if tray then
					tray:get_component("Slider"):set_moving(true)
				end
			end
		end
	elseif state == "play" then
		self:score_tins()
		self:watch_slowmo(Time.unscaled_dt)
		local ball_age = Time.time - self._last_throw_at
		self._thrower.armed = self._balls_left > 0 and ball_age > 0.55 and self:standing() > 0
		if self:standing() == 0 then
			-- All down: a moment to watch them land (clean-offs still count), then the tally.
			self._end_wait += Time.dt
			if self._end_wait > 1.6 and self._slowmo <= 0 then
				self:finish_round()
			end
		elseif self._balls_left == 0 then
			if ball_age > 1.2 and not self:anything_moving() then
				self._end_wait += Time.dt
			else
				self._end_wait = 0
			end
			if (self._end_wait > 0.5 or ball_age > 6) and self._slowmo <= 0 then
				self:finish_round()
			end
		end
	elseif state == "tally" then
		self:score_tins()
		if (self._t > 1.0 and self:pressed_any()) or self._t > 4.5 then
			self._hud:hide_tally()
			Audio.play_clip(self.sfx_tick, 0.5)
			if self._round >= #Rounds then
				self:results()
			else
				self._round += 1
				self:begin_round()
			end
		end
	elseif state == "results" then
		if self._t > 1.5 and (Input.pressed("Submit") or Input.key_pressed("space")) and not UI.focused then
			self:play_again()
		end
	end
	self:move_camera(Time.unscaled_dt)
end

function Game:move_camera(udt: number)
	local cam = self._cam
	local tr = cam.transform
	local state = self._state
	local now = Time.unscaled_time
	if state == "title" then
		-- Drifting round the shelf, low, looking at the tins.
		self._title_angle += udt * 3.2
		local a = math.rad(28 + math.sin(math.rad(self._title_angle)) * 18)
		local center = vector.create(0, 0.95, -3.5)
		local pos = center + vector.create(math.sin(a) * 2.4, 0.12 + math.sin(now * 0.2) * 0.05, math.cos(a) * 2.4)
		tr.world_position = pos
		tr:look_at(center + vector.create(-0.25, 0.05, 0))
		self._focus = vector.magnitude(center - pos)
	else
		-- To the throwing line (eased in the round's first second), then a breath of sway.
		local look = self._look or vector.create(0, 0.95, -3.5)
		local want_rot = Quat.look_rotation(look - PLAY_POS)
		local k = if state == "intro" then Theme.ease_in_out(self._t / 1.3) else 1
		local sway = vector.create(math.sin(now * 0.7) * 0.004, math.sin(now * 1.1) * 0.003, 0)
		if k < 1 and self._from_pos then
			tr.world_position = self._from_pos + (PLAY_POS - self._from_pos) * k + sway
			tr.world_quaternion = Quat.slerp(self._from_rot, want_rot, k)
		else
			tr.world_position = PLAY_POS + sway
			local target_rot = want_rot
			-- Slow motion: turned a little towards the falling tin.
			if self._slowmo > 0 and self._slowmo_target and self._slowmo_target.exists then
				local towards = Quat.look_rotation(self._slowmo_target.transform.world_position - PLAY_POS)
				target_rot = Quat.slerp(want_rot, towards, 0.35)
			end
			tr.world_quaternion = Quat.slerp(tr.world_quaternion, target_rot, math.min(1, udt * 4))
		end
	end
	-- The lens: field of view and focus ease to what's wanted.
	local fov = self._fov + (self._fov_kick or 0)
	self._camera.field_of_view += (fov - self._camera.field_of_view) * math.min(1, udt * 3)
	local focus = self._focus
	if self._slowmo > 0 and self._slowmo_target and self._slowmo_target.exists then
		focus = vector.magnitude(self._slowmo_target.transform.world_position - tr.world_position)
	end
	local vol = self.volume :: Entity?
	if vol then
		local dof = vol.post_volume.depth_of_field
		dof.focus_distance += (focus - dof.focus_distance) * math.min(1, udt * 4)
	end
end

return Game
