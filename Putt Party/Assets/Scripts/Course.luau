--!strict
-- Made by Source/build.py from Source/course.py: edit those, not this.
-- Each hole: its name and par, where the ball is teed (tee) and the cup (cup, the
-- floor's height there), the middle of the hole and how far it reaches (for the
-- cameras), and the lowest floor (below it, the ball is out).
export type Hole = {
	name: string,
	par: number,
	tee: vector,
	cup: vector,
	center: vector,
	radius: number,
	low: number,
	min: vector,
	max: vector,
}

local Course: { holes: { Hole }, tile: number } = {
	tile = 2,
	holes = {
		{
			name = "Warm-Up Lane",
			par = 2,
			tee = vector.create(0, 0.126, 8), 
			cup = vector.create(0, 0.126, 0), 
			center = vector.create(0, 0.2, 4), 
			radius = 5,
			low = 0.126,
			min = vector.create(-1, 0, -1), 
			max = vector.create(1, 0, 9), 
		},
		{
			name = "Windmill Way",
			par = 3,
			tee = vector.create(10, 0.126, 6), 
			cup = vector.create(16, 0.126, 0), 
			center = vector.create(13, 0.2, 3), 
			radius = 4,
			low = 0.126,
			min = vector.create(9, 0, -1), 
			max = vector.create(17, 0, 7), 
		},
		{
			name = "Castle Hill",
			par = 3,
			tee = vector.create(24, 0.126, 10), 
			cup = vector.create(28, 0.126, 0), 
			center = vector.create(26, 0.2, 5), 
			radius = 6,
			low = 0.126,
			min = vector.create(23, 0, -1), 
			max = vector.create(29, 0, 11), 
		},
		{
			name = "Diamond Green",
			par = 3,
			tee = vector.create(38, 0.126, 8), 
			cup = vector.create(38, 0.126, 0), 
			center = vector.create(38, 0.2, 3), 
			radius = 6,
			low = 0.126,
			min = vector.create(35, 0, -3), 
			max = vector.create(41, 0, 9), 
		},
	},
}

return Course
