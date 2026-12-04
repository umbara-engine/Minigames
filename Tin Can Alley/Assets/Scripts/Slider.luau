--!strict
-- The sliding tray: a kinematic plank that glides from side to side along the table, easing
-- at each end, carrying the stack on it. The game turns it on for the round that wants it
-- (`moving`) and parks it in the middle otherwise.
local Slider = GameScript()

Slider.travel = Field(0.85, { tooltip = "Meters either side of where it starts." })
Slider.period = Field(4.2, { tooltip = "Seconds for a trip there and back." })
Slider.moving = false

function Slider:start()
	self._home = self.transform.world_position
	self._t = 0
end

function Slider:set_moving(on: boolean)
	self.moving = on
	self._t = 0
	if not on then
		self.rigidbody:move_position(self._home)
	end
end

function Slider:physics_update(dt: number)
	if not self.moving then
		return
	end
	self._t += dt
	local x = math.sin(self._t / self.period * math.pi * 2) * self.travel
	self.rigidbody:move_position(self._home + vector.create(x, 0, 0))
end

return Slider
