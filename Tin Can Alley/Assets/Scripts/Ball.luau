--!strict
-- A thrown baseball. It thuds on wood and on the lawn (cans make their own noise), and goes
-- away a while after it has come to rest, or if it rolls off too far.
local Ball = GameScript()

Ball.wood_hits = Field(List(AudioClip()), { tooltip = "Landing on the table, a crate, the fence." })
Ball.grass_hits = Field(List(AudioClip()), { tooltip = "Landing on the lawn." })
Ball.lifetime = Field(7.0, { tooltip = "Seconds before it's tidied away." })

function Ball:start()
	self._born = Time.time
	self._last = -1
	self.hit_something = false
end

function Ball:on_collision_enter(c: Collision)
	self.hit_something = true
	local speed = vector.magnitude(c.relative_velocity)
	if speed < 0.6 or Time.time - self._last < 0.08 then
		return
	end
	self._last = Time.time
	if c.entity:get_component("Can") then
		return
	end
	local list = if c.entity:compare_tag("Lawn") then self.grass_hits else self.wood_hits
	if #list == 0 then
		return
	end
	local hard = math.clamp(speed / 10, 0, 1)
	self.audio:play_one_shot(list[math.random(1, #list)], 0.2 + hard * 0.8, 0.9 + math.random() * 0.2)
end

function Ball:update(dt: number)
	local age = Time.time - self._born
	local p = self.transform.world_position
	if age > self.lifetime or p.y < -2 or vector.magnitude(p) > 40 then
		self.entity:destroy()
	end
end

return Ball
