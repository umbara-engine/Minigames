--!strict
-- The interface's look, shared by every script that draws some: its fonts, its colours, and
-- small helpers for text and buttons in that style. Warm cream on soft dark glass, a deep
-- tomato red and a mustard gold, a serif for what matters and a spaced sans for labels.
local Theme = {}

-- Fonts/DMSerifDisplay-Regular.ttf, -Italic.ttf, Fonts/Lato-Regular.ttf, -Bold.ttf, -Black.ttf
-- (SIL Open Font License; see Fonts/OFL-*.txt).
Theme.SERIF = "ca4fc78d44e848809789e68d49626447"
Theme.SERIF_ITALIC = "473f3370e14c47ad97b736b9c4e44d08"
Theme.SANS = "d3f81431d24447fdb03d439df9bd1ee7"
Theme.SANS_BOLD = "18180fc69cb9492e81ef3c09506b7f6d"
Theme.SANS_BLACK = "3b805657616642b1b3199f10eec6fd53"

Theme.CREAM = vector.create(0.957, 0.925, 0.867)
Theme.INK = vector.create(0.09, 0.078, 0.07)
Theme.RED = vector.create(0.78, 0.27, 0.18)
Theme.GOLD = vector.create(0.93, 0.71, 0.27)
Theme.SAGE = vector.create(0.62, 0.72, 0.55)

function Theme.v2(x: number, y: number): vector
	return vector.create(x, y, 0)
end

-- A soft shadow under text, so it reads over the bright garden without a panel.
function Theme.text_shadow(alpha: number?): { [string]: any }
	return {
		shadow = true,
		shadow_color = vector.create(0, 0, 0),
		shadow_alpha = alpha or 0.45,
		shadow_offset = vector.create(0, 2, 0),
		shadow_softness = 10,
	}
end

-- A text in the theme: Lato unless a font is given, middle-aligned, cream.
function Theme.text(parent: Entity, props: { [string]: any }): Entity
	props.font = props.font or Theme.SANS
	props.vertical_align = props.vertical_align or "Middle"
	props.align = props.align or "Center"
	props.color = props.color or Theme.CREAM
	props.wrap = if props.wrap == nil then false else props.wrap
	return UI.text(parent, props)
end

-- A small-caps label: bold, widely spaced.
function Theme.label(parent: Entity, props: { [string]: any }): Entity
	props.font = props.font or Theme.SANS_BOLD
	props.font_size = props.font_size or 18
	props.character_spacing = props.character_spacing or 28
	return Theme.text(parent, props)
end

-- A panel of dark frosted glass with a hairline edge.
function Theme.panel(parent: Entity, props: { [string]: any }): Entity
	props.color = props.color or Theme.INK
	props.alpha = props.alpha or 0.62
	props.corner_radius = props.corner_radius or 18
	props.raycast_target = if props.raycast_target == nil then false else props.raycast_target
	props.effects = props.effects or {
		background_blur = "Blur",
		blur_radius = 18,
		backdrop_saturation = 1.1,
		shadow = true,
		shadow_color = vector.create(0, 0, 0),
		shadow_alpha = 0.35,
		shadow_offset = vector.create(0, 14, 0),
		shadow_softness = 46,
		outline = true,
		outline_color = Theme.CREAM,
		outline_alpha = 0.12,
		outline_width = 1.5,
		outline_position = "Inside",
	}
	return UI.image(parent, props)
end

-- A button: a rounded plate of `color` with a spaced label on it, lighter under the pointer
-- and outlined when it has the keyboard's or gamepad's focus.
function Theme.button(parent: Entity, props: { [string]: any }, label: string, color: vector, ink: vector): Entity
	props.text = ""
	props.normal_color = vector.create(1, 1, 1)
	props.hover_color = vector.create(1.12, 1.12, 1.12)
	props.pressed_color = vector.create(0.85, 0.85, 0.85)
	props.disabled_color = vector.create(1, 1, 1)
	local b = UI.button(parent, props)
	local img: any = b:get_component("UI Image")
	img.color = color
	img.alpha = 1
	img.corner_radius = 30
	Theme.label(b, {
		name = "Label",
		anchor = "stretch",
		text = label,
		font = Theme.SANS_BLACK,
		font_size = 20,
		character_spacing = 30,
		color = ink,
	})
	return b
end

-- Points of a five-pointed star round `c` (pixels, y down), for a UI Line.
function Theme.star(c: vector, r: number): { vector }
	local pts = {}
	for i = 0, 9 do
		local a = math.rad(-90 + i * 36)
		local rr = if i % 2 == 0 then r else r * 0.45
		table.insert(pts, vector.create(c.x + math.cos(a) * rr, c.y + math.sin(a) * rr, 0))
	end
	return pts
end

-- 12,345: thousands apart.
function Theme.number(n: number): string
	local s = tostring(math.floor(n + 0.5))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end

-- Easing: quick out, gentle landing.
function Theme.ease_out(t: number): number
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) * (1 - t) * (1 - t)
end

function Theme.ease_in_out(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

return Theme
