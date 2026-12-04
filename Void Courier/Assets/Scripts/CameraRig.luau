--!strict
-- The camera: behind the ship and a little above it during a run, swinging with it across the
-- lane and leaning into its turns; on the title, a slow hero shot from beside it. Shakes on
-- hits (trauma that fades, squared, so small knocks stay small) and opens its field of view
-- as the ship boosts.
local CameraRig = GameScript()

CameraRig.target = Entity("Ship")
CameraRig.offset = vector.create(0, 2.3, 7.4)
CameraRig.look_ahead = Field(26.0, { tooltip = "Meters ahead of the ship it looks." })
CameraRig.fov = 62.0
CameraRig.fov_boost = 80.0
CameraRig.shake_strength = Field(0.9, { tooltip = "Meters a full shake throws it about." })

function CameraRig:init()
	self.mode = "title"
	self._blend = 0.0 -- 0 the title's shot, 1 the run's
	self._trauma = 0.0
	self._t = 0.0
	self._pos = self.transform.position
	self._lane_vel = 0.0
	self._last_x = 0.0
	self.shake_enabled = true
end

function CameraRig:shake(amount: number)
	if not self.shake_enabled then
		amount *= 0.25
	end
	self._trauma = math.min(1, self._trauma + amount)
end

function CameraRig:set_mode(mode: string)
	self.mode = mode
end

function CameraRig:post_update(dt: number)
	if not self.target or dt <= 0 then
		return
	end
	self._t += dt
	local t = self._t
	local ship = self.target :: Entity
	local sp = ship.transform.position
	local ship_script: any = ship:get_component("Ship")
	local boost = if ship_script then ship_script.boost_amount else 0

	local want_blend = if self.mode == "title" then 0 else 1
	self._blend = Maths.move_towards(self._blend, want_blend, dt / 1.6)
	local b = Maths.smooth_step(0, 1, self._blend)

	-- The title's shot is ahead of the ship and to its side, looking back at it (it sits on the
	-- right third, the title on the left); the run's is behind it, following the lane softly.
	-- Launching swings the camera round the ship between the two.
	local az = math.rad(158 * (1 - b) + math.sin(t * 0.21) * 4 * (1 - b))
	local r = 5.4 + (self.offset.z - 5.4) * b
	local h = 1.0 + math.sin(t * 0.13) * 0.25 * (1 - b) + (self.offset.y - 1.0) * b
	local base = vector.create(sp.x * (1 - 0.38 * b), sp.y * (1 - 0.45 * b), sp.z)
	local pos = base + vector.create(math.sin(az) * r, h, math.cos(az) * r - boost * 1.2 * b)
	-- What it looks at: past the ship each way, through the ship as it swings.
	local title_aim = vector.create(3.0, 0.5, 10)
	local run_aim = vector.create(sp.x * -0.2, sp.y * -0.3 + 0.6, -self.look_ahead)
	local aim = title_aim * ((1 - b) * (1 - b)) + run_aim * (b * b)
	local look = sp + aim

	-- Leaning into the ship's sideways motion.
	local vx = (sp.x - self._last_x) / dt
	self._last_x = sp.x
	self._lane_vel = self._lane_vel + (vx - self._lane_vel) * math.min(1, dt * 6)
	local roll = -self._lane_vel * 0.18 * b

	-- Shake: trauma squared, random each frame, fading.
	local shake = self._trauma * self._trauma
	self._trauma = math.max(0, self._trauma - dt * 1.6)
	local s = self.shake_strength * shake
	local jitter = vector.create(math.random() * 2 - 1, math.random() * 2 - 1, 0) * s
	-- At speed, a constant fine buzz.
	local buzz = 0.03 * boost
	jitter += vector.create(math.sin(t * 61) * buzz, math.cos(t * 53) * buzz, 0)

	self.transform.position = pos + jitter
	self.transform:look_at(look + jitter * 0.5)
	local rot = self.transform.rotation
	self.transform.rotation = vector.create(rot.x, rot.y, rot.z + roll + (math.random() * 2 - 1) * 4 * shake)

	local cam = self.entity:get_component("Camera")
	if cam then
		local want = self.fov + (self.fov_boost - self.fov) * boost
		cam.field_of_view += (want - cam.field_of_view) * math.min(1, dt * 5)
	end
end

return CameraRig
