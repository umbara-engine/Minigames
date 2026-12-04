--!strict
-- The rounds, in order: what each is called, how many balls it gives, where its stacks stand
-- and what they're made of. A stack is rows of tins from the bottom up, each row centred over
-- the one below (so every tin sits across the gap between two), on a "spot": an empty entity
-- of the scene at the middle of a stand's top (the shelf, the picnic table, the sliding tray).
--
-- Tins: "tin" (the rusty food can), "cleaner" (a smaller tin), "polish" (tall and thin),
-- "oil" (a heavy square oil tin).

export type Stack = {
	spot: string,
	x: number,
	rows: { { string } },
}

export type Round = {
	name: string,
	line: string,
	balls: number,
	fov: number,
	focus: number,
	tray: boolean,
	stacks: { Stack },
}

local function pyramid(kind: string, base: number): { { string } }
	local rows = {}
	for n = base, 1, -1 do
		local row = {}
		for _ = 1, n do
			table.insert(row, kind)
		end
		table.insert(rows, row)
	end
	return rows
end

local Rounds: { Round } = {
	{
		name = "Warm-Up",
		line = "Six tins and three balls. Knock them flat.",
		balls = 3,
		fov = 34,
		focus = 3.9,
		tray = false,
		stacks = { { spot = "Shelf Spot", x = 0, rows = pyramid("tin", 3) } },
	},
	{
		name = "Twin Stacks",
		line = "Two pyramids, four balls. Make every throw count.",
		balls = 4,
		fov = 34,
		focus = 3.9,
		tray = false,
		stacks = {
			{ spot = "Shelf Spot", x = -0.5, rows = pyramid("tin", 3) },
			{ spot = "Shelf Spot", x = 0.5, rows = pyramid("cleaner", 3) },
		},
	},
	{
		name = "The Long Shot",
		line = "Over the shelf to the picnic table. Throw hard.",
		balls = 4,
		fov = 27,
		focus = 7.9,
		tray = false,
		stacks = {
			{ spot = "Table Spot", x = -0.62, rows = pyramid("tin", 3) },
			{ spot = "Table Spot", x = 0.62, rows = pyramid("tin", 3) },
		},
	},
	{
		name = "Mixed Tins",
		line = "Ten tins, heavy at the top. Mind the oil.",
		balls = 4,
		fov = 33,
		focus = 3.9,
		tray = false,
		stacks = {
			{
				spot = "Shelf Spot",
				x = 0,
				rows = {
					{ "tin", "tin", "tin", "tin" },
					{ "cleaner", "cleaner", "cleaner" },
					{ "polish", "polish" },
					{ "oil" },
				},
			},
		},
	},
	{
		name = "Moving Target",
		line = "The tray won't wait for you. Lead your throw.",
		balls = 4,
		fov = 34,
		focus = 3.9,
		tray = true,
		stacks = { { spot = "Tray Spot", x = 0, rows = pyramid("cleaner", 3) } },
	},
}

return Rounds
