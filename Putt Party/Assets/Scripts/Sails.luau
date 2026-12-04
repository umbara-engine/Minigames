-- The windmill's sails: turning steadily, sweeping across the door. They're a kinematic
-- body (each sail a box collider under it): a ball that meets one is knocked back.
local Sails = GameScript()

Sails.speed = Field(55, { tooltip = "Degrees a second." })

function Sails:start()
	self._angle = self.transform.rotation.z
end

function Sails:physics_update(dt: number)
	self._angle = (self._angle + self.speed * dt) % 360
	self.transform.rotation = vector.create(0, 0, self._angle)
end

return Sails
