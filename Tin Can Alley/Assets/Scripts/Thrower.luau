--!strict
-- The thrower, on the camera: aim with the mouse (or a stick, or the arrow keys), hold to wind
-- up, let go to throw. The ball is thrown so that it passes through the point under the
-- reticle at the stand's distance: power only changes how it gets there, a high lob when
-- it's soft, a flat fast throw (that knocks tins much further) when it's hard. Held at full
-- power the arm starts to shake, so the release is timed, not held. A faint arc shows the
-- first part of the throw.
--
-- The game arms it (`armed`) and says how far the stands are (`target_z`); it calls
-- `Game:on_throw(ball)` for each ball it throws.
local Theme = require("./Theme")

local Thrower = GameScript()

Thrower.ball = Prefab()
Thrower.whoosh = AudioClip()
Thrower.arc = Entity("LineRenderer")
Thrower.min_speed = Field(6.5, { tooltip = "m/s, a tap." })
Thrower.max_speed = Field(15.5, { tooltip = "m/s, fully wound up." })
Thrower.wind_up = Field(1.0, { tooltip = "Seconds to full power." })
Thrower.armed = false
Thrower.target_z = -3.5

local G = 9.81
local v2 = Theme.v2

function Thrower:start()
	self._charge = 0
	self._charging = false
	self._held_full = 0
	self._last_mouse = vector.create(-1, -1, 0)
	self._aim = vector.create(Screen.width * 0.5, Screen.height * 0.45, 0)
	self._game = nil :: any
	self:build_reticle()
	self:show_arc(false)
end

function Thrower:build_reticle()
	local canvas = UI.canvas({ name = "Reticle", sort_order = 5 })
	local r = UI.element(canvas, { name = "Reticle", anchor = "top_left", pivot = v2(0.5, 0.5), size = v2(90, 90) })
	self._reticle = r
	UI.line(r, {
		name = "Ring", anchor = "stretch", space = "Pixels", points = UI.circle(v2(45, 45), 17, 48), closed = true,
		width = 2, color = Theme.CREAM, alpha = 0.9,
	})
	UI.line(r, {
		name = "Ring Shadow", anchor = "stretch", space = "Pixels", points = UI.circle(v2(45, 46.5), 17, 48), closed = true,
		width = 2.5, color = vector.create(0, 0, 0), alpha = 0.25,
	})
	UI.image(r, { name = "Dot", anchor = "center", size = v2(5, 5), color = Theme.CREAM, corner_radius = 2.5 })
	self._power = UI.line(r, {
		name = "Power", anchor = "stretch", space = "Pixels", points = UI.arc(v2(45, 45), 27, -90, 270, 72),
		width = 4.5, color = Theme.GOLD, round_caps = true, trim_end = 0,
	})
	self._reticle_group = r:add_component("UI Group")
end

-- Where the reticle is (screen points), and whether the pointer drives it.
function Thrower:update_aim(dt: number)
	local mx, my = Input.mouse_position()
	local mouse = vector.create(mx, my, 0)
	if vector.magnitude(mouse - self._last_mouse) > 0.5 then
		self._aim = mouse
	end
	self._last_mouse = mouse
	-- Sticks and keys move it too.
	local stick = vector.create(Input.gamepad_axis("right_x"), -Input.gamepad_axis("right_y"), 0)
	if vector.magnitude(stick) < 0.15 then
		local move = Input.read("Move")
		if typeof(move) == "vector" then
			stick = vector.create(move.x, -move.y, 0)
		end
	end
	if vector.magnitude(stick) > 0.15 then
		local speed = 520 * Screen.height / 1080
		self._aim += stick * speed * dt
	end
	self._aim = vector.create(math.clamp(self._aim.x, 0, Screen.width), math.clamp(self._aim.y, 0, Screen.height), 0)
end

function Thrower:hand(): vector
	return self.transform:transform_point(vector.create(0.2, -0.24, -0.35))
end

-- The point the throw passes through: under the reticle, at the stands' distance (or what's
-- in the way before it).
function Thrower:target(): vector
	local origin, dir = Camera.screen_to_ray(self._aim.x, self._aim.y)
	local t = if math.abs(dir.z) > 1e-4 then (self.target_z - origin.z) / dir.z else 6
	t = math.clamp(t, 1, 30)
	local hit = Physics.raycast(origin, dir, t)
	if hit and not hit.entity:compare_tag("Lawn") then
		return hit.point
	end
	return origin + dir * t
end

-- The velocity that takes a ball from `from` through `to` at `speed`: the flatter of the two
-- arcs that do, or the farthest-reaching one (45 degrees) when it's too weak to get there.
local function solve(from: vector, to: vector, speed: number): vector
	local d3 = to - from
	local flat = vector.create(d3.x, 0, d3.z)
	local d = vector.magnitude(flat)
	if d < 0.01 then
		return vector.normalize(d3) * speed
	end
	local dir = flat / d
	local s2 = speed * speed
	local disc = s2 * s2 - G * (G * d * d + 2 * d3.y * s2)
	local angle = if disc >= 0 then math.atan((s2 - math.sqrt(disc)) / (G * d)) else math.rad(45)
	return dir * math.cos(angle) * speed + vector.create(0, math.sin(angle) * speed, 0)
end

function Thrower:speed(): number
	local c = self._charge
	return self.min_speed + (self.max_speed - self.min_speed) * (c ^ 0.85)
end

-- The arm's shake: a slow sway always, a tremble once it's held at full power.
function Thrower:wobble(): vector
	local t = Time.unscaled_time
	local shake = 0.0035 + math.min(self._held_full, 2) * 0.03
	local x = math.sin(t * 1.7) * 0.6 + math.sin(t * 4.3 + 1.2) * 0.4
	local y = math.sin(t * 2.3 + 0.5) * 0.6 + math.sin(t * 5.1) * 0.4
	return (self.transform.right * x + self.transform.up * y) * shake
end

function Thrower:show_arc(on: boolean)
	local arc = self.arc :: Entity?
	if arc then
		arc.active = on
	end
end

function Thrower:draw_arc(from: vector, vel: vector, to: vector)
	local arc = self.arc :: Entity?
	if not arc then
		return
	end
	local flat = vector.magnitude(vector.create(vel.x, 0, vel.z))
	local reach = vector.magnitude(vector.create(to.x - from.x, 0, to.z - from.z))
	-- From a little way out (not across the view's corner) to a little past halfway.
	local whole = if flat > 0.01 then reach / flat else 0.5
	local t0, t1 = whole * 0.16, whole * 0.68
	local pts = {}
	for i = 0, 18 do
		local t = t0 + (t1 - t0) * i / 18
		table.insert(pts, from + vel * t + vector.create(0, -0.5 * G * t * t, 0))
	end
	arc.line.points = pts
end

function Thrower:throw()
	local from = self:hand()
	local to = self:target() + self:wobble()
	local vel = solve(from, to, self:speed())
	local ball = Scene.instantiate(self.ball, from, vector.create(math.random() * 360, math.random() * 360, 0))
	if ball then
		ball.rigidbody.velocity = vel
		ball.rigidbody.angular_velocity = vector.create(-12 - self._charge * 20, (math.random() - 0.5) * 6, 0)
	end
	Audio.play_clip(self.whoosh, 0.35 + self._charge * 0.5, 0.85 + self._charge * 0.35)
	Log.info(string.format("throw: power %.2f speed %.1f m/s at (%.2f, %.2f, %.2f)", self._charge, self:speed(), to.x, to.y, to.z))
	self._charge = 0
	self._charging = false
	self._held_full = 0
	if not self._game then
		self._game = Scene.find_object("Game")
	end
	if self._game and ball then
		self._game:on_throw(ball)
	end
end

function Thrower:update(dt: number)
	local udt = Time.unscaled_dt
	local paused = Time.time_scale == 0
	if not paused then
		self:update_aim(udt)
	end
	local group: any = self._reticle_group
	local visible = self.armed and not paused
	group.alpha = math.clamp(group.alpha + (if visible then udt * 6 else -udt * 6), 0, 1)
	Screen.cursor_visible = not self.armed or paused
	local scale = Screen.height / 1080
	self._reticle:get_component("UI Rect").position = v2(self._aim.x / scale, self._aim.y / scale)

	local held = Input.held("Fire") or Input.key("space") or Input.gamepad_button("south")
	if not self.armed or paused then
		if not self.armed then
			self._charging = false
			self._charge = 0
		end
		self:show_arc(false)
		self._power:get_component("UI Line").trim_end = 0
		return
	end
	if held and not self._charging and not UI.pointer_over_ui then
		self._charging = true
		self._charge = 0
	end
	if self._charging then
		if held then
			self._charge = math.min(1, self._charge + udt / self.wind_up)
			if self._charge >= 1 then
				self._held_full += udt
			end
		else
			self:throw()
		end
	end
	-- The power ring: gold, turning red at the top.
	local line: any = self._power:get_component("UI Line")
	line.trim_end = self._charge
	line.color = Theme.GOLD + (Theme.RED - Theme.GOLD) * math.clamp((self._charge - 0.6) / 0.4, 0, 1)
	-- The arc while winding up.
	if self._charging then
		local from = self:hand()
		self:draw_arc(from, solve(from, self:target(), self:speed()), self:target())
		self:show_arc(true)
	else
		self:show_arc(false)
	end
end

return Thrower
