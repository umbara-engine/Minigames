--!strict
-- The debris belt ahead of the ship: asteroids, tumbling satellite wrecks, chains of energy
-- cells and the odd parcel, spawned a few hundred meters in front of it and recycled once
-- they're behind the camera. Everything comes from pools made at the start (no entity is
-- made or destroyed while playing).
--
-- It also does the run's collisions (spheres against the ship's) and tells the Game:
-- `on_hit(kind)`, `on_cell(position)`, `on_parcel(position)`, `on_near_miss(position)`.
local Belt = GameScript()

Belt.ship = Entity("Ship")
Belt.game = Entity("Game")
Belt.rock_mesh_a = Mesh()
Belt.rock_mesh_b = Mesh()
Belt.dish_mesh = Mesh()
Belt.dish_mesh_2 = Mesh()
Belt.rock_material = Material()
Belt.dish_material = Material()
Belt.cell_material = Material()
Belt.halo_material = Material()
Belt.parcel_material = Material()
Belt.burst = Field(Entity(), { header = "Effects", tooltip = "Sparks thrown when a rock breaks." })
Belt.chunks = Entity()
Belt.sparkle = Entity()

Belt.spawn_distance = Field(260.0, { header = "Spawning", tooltip = "Meters ahead of the ship things appear." })
Belt.ship_radius = 0.75
Belt.cell_radius = 2.0

type Thing = {
	kind: string,
	e: Entity,
	body: Entity?,
	r: number,
	size: number,
	spin: vector,
	drift: vector,
	active: boolean,
	passed: boolean,
	phase: number,
}

local function guid(a: any): string
	if a == nil then
		return ""
	end
	if typeof(a) == "string" then
		return a
	end
	return a.guid
end

local function rand(a: number, b: number): number
	return a + math.random() * (b - a)
end

-- The hazards' neon: magenta and violet rims, now and then a hot orange one.
local RIMS = {
	vector.create(3.2, 0.25, 2.4),
	vector.create(1.6, 0.35, 3.4),
	vector.create(3.4, 0.2, 1.2),
	vector.create(2.6, 0.3, 3.0),
}
local HOT_RIM = vector.create(3.6, 0.9, 0.15)

function Belt:init()
	self.mode = "off"
	self.difficulty = 0.0
	self._things = {} :: { Thing }
	self._rocks = {} :: { Thing }
	self._dishes = {} :: { Thing }
	self._cells = {} :: { Thing }
	self._parcels = {} :: { Thing }
	self._next_row = 0.0
	self._next_chain = 0.0
	self._next_pattern = 0.0
	self._next_parcel = 0.0
	self._next_dish = 0.0
	self._grace_until = 0.0
	self._ship_z = 0.0
	self._prev_ship_z = 0.0
	self._root = Scene.spawn("Belt")
	self:make_pools()
end

function Belt:make_pools()
	local rock_a, rock_b = guid(self.rock_mesh_a), guid(self.rock_mesh_b)
	for i = 1, 110 do
		local mesh = if i % 2 == 0 then rock_a else rock_b
		local e = Scene.spawn(`Rock {i}`, mesh)
		e.parent = self._root
		local mr = e:get_component("MeshRenderer")
		if mr then
			mr.material = guid(self.rock_material)
			mr.cast_shadows = false
		end
		e.active = false
		local t: Thing = { kind = "rock", e = e, body = nil, r = 1, size = 1, spin = vector.zero, drift = vector.zero, active = false, passed = false, phase = 0 }
		table.insert(self._rocks, t)
		table.insert(self._things, t)
	end
	-- Satellite wrecks: the dish and its emitter, its parts moved so it turns about its middle.
	for i = 1, 10 do
		local e = Scene.spawn(`Wreck {i}`)
		e.parent = self._root
		local body = Scene.spawn("Body")
		body.parent = e
		body.transform.position = vector.create(0, -3.45, 1.44)
		for _, m in { guid(self.dish_mesh), guid(self.dish_mesh_2) } do
			local part = Scene.spawn("Part", m)
			part.parent = body
			local mr = part:get_component("MeshRenderer")
			if mr then
				mr.material = guid(self.dish_material)
				mr.cast_shadows = false
			end
		end
		e.active = false
		local t: Thing = { kind = "dish", e = e, body = body, r = 1, size = 1, spin = vector.zero, drift = vector.zero, active = false, passed = false, phase = 0 }
		table.insert(self._dishes, t)
		table.insert(self._things, t)
	end
	-- Energy cells: a bright core in a soft halo.
	for i = 1, 48 do
		local e = Scene.spawn(`Cell {i}`)
		e.parent = self._root
		local core = Scene.spawn("Core", "capsule")
		core.parent = e
		core.transform.scale = vector.create(0.42, 0.42, 0.42)
		local mr = core:get_component("MeshRenderer")
		if mr then
			mr.material = guid(self.cell_material)
			mr.cast_shadows = false
		end
		local halo = Scene.spawn("Halo", "sphere")
		halo.parent = e
		halo.transform.scale = vector.create(1.5, 1.5, 1.5)
		local hr = halo:get_component("MeshRenderer")
		if hr then
			hr.material = guid(self.halo_material)
			hr.cast_shadows = false
		end
		e.active = false
		local t: Thing = { kind = "cell", e = e, body = core, r = 0.5, size = 1, spin = vector.zero, drift = vector.zero, active = false, passed = false, phase = 0 }
		table.insert(self._cells, t)
		table.insert(self._things, t)
	end
	-- Parcels: a gold crate in a halo.
	for i = 1, 4 do
		local e = Scene.spawn(`Parcel {i}`)
		e.parent = self._root
		local box = Scene.spawn("Crate", "cube")
		box.parent = e
		box.transform.scale = vector.create(1.1, 1.1, 1.1)
		local mr = box:get_component("MeshRenderer")
		if mr then
			mr.material = guid(self.parcel_material)
			mr.cast_shadows = false
		end
		local halo = Scene.spawn("Halo", "sphere")
		halo.parent = e
		halo.transform.scale = vector.create(3, 3, 3)
		local hr = halo:get_component("MeshRenderer")
		if hr then
			hr.material = guid(self.halo_material)
			hr.cast_shadows = false
			halo.renderer:set_color("rim", vector.create(3, 1.6, 0.2))
		end
		e.active = false
		local t: Thing = { kind = "parcel", e = e, body = box, r = 1, size = 1, spin = vector.zero, drift = vector.zero, active = false, passed = false, phase = 0 }
		table.insert(self._parcels, t)
		table.insert(self._things, t)
	end
end

-- Everything put away; spawning starts again ahead of `z`.
function Belt:reset(z: number)
	for _, t in self._things do
		t.active = false
		t.e.active = false
	end
	self._ship_z = z
	self._prev_ship_z = z
	self._next_row = z - 60
	self._next_chain = z - 90
	self._next_pattern = z - 420
	self._next_parcel = z - 650
	self._next_dish = z - 500
end

function Belt:set_mode(mode: string)
	self.mode = mode
	if mode == "run" then
		-- A clear stretch to get going: what's ahead now stays, nothing new for a while.
		self._grace_until = self._ship_z - 140
		self._next_row = math.min(self._next_row, self._ship_z - self.spawn_distance)
		self._next_chain = self._ship_z - 110
		self._next_pattern = self._ship_z - 520
		self._next_parcel = self._ship_z - 700
		self._next_dish = self._ship_z - 600
		-- Clear the lane's middle of what the title left there.
		for _, t in self._things do
			if t.active and t.kind == "rock" then
				local p = t.e.transform.position
				if math.abs(p.x) < 7 and math.abs(p.y) < 5 then
					self:put_away(t)
				end
			end
		end
	end
end

function Belt:take(pool: { Thing }): Thing?
	for _, t in pool do
		if not t.active then
			t.active = true
			t.passed = false
			t.e.active = true
			return t
		end
	end
	return nil
end

function Belt:put_away(t: Thing)
	t.active = false
	t.e.active = false
end

-- Nothing big too near a cell (and none in the lane's middle on the title).
function Belt:clear_at(x: number, y: number, z: number, r: number): boolean
	if self.mode == "title" and math.abs(x) < 7.5 and math.abs(y) < 5 then
		return false
	end
	for _, c in self._cells do
		if c.active then
			local p = c.e.transform.position
			if math.abs(p.z - z) < r + 6 then
				local dx, dy = p.x - x, p.y - y
				if dx * dx + dy * dy < (r + 2.8) ^ 2 then
					return false
				end
			end
		end
	end
	return true
end

function Belt:spawn_rock(x: number, y: number, z: number, size: number, hot: boolean?)
	if not self:clear_at(x, y, z, size * 5) then
		return
	end
	local t = self:take(self._rocks)
	if not t then
		return
	end
	t.size = size
	t.r = size * 4.6 -- the meteor is about 11 m across at scale 1; a little forgiving
	t.spin = vector.create(rand(-40, 40), rand(-50, 50), rand(-30, 30)) * (0.6 / math.max(size, 0.2))
	t.drift = vector.create(rand(-1, 1), rand(-0.6, 0.6), 0) * (if self.mode == "run" then 1 + self.difficulty * 2 else 0.5)
	t.e.transform.position = vector.create(x, y, z)
	t.e.transform.rotation = vector.create(rand(0, 360), rand(0, 360), rand(0, 360))
	t.e.transform.scale = vector.create(0.001, 0.001, 0.001)
	local mr = t.e.renderer
	if mr then
		mr:set_color("rim", if hot then HOT_RIM else RIMS[math.random(1, #RIMS)])
		mr:set_color("flash", vector.zero)
	end
end

function Belt:spawn_cell(x: number, y: number, z: number, phase: number)
	local t = self:take(self._cells)
	if not t then
		return
	end
	t.size = 1
	t.r = 0.5
	t.phase = phase
	t.spin = vector.create(0, 160, 0)
	t.drift = vector.zero
	t.e.transform.position = vector.create(x, y, z)
	t.e.transform.scale = vector.create(0.001, 0.001, 0.001)
end

function Belt:spawn_parcel(x: number, y: number, z: number)
	local t = self:take(self._parcels)
	if not t then
		return
	end
	t.size = 1
	t.r = 1.2
	t.phase = math.random() * 6
	t.spin = vector.create(35, 90, 20)
	t.drift = vector.zero
	t.e.transform.position = vector.create(x, y, z)
	t.e.transform.scale = vector.create(0.001, 0.001, 0.001)
end

function Belt:spawn_dish(z: number)
	local t = self:take(self._dishes)
	if not t then
		return
	end
	local side = if math.random() < 0.5 then -1 else 1
	local size = rand(0.32, 0.45)
	t.size = size
	t.r = size * 4.2
	t.spin = vector.create(rand(-60, 60), rand(-80, 80), rand(-90, 90))
	-- Crossing the lane from one side to the other.
	t.drift = vector.create(-side * rand(4, 7 + self.difficulty * 5), rand(-1, 1), 0)
	t.e.transform.position = vector.create(side * rand(14, 22), rand(-5, 5), z)
	t.e.transform.rotation = vector.create(rand(0, 360), rand(0, 360), rand(0, 360))
	t.e.transform.scale = vector.create(0.001, 0.001, 0.001)
end

-- A row of rocks scattered across the lane, more as the run goes on.
function Belt:spawn_row(z: number)
	local d = self.difficulty
	if self.mode == "title" then
		for _ = 1, math.random(1, 3) do
			local x = rand(-26, 26)
			local y = rand(-12, 12)
			self:spawn_rock(x, y, z + rand(-6, 6), rand(0.15, 0.6))
		end
		return
	end
	if z > self._grace_until then
		return
	end
	local n = 1 + math.floor(math.random() * (1.4 + d * 4.2))
	for _ = 1, n do
		local big = math.random() < 0.1
		local size = if big then rand(0.45, 0.7) else rand(0.13, 0.36)
		local x = rand(-13.5, 13.5)
		local y = rand(-8, 8)
		self:spawn_rock(x, y, z + rand(-5, 5), size, big and math.random() < 0.5)
	end
	-- Scenery past the lane's edges, never in the way: the belt goes on either side.
	if math.random() < 0.7 then
		local side = if math.random() < 0.5 then -1 else 1
		self:spawn_rock(side * rand(19, 34), rand(-14, 14), z + rand(-8, 8), rand(0.3, 0.9))
	end
end

-- A wall of rocks across the lane with one way through.
function Belt:spawn_wall(z: number)
	local gap_c, gap_r = math.random(1, 5), math.random(1, 3)
	local hot = math.random() < 0.4
	for c = 1, 5 do
		for r = 1, 3 do
			if not (c == gap_c and r == gap_r) then
				local x = -12 + (c - 1) * 6 + rand(-0.4, 0.4)
				local y = -6 + (r - 1) * 6 + rand(-0.4, 0.4)
				self:spawn_rock(x, y, z + rand(-1.5, 1.5), rand(0.5, 0.56), hot)
			end
		end
	end
	-- A cell in the gap: the way through is the reward.
	self:spawn_cell(-12 + (gap_c - 1) * 6, -6 + (gap_r - 1) * 6, z, 0)
end

-- Energy cells along a curve (or round a spiral), leading the ship.
function Belt:spawn_chain(z: number)
	local n = math.random(6, 9)
	local x0, y0 = rand(-9, 9), rand(-4.5, 4.5)
	local spiral = self.difficulty > 0.15 and math.random() < 0.3
	local ax, ay = rand(-5, 5), rand(-3, 3)
	for i = 0, n - 1 do
		local f = i / (n - 1)
		local x, y
		if spiral then
			local a = f * math.pi * 2
			x, y = x0 + math.cos(a) * 3.5, y0 + math.sin(a) * 3.5
		else
			x = x0 + ax * math.sin(f * math.pi)
			y = y0 + ay * math.sin(f * math.pi * 2)
		end
		self:spawn_cell(math.clamp(x, -10.5, 10.5), math.clamp(y, -5.5, 5.5), z - i * 6.5, i * 0.7)
	end
	return n * 6.5
end

function Belt:update(dt: number)
	if self.mode == "off" or not self.ship then
		return
	end
	local ship = self.ship :: Entity
	self._prev_ship_z = self._ship_z
	local sz = ship.transform.position.z
	self._ship_z = sz
	local ahead = sz - self.spawn_distance
	local d = self.difficulty

	-- Spawning, from where it got to up to the spawn distance ahead.
	local guard = 0
	while self._next_row > ahead and guard < 20 do
		guard += 1
		local z = self._next_row
		if self.mode == "run" and z < self._next_pattern then
			self:spawn_wall(z)
			self._next_pattern = z - rand(380, 560) + d * 160
			self._next_row = z - 30
		else
			self:spawn_row(z)
			self._next_row = z - (if self.mode == "title" then 22 else math.max(11, 30 - d * 19)) * rand(0.8, 1.2)
		end
	end
	if self.mode == "run" then
		guard = 0
		while self._next_chain > ahead and guard < 5 do
			guard += 1
			local len = self:spawn_chain(self._next_chain)
			self._next_chain -= len + rand(70, 130)
		end
		if self._next_parcel > ahead then
			self:spawn_parcel(rand(-8, 8), rand(-4, 4), self._next_parcel)
			self._next_parcel -= rand(800, 1100)
		end
		if d > 0.12 and self._next_dish > ahead then
			self:spawn_dish(self._next_dish)
			self._next_dish -= rand(160, 320) * (1.3 - d * 0.6)
		end
	end

	-- Moving, turning, growing in; put away once behind the camera.
	local now = Time.time
	local lane = vector.create(0, 0, 0)
	local game: any = nil
	local ship_script: any = ship:get_component("Ship")
	if ship_script then
		lane = ship_script:lane()
	end
	if self.game then
		game = (self.game :: Entity):get_component("Game")
	end
	local ship_pos = ship.transform.position
	local colliding = self.mode == "run" and ship_script ~= nil and ship_script.mode == "fly"
	for _, t in self._things do
		if t.active then
			local tr = t.e.transform
			local p = tr.position
			if p.z > sz + 25 then
				self:put_away(t)
			else
				p += t.drift * dt
				tr.position = p
				local dist = sz - p.z
				local grow = math.clamp((self.spawn_distance - dist) / 45, 0, 1)
				grow = grow * grow * (3 - 2 * grow)
				if t.kind == "rock" then
					tr:rotate(t.spin * dt)
					local s = t.size * grow
					tr.scale = vector.create(s, s, s)
				elseif t.kind == "dish" then
					tr:rotate(t.spin * dt)
					local s = t.size * grow
					tr.scale = vector.create(s, s, s)
				elseif t.kind == "cell" then
					tr.rotation = vector.create(0, now * 160 + t.phase * 40, math.sin(now * 2 + t.phase) * 25)
					local pulse = 1 + math.sin(now * 6 + t.phase * 2) * 0.08
					local s = grow * pulse
					tr.scale = vector.create(s, s, s)
				elseif t.kind == "parcel" then
					tr:rotate(t.spin * dt)
					local s = grow * (1 + math.sin(now * 4 + t.phase) * 0.06)
					tr.scale = vector.create(s, s, s)
				end

				if colliding then
					self:collide(t, p, lane, ship_pos, ship_script, game)
				end
			end
		end
	end
end

function Belt:collide(t: Thing, p: vector, lane: vector, ship_pos: vector, ship_script: any, game: any)
	local dz = p.z - ship_pos.z
	if t.kind == "cell" or t.kind == "parcel" then
		local reach = self.cell_radius + t.r
		if math.abs(dz) < reach then
			local dx, dy = p.x - ship_pos.x, p.y - ship_pos.y
			if dx * dx + dy * dy + dz * dz < reach * reach then
				self:put_away(t)
				if self.sparkle then
					local col = if t.kind == "cell" then vector.create(0.3, 1, 1) else vector.create(1, 0.75, 0.2)
					;(self.sparkle :: Entity).particles:emit(if t.kind == "cell" then 18 else 60, {
						position = p,
						color = col,
					})
				end
				if game then
					if t.kind == "cell" then
						game:on_cell(p)
					else
						game:on_parcel(p)
					end
				end
			end
		end
		return
	end
	-- Rocks and wrecks.
	local r = t.r + self.ship_radius
	if math.abs(dz) < r then
		local dx, dy = p.x - ship_pos.x, p.y - ship_pos.y
		local d2 = dx * dx + dy * dy + dz * dz
		if d2 < r * r and not ship_script:is_invulnerable() then
			self:shatter(t, p)
			t.passed = true
			if game then
				game:on_hit(t.kind)
			end
			return
		end
	end
	-- Passing the ship's plane close by: a close call.
	if not t.passed and dz > 0 then
		t.passed = true
		local dx, dy = p.x - ship_pos.x, p.y - ship_pos.y
		local gap = math.sqrt(dx * dx + dy * dy) - t.r - self.ship_radius
		if gap < 1.8 and game then
			game:on_near_miss(p, ship_script:is_dashing())
		end
	end
end

-- The demo pilot's eyes (F9 in a run, for testing): which way across the lane to go now, to
-- the next cell or parcel and round the rocks in the way; and whether one is about to hit.
function Belt:steer(lane: vector, sz: number): (vector, boolean, boolean)
	local aim: vector? = nil
	local aim_dz = math.huge
	for _, t in self._things do
		if t.active and (t.kind == "cell" or t.kind == "parcel") then
			local p = t.e.transform.position
			local dz = sz - p.z
			if dz > 4 and dz < 90 and dz < aim_dz then
				aim, aim_dz = vector.create(p.x, p.y, 0), dz
			end
		end
	end
	local want = ((aim or lane * 0.7) - lane) * 0.35
	local push = vector.zero
	local danger, clear_ahead = false, true
	for _, t in self._things do
		if t.active and (t.kind == "rock" or t.kind == "dish") then
			local p = t.e.transform.position
			local dz = sz - p.z
			if dz > -2 and dz < 55 then
				local d = lane - vector.create(p.x, p.y, 0)
				local dist = vector.magnitude(d)
				local clear = t.r + self.ship_radius + 2.2
				if dist < clear then
					local away = if dist > 0.01 then d / dist else vector.create(if p.x > 0 then -1 else 1, 0, 0)
					-- Rocks near the lane's edge push back towards the middle.
					if math.abs(lane.x) > 9 then
						away = vector.create(-math.sign(lane.x), away.y, 0)
					end
					push += away * ((clear - dist) / clear) * 4 * (1 - dz / 60)
					clear_ahead = false
					if dz < 10 then
						danger = true
					end
				end
			end
		end
	end
	want += push
	if vector.magnitude(want) > 1 then
		want = vector.normalize(want)
	end
	return want, danger, clear_ahead
end

-- A rock breaking apart: sparks and chunks where it was.
function Belt:shatter(t: Thing, p: vector)
	self:put_away(t)
	local n = math.floor(14 + t.size * 40)
	if self.burst then
		(self.burst :: Entity).particles:emit(n * 2, { position = p })
	end
	if self.chunks then
		(self.chunks :: Entity).particles:emit(n, { position = p })
	end
end

-- Every rock near a point blown away (the ship exploding clears its surroundings).
function Belt:clear_around(p: vector, radius: number)
	for _, t in self._things do
		if t.active and (t.kind == "rock" or t.kind == "dish") then
			if vector.magnitude(t.e.transform.position - p) < radius then
				self:shatter(t, t.e.transform.position)
			end
		end
	end
end

return Belt
