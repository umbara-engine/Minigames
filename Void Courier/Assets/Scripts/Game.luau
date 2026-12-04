--!strict
-- Void Courier's rules: the title, the run, the crash and the results.
--
-- A run: the ship flies on through the belt, faster as it goes (and the belt thicker).
-- Distance scores (double while boosting); energy cells score and build the multiplier
-- (every third cell in a streak raises it, up to x8; the streak lasts four seconds after the
-- last cell or close call); passing a rock within a hair is a close call; a parcel is a big
-- bonus and mends a shield cell. Three hits and the run is over. The best score is saved.
local Game = GameScript()

Game.ship = Entity("Ship")
Game.belt = Entity("Belt")
Game.camera = Entity("CameraRig")
Game.volume = Entity("Volume")
Game.grid = Entity()
Game.speed_lines = Entity()
Game.ship_burst = Field(Entity(), { header = "Crash", tooltip = "Sparks when the ship blows up." })
Game.ship_flash = Entity()
Game.ship_chunks = Entity()

Game.pickup_sound = Field(AudioClip(), { header = "Sounds" })
Game.parcel_sound = AudioClip()
Game.hit_sound = AudioClip()
Game.explosion_sound = AudioClip()
Game.near_miss_sound = AudioClip()
Game.launch_sound = AudioClip()
Game.game_over_sound = AudioClip()
Game.blip_sound = AudioClip()

Game.max_shield = Field(3, { header = "Rules" })
Game.start_speed = 44.0
Game.top_speed = 118.0
Game.ramp_time = Field(85.0, { tooltip = "Seconds over which the speed climbs most of the way to the top." })
Game.combo_time = 4.0
Game.max_combo = 8

local CYAN = vector.create(0.3, 0.95, 1)
local MAGENTA = vector.create(1, 0.25, 0.8)
local GOLD = vector.create(1, 0.78, 0.25)
local RED = vector.create(1, 0.15, 0.25)
local BEST_KEY = "best_score"

function Game:start()
	self.state = "title"
	self._hud = self.entity:get_component("Hud")
	self._best = Save.get(BEST_KEY, 0) :: number
	self._ca = 0.0 -- chromatic aberration kick
	self._hurt = 0.0 -- red vignette
	self._state_t = 0.0
	if self._hud then
		self._hud:set_best(self._best)
	end
	self:to_title()
end

function Game:ship_script(): any
	return if self.ship then (self.ship :: Entity):get_component("Ship") else nil
end

function Game:belt_script(): any
	return if self.belt then (self.belt :: Entity):get_component("Belt") else nil
end

function Game:rig(): any
	return if self.camera then (self.camera :: Entity):get_component("CameraRig") else nil
end

function Game:to_title()
	self.state = "title"
	self._state_t = 0
	Time.time_scale = 1
	local ship = self:ship_script()
	if ship then
		ship:reset(0)
		ship:set_mode("idle")
		ship.speed = 30
	end
	local belt = self:belt_script()
	if belt then
		belt:reset(0)
		belt.difficulty = 0
		belt:set_mode("title")
	end
	local rig = self:rig()
	if rig then
		rig:set_mode("title")
	end
	if self._hud then
		self._hud:show("title")
		self._hud:set_best(self._best)
	end
	print("title")
end

function Game:launch()
	self.state = "run"
	self._state_t = 0
	self.run_time = 0.0
	self.score = 0.0
	self.distance = 0.0
	self.shield = self.max_shield
	self.combo = 1
	self.streak = 0
	self.combo_left = 0.0
	self.cells = 0
	self.parcels = 0
	self.near_misses = 0
	self.best_combo = 1
	local ship = self:ship_script()
	if ship then
		ship:set_mode("fly")
		ship.energy = 1
	end
	local belt = self:belt_script()
	if belt then
		belt:set_mode("run")
	end
	local rig = self:rig()
	if rig then
		rig:set_mode("run")
	end
	if self._hud then
		self._hud:show("run")
		self._hud:set_shield(self.shield)
		self._hud:set_combo(1, 0)
		self._hud:set_score(0)
		self._hud:center("LAUNCH", CYAN)
	end
	if self.launch_sound then
		Audio.play_clip(self.launch_sound, 0.8)
	end
	print("run started")
end

-- Restarting from the results: back to the start of the belt, straight into a run.
function Game:restart()
	local ship = self:ship_script()
	if ship then
		ship:reset(0)
		ship.speed = self.start_speed
	end
	local belt = self:belt_script()
	if belt then
		belt:reset(0)
		belt.difficulty = 0
	end
	Time.time_scale = 1
	self:launch()
end

function Game:on_button(label: string)
	if self.state ~= "over" then
		return
	end
	self:blip(1500)
	if label == "PLAY AGAIN" then
		self:restart()
	else
		self:to_title()
	end
end

function Game:blip(pitch: number)
	if self.blip_sound then
		Audio.play_clip(self.blip_sound, 0.35, 1, { pitch = pitch, hold = 0.03 })
	end
end

function Game:add_score(points: number)
	self.score += points
end

-- ---------------------------------------------------------------- events from the belt

function Game:keep_streak()
	self.combo_left = self.combo_time
end

function Game:on_cell(p: vector)
	if self.state ~= "run" then
		return
	end
	self.cells += 1
	self.streak += 1
	local before = self.combo
	self.combo = math.min(self.max_combo, 1 + math.floor(self.streak / 3))
	self.best_combo = math.max(self.best_combo, self.combo)
	self:keep_streak()
	local points = 25 * self.combo
	self:add_score(points)
	local ship = self:ship_script()
	if ship then
		ship.energy = math.min(1, ship.energy + 0.07)
	end
	if self.pickup_sound then
		Audio.play_clip(self.pickup_sound, 0.55, 1, { pitch = 1 + math.min(self.streak % 12, 11) * 0.06 })
	end
	if self._hud then
		self._hud:popup(`+{points}`, CYAN, 30, 0, 60)
		if self.combo > before then
			self._hud:center(`x{self.combo}`, MAGENTA)
		end
	end
end

function Game:on_parcel(p: vector)
	if self.state ~= "run" then
		return
	end
	self.parcels += 1
	local points = 500 * self.combo
	self:add_score(points)
	self:keep_streak()
	local mended = self.shield < self.max_shield
	if mended then
		self.shield += 1
	end
	if self.parcel_sound then
		Audio.play_clip(self.parcel_sound, 0.7)
	end
	if self._hud then
		self._hud:set_shield(self.shield)
		self._hud:center("PARCEL", GOLD)
		self._hud:popup(`+{points}` .. (if mended then "  SHIELD +1" else ""), GOLD, 40, 0, 40)
		self._hud:flash(GOLD, 0.35)
	end
	print(`parcel +{points}`)
end

function Game:on_near_miss(p: vector, dashing: boolean)
	if self.state ~= "run" then
		return
	end
	self.near_misses += 1
	local points = (if dashing then 100 else 50) * self.combo
	self:add_score(points)
	self:keep_streak()
	if self.near_miss_sound then
		Audio.play_clip(self.near_miss_sound, 0.6, 1, { pitch = 0.9 + math.random() * 0.25 })
	end
	if self._hud then
		self._hud:popup(`+{points}  {if dashing then "STYLISH" else "CLOSE CALL"}`, MAGENTA, 32, 0, -20)
	end
	local rig = self:rig()
	if rig then
		rig:shake(0.12)
	end
end

function Game:on_hit(kind: string)
	if self.state ~= "run" then
		return
	end
	self.shield -= 1
	self.streak = 0
	self.combo = 1
	self.combo_left = 0
	local ship = self:ship_script()
	local rig = self:rig()
	if rig then
		rig:shake(if self.shield <= 0 then 1 else 0.7)
	end
	Input.rumble(0.8, 0.5, 0.35)
	self._ca = 1
	self._hurt = 1
	if self._hud then
		self._hud:set_shield(math.max(self.shield, 0))
		self._hud:flash(RED, 0.9)
	end
	print(`hit by {kind}: shield {self.shield}`)
	if self.shield <= 0 then
		self:crash()
		return
	end
	if ship then
		ship:hurt(1.6)
	end
	if self.hit_sound then
		Audio.play_clip(self.hit_sound, 0.8)
	end
	if self._hud then
		self._hud:center(if self.shield == 1 then "SHIELD CRITICAL" else "SHIELD HIT", RED)
	end
end

-- ---------------------------------------------------------------- the crash

function Game:crash()
	self.state = "dying"
	self._state_t = 0
	local ship = self:ship_script()
	local pos = if self.ship then (self.ship :: Entity).transform.position else vector.zero
	if ship then
		ship:set_mode("dead")
	end
	for _, e in { self.ship_burst, self.ship_chunks } do
		if e then
			local fx = e :: Entity
			fx.transform.position = pos
			fx.particles:emit(if e == self.ship_burst then 220 else 70, { position = pos })
		end
	end
	if self.ship_flash then
		local fx = self.ship_flash :: Entity
		fx.transform.position = pos
		fx.particles:emit(6, { position = pos })
	end
	local belt = self:belt_script()
	if belt then
		belt:clear_around(pos, 9)
	end
	if self.explosion_sound then
		Audio.play_clip(self.explosion_sound, 1)
	end
	Input.rumble(1, 1, 0.8)
	if self._hud then
		self._hud:center("", RED)
		self._hud:flash(vector.create(1, 0.6, 0.9), 1)
	end
	-- A moment of slow motion as it breaks up.
	Time.time_scale = 0.3
	self:start_coroutine(function()
		wait_realtime(0.75)
		if self.state == "dying" then
			Time.time_scale = 1
		end
	end)
	print(`crashed at {math.floor(self.distance)} m`)
end

function Game:finish()
	self.state = "over"
	self._state_t = 0
	local score = math.floor(self.score)
	local new_best = score > self._best
	if new_best then
		self._best = score
		Save.set(BEST_KEY, score)
		Save.write()
	end
	if self.game_over_sound then
		Audio.play_clip(self.game_over_sound, 0.7)
	end
	if self._hud then
		self._hud:show("over")
		self._hud:set_best(self._best)
		self._hud:show_results(score, self._best, new_best, {
			string.format("%.2f KM", self.distance / 1000),
			tostring(self.cells),
			tostring(self.parcels),
			tostring(self.near_misses),
			`x{self.best_combo}`,
		})
	end
	print(`game over: score {score} best {self._best}{if new_best then " (new best)" else ""} cells {self.cells} parcels {self.parcels} close calls {self.near_misses}`)
end

-- ---------------------------------------------------------------- every frame

function Game:update(dt: number)
	self._state_t += Time.unscaled_dt
	local ship = self:ship_script()
	local belt = self:belt_script()

	if self.state == "title" then
		local menu: any = Scene.find_object("PauseMenu")
		local paused = menu ~= nil and (menu:is_open() or menu:just_closed())
		if self._state_t > 0.4 and not paused and (Input.pressed("Submit") or Input.pressed("Boost")) then
			self:restart()
		end
	elseif self.state == "run" and ship then
		self.run_time += dt
		local t = self.run_time
		local f = 1 - math.exp(-t / self.ramp_time)
		ship.speed = self.start_speed + (self.top_speed - self.start_speed) * f
		if belt then
			belt.difficulty = math.clamp(t / 170, 0, 1)
		end
		local ds = ship.actual_speed * dt
		self.distance += ds
		self:add_score(ds * (if ship.boosting then 2 else 1) * 0.5)
		-- The streak runs out.
		if self.combo_left > 0 then
			self.combo_left -= dt
			if self.combo_left <= 0 then
				self.combo_left = 0
				if self.combo > 1 and self._hud then
					self._hud:popup("MULTIPLIER LOST", vector.create(0.6, 0.6, 0.7), 26, 0, 110)
				end
				self.combo = 1
				self.streak = 0
			end
		end
		if self._hud then
			self._hud:set_score(self.score)
			self._hud:set_combo(self.combo, self.combo_left / self.combo_time)
			self._hud:set_energy(ship.energy, ship.boosting)
			self._hud:set_speed(ship.actual_speed, ship.boosting)
			self._hud:set_dash(ship:dash_ready())
			self._hud:set_distance(self.distance)
		end
		if Time.frame % 120 == 0 then
			print(string.format("t %.0fs  speed %.0f  score %d  shield %d  x%d", t, ship.actual_speed, math.floor(self.score), self.shield, self.combo))
		end
	elseif self.state == "dying" and ship then
		ship.speed = Maths.move_towards(ship.speed, 0, dt * 120)
		if self._state_t > 2.2 then
			self:finish()
		end
	elseif self.state == "over" and ship then
		ship.speed = 0
	end

	self:update_look(dt)
end

-- The grid under the lane, the music and the post-processing following the action.
function Game:update_look(dt: number)
	local ship = self:ship_script()
	local rdt = Time.unscaled_dt
	if self.grid and self.ship then
		local grid = self.grid :: Entity
		local z = (self.ship :: Entity).transform.position.z
		grid.transform.position = vector.create(0, -16, z - 220)
	end
	local boost = if ship then ship.boost_amount else 0
	if self.speed_lines then
		local speed = if ship then ship.actual_speed else 0
		local p = (self.speed_lines :: Entity).particles
		p.rate = if self.state == "over" then 0 else math.clamp((speed - 25) * 1.2, 0, 140) + boost * 160
	end
	local drive = if self.state == "run" then 1 elseif self.state == "dying" then 0.4 else 0.15
	local music = self.entity.audio
	if music then
		music:set("drive", drive)
	end
	self._ca = math.max(0, self._ca - rdt * 2.2)
	self._hurt = math.max(0, self._hurt - rdt * 1.6)
	if self.volume then
		local post: any = (self.volume :: Entity).post_volume
		if post then
			post.chromatic_aberration.intensity = 0.08 + boost * 0.25 + self._ca * 0.9
			local h = self._hurt
			post.vignette.intensity = 0.38 + boost * 0.12 + h * 0.25
			post.vignette.color = vector.create(0.35 * h, 0.02 * h, 0.12 * h + 0.06 * boost)
			post.bloom.intensity = 0.85 + boost * 0.35
		end
	end
end

return Game
