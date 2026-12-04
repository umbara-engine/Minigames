-- The camera. The game tells it what to do and it eases there:
--
-- - follow(focus, yaw, pitch, distance): orbit round a point (the ball), `yaw` degrees round
--   (0 looking north, -Z), `pitch` degrees above it, `distance` meters away; pulled in when a
--   wall or the windmill is in the way;
-- - look(from, at): stand somewhere and look at something (a hole's overview, the title);
-- - `blend`: about how many seconds it takes to get where it's told (0: at once).
local CameraRig = GameScript()

CameraRig.blend = Field(0.12, { tooltip = "Seconds it takes, about, to reach where it's told." })

local UP = vector.create(0, 1, 0)
local ZERO = vector.create(0, 0, 0)

function CameraRig:start()
	self.mode = "look"
	self.focus = vector.create(0, 0, 0)
	self.yaw = 0
	self.pitch = 30
	self.distance = 4
	self.from = self.transform.world_position
	self.at = self.from + self.transform.forward
	self._pos = self.transform.world_position
	self._look = self.at
	self._pos_v = ZERO
	self._look_v = ZERO
	self._mask = Layers.mask("Default")
	self._f, self._y, self._p, self._d = self.focus, 0, 30, 4
	self._fv, self._yv, self._pv, self._dv = ZERO, 0, 0, 0
	self._ease = 0
end

-- Which way is ahead for a yaw (degrees): 0 north (-Z), 90 west (-X).
function CameraRig.ahead(yaw: number): vector
	local r = math.rad(yaw)
	return vector.create(-math.sin(r), 0, -math.cos(r))
end

function CameraRig:follow(focus: vector, yaw: number, pitch: number, distance: number)
	if self.mode ~= "follow" then
		-- From wherever it looked: start the orbit there and ease into it.
		self.mode = "follow"
		self._f, self._y, self._p, self._d = focus, yaw, pitch, distance
		self._fv, self._yv, self._pv, self._dv = ZERO, 0, 0, 0
		self._ease = 1
	end
	self.focus = focus
	self.yaw = yaw
	self.pitch = pitch
	self.distance = distance
end

function CameraRig:look(from: vector, at: vector)
	if self.mode ~= "look" then
		self._ease = 1
	end
	self.mode = "look"
	self.from = from
	self.at = at
end

-- Straight there, no easing (a cut).
function CameraRig:snap()
	if self.mode == "follow" then
		self._f, self._y, self._p, self._d = self.focus, self.yaw, self.pitch, self.distance
		self._fv, self._yv, self._pv, self._dv = ZERO, 0, 0, 0
	end
	self._ease = 0
	local pos, look = self:goal()
	self._pos, self._look = pos, look
	self._pos_v, self._look_v = ZERO, ZERO
	self:apply()
end

-- Where it wants to be, and what it wants to look at.
function CameraRig:goal(): (vector, vector)
	if self.mode == "follow" then
		local p = math.rad(self._p)
		local back = -CameraRig.ahead(self._y)
		local look = self._f + UP * 0.12
		local offset = back * (math.cos(p) * self._d) + UP * (math.sin(p) * self._d)
		local pos = look + offset
		-- Something between the ball and the camera (the windmill, the castle): come closer.
		local hit = Physics.linecast(look, pos, self._mask)
		if hit and hit.distance > 0.3 then
			pos = look + vector.normalize(offset) * math.max(hit.distance - 0.2, 0.4)
		end
		return pos, look
	end
	return self.from, self.at
end

function CameraRig:apply()
	self.transform.world_position = self._pos
	if vector.magnitude(self._look - self._pos) > 1e-3 then
		self.transform:look_at(self._look)
	end
end

function CameraRig:post_update(_dt: number)
	-- Real time: the camera keeps easing when the game slows down for a celebration.
	local dt = math.min(Time.unscaled_dt, 0.1)
	if Time.time_scale == 0 then
		return
	end
	if self.mode == "follow" then
		-- The orbit's own numbers ease, so turning round the ball goes round it.
		local b = 0.12
		self._f, self._fv = Maths.smooth_damp(self._f, self.focus, self._fv, b, nil, dt)
		self._y, self._yv = Maths.smooth_damp_angle(self._y, self.yaw, self._yv, b, nil, dt)
		self._p, self._pv = Maths.smooth_damp(self._p, self.pitch, self._pv, b, nil, dt)
		self._d, self._dv = Maths.smooth_damp(self._d, self.distance, self._dv, b * 1.5, nil, dt)
	end
	local pos, look = self:goal()
	-- After a change of mode (or always, looking somewhere), the camera itself eases over.
	self._ease = math.max(0, self._ease - dt / 1.2)
	local blend = if self.mode == "look" then self.blend else self.blend * self._ease
	if blend <= 0.002 then
		self._pos, self._look = pos, look
		self._pos_v, self._look_v = ZERO, ZERO
	else
		self._pos, self._pos_v = Maths.smooth_damp(self._pos, pos, self._pos_v, blend, nil, dt)
		self._look, self._look_v = Maths.smooth_damp(self._look, look, self._look_v, blend * 0.8, nil, dt)
	end
	self:apply()
end

return CameraRig
