--!strict
-- A tin can on a stack. It clanks when something hits it (louder and lower the harder the
-- hit, a little different each time), and tells the game whether it's still standing where
-- it was put, knocked over, or knocked clean off its stand.
local Can = GameScript()

Can.clanks = Field(List(AudioClip()), { tooltip = "Metal hits; one is picked at random." })
Can.pitch = Field(1.0, { tooltip = "Smaller tins ring higher." })
Can.points = Field(100, { tooltip = "What knocking it down is worth." })

-- How far it may lean (degrees) or drop (meters) and still count as standing.
local LEAN = 40
local DROP = 0.06
-- Below its stand by this much, it was knocked clean off.
local OFF = 0.25

function Can:start()
	self._base_y = self.transform.world_position.y
	self._home = self.transform.world_position
	self._last_clank = -1
	self._down = false
	self._off = false
	self._stand_y = self._base_y
end

-- Where its stand's top is (the stack's lowest row), set by the game when it spawns it.
function Can:setup(stand_y: number)
	self._stand_y = stand_y
end

function Can:is_down(): boolean
	if self._down then
		return true
	end
	local up = self.transform.up
	local p = self.transform.world_position
	local base = self._base_y or p.y
	if up.y < math.cos(math.rad(LEAN)) or p.y < base - DROP then
		self._down = true
	end
	return self._down
end

-- Knocked off its stand altogether (on the bench, the grass…).
function Can:is_off(): boolean
	if self._off then
		return true
	end
	local p = self.transform.world_position
	if p.y < (self._stand_y or p.y) - OFF then
		self._off = true
	end
	return self._off
end

-- Moving at all: the game waits for everything to settle before it tallies a throw.
function Can:is_moving(): boolean
	if not self.rigidbody.exists or self.rigidbody.is_sleeping then
		return false
	end
	return vector.magnitude(self.rigidbody.velocity) > 0.08 or vector.magnitude(self.rigidbody.angular_velocity) > 0.4
end

function Can:on_collision_enter(c: Collision)
	local speed = vector.magnitude(c.relative_velocity)
	if speed < 0.35 or #self.clanks == 0 then
		return
	end
	local now = Time.time
	if now - self._last_clank < 0.07 then
		return
	end
	self._last_clank = now
	local hard = math.clamp((speed - 0.35) / 5, 0, 1)
	local clip = self.clanks[math.random(1, #self.clanks)]
	local pitch = self.pitch * (1.12 - hard * 0.22) * (0.94 + math.random() * 0.12)
	self.audio:play_one_shot(clip, 0.25 + hard * 0.75, pitch)
end

return Can
