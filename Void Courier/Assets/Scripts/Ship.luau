--!strict
-- The courier's ship. It flies along -Z at the speed the Game gives it (times its boost) and
-- slides across the lane with Move (WASD, the arrows, the left stick or the d-pad), banking
-- into the turn. Boost (Space, A, RT) burns energy for speed and double points; Dash (Shift,
-- X, a shoulder) throws it into a barrel roll sideways, untouchable while it rolls.
--
-- Modes: "idle" (the title: it cruises by itself, bobbing), "fly" (the player has it) and
-- "dead" (blown apart: hidden, its trails and exhaust out).
local Ship = GameScript()

Ship.model = Entity()
Ship.exhaust_left = Entity()
Ship.exhaust_right = Entity()
Ship.trail_left = Entity()
Ship.trail_right = Entity()
Ship.engine_light = Entity()
Ship.shield = Entity()

Ship.half_width = Field(11.0, { header = "Lane", tooltip = "Meters it can slide either side of the lane's middle." })
Ship.half_height = Field(6.0, { tooltip = "Meters it can rise or sink from the middle." })
Ship.lateral_speed = Field(22.0, { header = "Handling", tooltip = "Meters a second across the lane." })
Ship.response = Field(0.12, { tooltip = "Seconds it takes to reach the speed the stick asks for." })
Ship.boost_factor = Field(0.6, { tooltip = "Extra speed while boosting (0.6: 60 % faster)." })
Ship.boost_drain = Field(0.32, { tooltip = "Energy a second while boosting (1 is a full tank)." })
Ship.energy_regen = Field(0.035, { tooltip = "Energy a second while not boosting." })
Ship.dash_speed = Field(30.0, { tooltip = "Sideways speed a dash starts with." })
Ship.dash_time = Field(0.42, { tooltip = "Seconds a roll lasts (and the ship can't be hit)." })
Ship.dash_cooldown = Field(0.9, { tooltip = "Seconds before it can dash again." })
Ship.dash_sound = AudioClip()
Ship.autopilot = Field(false, { tooltip = "The demo pilot flies (F9 toggles it in a run): for testing.", hide = true })
Ship.boost_sound = AudioClip()

local CYAN = vector.create(0.25, 0.95, 1)
local HOT = vector.create(1, 0.35, 0.95)

function Ship:init()
	self.mode = "idle"
	self.speed = 30.0 -- forward meters a second, before the boost
	self.actual_speed = 30.0
	self.energy = 1.0
	self.boosting = false
	self.boost_amount = 0.0
	self._vel = vector.create(0, 0, 0)
	self._lane = vector.create(0, 0, 0) -- x, y across the lane
	self._dash_t = 0.0
	self._dash_dir = 1
	self._dash_ready_at = 0.0
	self._invulnerable_until = 0.0
	self._last_x = 1
	self._roll = 0.0
	self._t = 0.0
	self._shield_flash = 0.0
	if self.shield then
		(self.shield :: Entity).active = false
	end
end

-- Back to the start of a run, at `z`.
function Ship:reset(z: number)
	self._lane = vector.create(0, 0, 0)
	self._vel = vector.create(0, 0, 0)
	self.energy = 1.0
	self.boosting = false
	self.boost_amount = 0
	self._dash_t = 0
	self._dash_ready_at = 0
	self._invulnerable_until = 0
	self.transform.position = vector.create(0, 0, z)
	if self.model then
		(self.model :: Entity).active = true
	end
	self:set_emitting(true)
	for _, t in { self.trail_left, self.trail_right } do
		if t then
			(t :: Entity).trail:clear()
		end
	end
end

function Ship:set_mode(mode: string)
	self.mode = mode
	if mode == "dead" then
		if self.model then
			(self.model :: Entity).active = false
		end
		if self.shield then
			(self.shield :: Entity).active = false
		end
		self:set_emitting(false)
		self.boosting = false
	end
end

function Ship:set_emitting(on: boolean)
	for _, e in { self.exhaust_left, self.exhaust_right } do
		if e then
			local p = (e :: Entity).particles
			if on then
				p:play()
			else
				p:stop()
			end
		end
	end
	for _, t in { self.trail_left, self.trail_right } do
		if t then
			(t :: Entity).trail.emitting = on
		end
	end
	if self.engine_light then
		(self.engine_light :: Entity).active = on
	end
end

function Ship:is_invulnerable(): boolean
	return Time.time < self._invulnerable_until or self._dash_t > 0
end

function Ship:is_dashing(): boolean
	return self._dash_t > 0
end

function Ship:dash_ready(): number
	-- 1 when ready, rising from 0 while it cools down.
	if self._dash_t > 0 then
		return 0
	end
	local left = self._dash_ready_at - Time.time
	return if left <= 0 then 1 else math.clamp(1 - left / self.dash_cooldown, 0, 1)
end

-- Struck: the shield flashes and it can't be hit again for a moment.
function Ship:hurt(grace: number)
	self._invulnerable_until = Time.time + grace
	self._shield_flash = 1
end

-- Where it is across the lane (x, y), for the field's collisions.
function Ship:lane(): vector
	return self._lane
end

function Ship:update(dt: number)
	if dt <= 0 then
		return
	end
	self._t += dt
	local t = self._t
	local want = vector.create(0, 0, 0)
	local boost_held = false

	if self.mode == "fly" then
		if Input.key_pressed("f9") then
			self.autopilot = not self.autopilot
			print(if self.autopilot then "autopilot on" else "autopilot off")
		end
		local move = Input.read("Move")
		if typeof(move) == "vector" then
			want = vector.create(move.x, move.y, 0)
		end
		local pilot_boost, pilot_dash = false, false
		if self.autopilot then
			local belt: any = Scene.find_object("Belt")
			if belt then
				local steer, danger, clear = belt:steer(self._lane, self.transform.position.z)
				want = steer
				pilot_dash = danger
				pilot_boost = clear and self.energy > 0.5
			end
		end
		if vector.magnitude(want) > 1 then
			want = vector.normalize(want)
		end
		if math.abs(want.x) > 0.2 then
			self._last_x = if want.x > 0 then 1 else -1
		end
		boost_held = Input.held("Boost") or pilot_boost
		if (Input.pressed("Dash") or pilot_dash) and self._dash_t <= 0 and Time.time >= self._dash_ready_at then
			self._dash_t = self.dash_time
			self._dash_dir = if math.abs(want.x) > 0.2 then (if want.x > 0 then 1 else -1) else self._last_x
			self._dash_ready_at = Time.time + self.dash_time + self.dash_cooldown
			if self.dash_sound then
				Audio.play_clip(self.dash_sound, 0.7, 0.95 + math.random() * 0.1)
			end
		end
	elseif self.mode == "idle" then
		-- Cruising on the title: a slow figure of eight.
		want = vector.create(math.sin(t * 0.45) * 0.35, math.sin(t * 0.9) * 0.25, 0)
	end

	-- Boost: only with energy; it lasts while held and some is left.
	local was = self.boosting
	if boost_held and (self.boosting and self.energy > 0 or self.energy > 0.12) then
		self.boosting = true
	else
		self.boosting = false
	end
	if self.boosting then
		self.energy = math.max(0, self.energy - self.boost_drain * dt)
		if self.energy <= 0 then
			self.boosting = false
		end
	elseif self.mode == "fly" then
		self.energy = math.min(1, self.energy + self.energy_regen * dt)
	end
	if self.boosting and not was and self.boost_sound then
		Audio.play_clip(self.boost_sound, 0.6)
	end
	self.boost_amount = Maths.move_towards(self.boost_amount, if self.boosting then 1 else 0, dt * 3.5)

	-- Across the lane: ease towards the speed asked for; a dash adds its own, fading.
	local target = want * self.lateral_speed
	local k = 1 - math.exp(-dt / math.max(self.response, 0.01))
	self._vel = self._vel + (target - self._vel) * k
	local v = self._vel
	if self._dash_t > 0 then
		local f = self._dash_t / self.dash_time
		v = v + vector.create(self._dash_dir * self.dash_speed * f, 0, 0)
		self._dash_t = math.max(0, self._dash_t - dt)
	end
	local lane = self._lane + v * dt
	local hw, hh = self.half_width, self.half_height
	lane = vector.create(math.clamp(lane.x, -hw, hw), math.clamp(lane.y, -hh, hh), 0)
	-- Against the lane's edge, the speed into it goes.
	if math.abs(lane.x) >= hw then
		self._vel = vector.create(0, self._vel.y, 0)
	end
	if math.abs(lane.y) >= hh then
		self._vel = vector.create(self._vel.x, 0, 0)
	end
	self._lane = lane

	self.actual_speed = self.speed * (1 + self.boost_factor * self.boost_amount)
	local p = self.transform.position
	local bob = if self.mode == "idle" then math.sin(t * 1.7) * 0.15 else 0
	self.transform.position = vector.create(lane.x, lane.y + bob, p.z - self.actual_speed * dt)

	-- The model banks into turns, noses up and down, and rolls a full turn when dashing.
	if self.model then
		local bank = -v.x * 1.5
		local pitch = v.y * 1.4
		if self._dash_t > 0 then
			local f = 1 - self._dash_t / self.dash_time
			local e = 1 - (1 - f) ^ 2
			self._roll = -self._dash_dir * 360 * e
		else
			self._roll = 0
		end
		local wobble = math.sin(t * 2.3) * 1.5
		local model = self.model :: Entity
		model.transform.rotation =
			vector.create(math.clamp(pitch, -25, 25), -v.x * 0.35, math.clamp(bank, -34, 34) + self._roll + wobble)
	end

	self:update_effects(dt)
end

function Ship:update_effects(dt: number)
	local b = self.boost_amount
	-- Exhaust: brighter and longer while boosting; flickering a little.
	local flicker = 0.85 + math.random() * 0.3
	for _, e in { self.exhaust_left, self.exhaust_right } do
		if e then
			local p = (e :: Entity).particles
			p.intensity = (5 + b * 9) * flicker
			p.speed_min = 6 + b * 10
			p.speed_max = 10 + b * 16
			p.color = CYAN * (1 - b) + HOT * b
		end
	end
	if self.engine_light then
		local l = (self.engine_light :: Entity):get_component("Light")
		if l then
			l.intensity = (6 + b * 10) * flicker
			l.color = CYAN * (1 - b) + HOT * b
		end
	end
	for _, tr in { self.trail_left, self.trail_right } do
		if tr then
			(tr :: Entity).trail.intensity = 1.5 + b * 2.5
		end
	end
	-- The engine's note follows the speed.
	local audio = self.entity.audio
	if audio then
		audio:set("speed", math.clamp((self.speed - 30) / 90, 0, 1))
		audio:set("boost", b)
	end
	-- The shield: a bubble that flashes on a hit and blinks while it protects.
	if self.shield then
		local sh = self.shield :: Entity
		self._shield_flash = math.max(0, self._shield_flash - dt * 2.5)
		local grace = Time.time < self._invulnerable_until
		local show = self.mode == "fly" and (grace or self._dash_t > 0)
		sh.active = show
		if show then
			local blink = if grace then 0.55 + 0.45 * math.sin(Time.time * 30) else 0.35
			local f = self._shield_flash
			local col = if self._dash_t > 0 then CYAN * 1.5 else vector.create(1, 0.25, 0.6) * (1 + f * 3) * blink
			sh.renderer:set_color("rim", col)
			local s = 2.4 + f * 0.6
			sh.transform.scale = vector.create(s, s * 0.7, s * 1.3)
		end
	end
end

return Ship
