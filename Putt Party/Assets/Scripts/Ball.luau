-- The golf ball: a physics sphere that rolls like one on the green.
--
-- It bounces off walls, the windmill's sails and the castle with physics, but it doesn't
-- collide with the floors (the Ball layer passes through the Floor layer): a sphere rolling
-- over a mesh catches on the edges between its triangles and hops about. Instead this
-- script holds it on the floor under it: it finds the floor straight below, keeps the ball
-- on top of it, takes away the part of its speed going into it or off it, and the part of
-- gravity pressing it there, so on a slope only the pull along
-- the slope is left. Over a hole in the floor (the cup) there's nothing to hold it: it drops.
--
-- On the floor it's slowed by a steady rolling drag and kept spinning as it rolls, so shots
-- die away as real putts do. When it has crawled slower than `stop_speed` for `stop_time`
-- on level ground it stops dead and `resting` turns true: the game can take the next shot.
-- Knocks against walls are told to the game (for their sound).
local Ball = GameScript()

Ball.radius = Field(0.084, { tooltip = "The sphere collider's radius, in meters (as scaled)." })
Ball.rolling_drag = Field(0.75, { tooltip = "Meters per second lost each second while rolling on the green." })
Ball.stop_speed = Field(0.09, { tooltip = "Slower than this (m/s), it may come to rest." })
Ball.stop_time = Field(0.3, { tooltip = "Seconds it must stay that slow, on level ground, to rest." })

local UP = vector.create(0, 1, 0)
local ZERO = vector.create(0, 0, 0)
local GRAVITY = 9.81

function Ball:start()
	self.resting = true
	self.grounded = false
	self.ground_normal = UP
	self._still = 0
	self._floor = Layers.mask("Floor")
	self._body = self.entity:get_component("RigidBody")
	self._game = Scene.find_object("Golf")
	self:hold()
end

-- Stopped where it is: no speed, no spin, no gravity.
function Ball:hold()
	self.rigidbody.velocity = ZERO
	self.rigidbody.angular_velocity = ZERO
	self._body.gravity_scale = 0
	self.resting = true
	self._still = 0
end

-- Put down somewhere (a tee, back on the course): still, and its trail forgotten.
function Ball:place(position: vector)
	self.transform.world_position = position
	self:hold()
	local trail = self.entity:find("Trail")
	if trail and trail.trail then
		trail.trail:clear()
	end
end

-- Struck: off it goes at `velocity`, already rolling.
function Ball:strike(velocity: vector)
	self.resting = false
	self._still = 0
	self._body.gravity_scale = 1
	self.rigidbody:wake_up()
	self.rigidbody.velocity = velocity
	self.rigidbody.angular_velocity = vector.cross(UP, velocity) / self.radius
end

function Ball:speed(): number
	return vector.magnitude(self.rigidbody.velocity)
end

function Ball:physics_update(dt: number)
	local rb = self.rigidbody
	if self.resting then
		rb.velocity = ZERO
		rb.angular_velocity = ZERO
		return
	end
	local p = self.transform.world_position
	-- The floor straight below (from a little above the centre, so a ball sunk into a
	-- slope still finds it).
	local hit = Physics.raycast(p + UP * self.radius, -UP, self.radius * 2 + 0.06, self._floor)
	self.grounded = false
	if not hit then
		self._still = 0
		return
	end
	local n = hit.normal
	local ny = math.max(n.y, 0.3)
	-- How high the centre must be over that point to touch the floor and not sink in.
	local rest_y = hit.point.y + self.radius / ny
	if p.y > rest_y + 0.012 then
		self._still = 0
		return -- in the air
	end
	self.grounded = true
	self.ground_normal = n
	-- On it, exactly: not sunk in, nor hovering a hair above (gravity is held from here on,
	-- so a ball left hovering would never settle).
	if p.y ~= rest_y then
		rb:move_position(vector.create(p.x, rest_y, p.z))
	end
	-- Gravity pressing it on the floor, held: only its pull along the slope is left. And
	-- none of its speed goes into the floor or off it (a knock on a wall's foot would lift
	-- it): it rolls along.
	rb:add_force(n * (GRAVITY * n.y), "acceleration")
	local v = rb.velocity
	local along = v - n * vector.dot(v, n)
	local speed = vector.magnitude(along)
	-- Rolling drag along the ground, and the spin of a ball rolling at that speed.
	local slow = self.rolling_drag * dt
	local kept = if speed > slow then along * ((speed - slow) / speed) else ZERO
	rb.velocity = kept
	rb.angular_velocity = vector.cross(n, kept) / self.radius

	-- Coming to rest: slow, on (nearly) level ground, for long enough.
	if speed < self.stop_speed and n.y > 0.995 then
		self._still += dt
		if self._still >= self.stop_time then
			self:hold()
		end
	else
		self._still = 0
	end
end

function Ball:on_collision_enter(c)
	if self.resting then
		return
	end
	local hard = vector.magnitude(c.relative_velocity)
	-- A wall (not the floor it rolls on): how hard it knocked.
	if hard > 0.35 and math.abs(c.normal.y) < 0.6 and self._game then
		self._game:ball_knocked(hard, c.point)
	end
end

return Ball
