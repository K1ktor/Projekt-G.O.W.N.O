--!nonstrict
-- Influencer style: extruded pixel art, everything snapped to one cube grid.
local K = require(script.Parent.StyleKit)
local G = {}
G.info = { order = 3, name = "PIXEL VOXEL", note = "pixel art made of cubes" }

local U = 0.34 -- one pixel in studs
-- s skin, h hair, c shirt, d shirt shade, p pants, o shoe, w white, k black, a accent, x hat, y hat shade, g gold, m mouth
local HAIR = {
	"....hhhhhh....",
	"...hhhhhhhh...",
}
local HATS = {
	Cap = { "....xxxxxx....", "...xxxxxxxx..." },
	Crown = { "...g..gg..g...", "...gggaaggg...", "...hhhhhhhh..." },
	Horns = { "..a........a..", "..qq......qq..", "...qhhhhhhq...", "...hhhhhhhh..." },
}
local BODY = {
	"...hssssssh...",
	"...ssssssss...",
	"...ssssssss...",
	"...ssssssss...",
	"....ssssss....",
	"..cccccccccc..",
	".cccccccccccc.",
	".ccdccccccdcc.",
	".ccdccccccdcc.",
	"...dccccccdcc.",
	"...dcccccc.ss.",
	"....dddddd.ss.",
	"....pppppp....",
	"....ppppppp...",
	"...ppp..ppp...",
	"...ppp..ppp...",
	"...ooo..ooo...",
}
-- thin front layer: face and shirt print, anchored to the BODY rows above
local FACE = {
	[1] = "....hh..hh....",
	[2] = "....wk..kw....",
	[3] = "....wk..kw....",
	[5] = ".....mmmm.....",
	[7] = "......aa......",
	[8] = ".....awwa.....",
	[9] = "......aa......",
	[16] = "...aa....aa...",
}
local DEPTH = { s = 4, h = 5, c = 3, d = 3, p = 3, o = 4, x = 5.4, y = 5, g = 4.6, a = 4.8, q = 1.6 }

-- merge equal pixels into rectangles, so the figure stays cheap
local function merge(rows, emit)
	local used = {}
	for r, row in ipairs(rows) do
		for col = 1, #row do
			local ch = string.sub(row, col, col)
			if ch ~= "." and not used[r * 100 + col] then
				local c2 = col
				while string.sub(row, c2 + 1, c2 + 1) == ch and not used[r * 100 + c2 + 1] do
					c2 += 1
				end
				local r2 = r
				while rows[r2 + 1] and string.sub(rows[r2 + 1], col, c2) == string.rep(ch, c2 - col + 1) and not used[(r2 + 1) * 100 + col] do
					r2 += 1
				end
				for i = r, r2 do
					for j = col, c2 do
						used[i * 100 + j] = true
					end
				end
				emit(ch, col, c2, r, r2)
			end
		end
	end
end

G.shoulder = { 1.7, 3.2, 0 } -- the raised arm swings around this point
local SKIP = { "PixelShade", "Blush" } -- details left out in the game (P.lite)

function G.build(P)
	local b = K.new("Plastic")
	local pal = { s = P.skin, h = if P.hairStyle == "bald" then P.skin else P.hair, c = P.color, d = K.dark(P.color, 0.25), p = P.pants, o = P.shoe, w = K.WHITE, k = if P.eyes == "white" then K.WHITE else K.BLACK, a = P.accent, x = P.hatColor, y = K.dark(P.hatColor, 0.25), g = K.GOLD, m = "#7A2230", q = P.hatColor }
	local own = K.ownHair(P)
	local top = if P.hat == "Horns" and not own then {} else HATS[P.hat] or (if own then HAIR else {})
	local rows = {}
	for _, r in ipairs(top) do
		table.insert(rows, r)
	end
	for _, r in ipairs(BODY) do
		table.insert(rows, r)
	end
	local n = #rows
	local function X(c1, c2)
		return (7 - (c1 + c2 - 1) / 2) * U -- column 1 = the viewer's left = +X
	end
	merge(rows, function(ch, c1, c2, r1, r2)
		local neon = ch == "a" and P.hat == "Horns"
		b:box("Px_" .. ch, { (c2 - c1 + 1) * U, (r2 - r1 + 1) * U, (if neon then 1.6 else DEPTH[ch] or 3) * U }, { X(c1, c2), (n - (r1 + r2) / 2 + 0.5) * U, 0 }, pal[ch], { g = if r2 <= #top + 5 then "head" else "body", m = neon and "Neon" or nil })
	end)
	local front = {}
	for r = 1, #BODY do
		front[r] = if r >= 7 and r <= 9 and P.top then ".............." elseif r == 1 and P.hairStyle == "bald" then "....kk..kk...." else FACE[r] or ".............."
	end
	merge(front, function(ch, c1, c2, r1, r2)
		local z = -(if r1 <= 5 then 2 else 1.5) * U
		b:box("Print_" .. ch, { (c2 - c1 + 1) * U, (r2 - r1 + 1) * U, 0.2 }, { X(c1, c2), (n - #top - (r1 + r2) / 2 + 0.5) * U, z }, pal[ch], { g = if r2 <= 5 then "head" else "body" })
	end)
	-- checker pixels: skin and shirt shading, like a hand-made texture
	local y0 = (n - #top) * U
	if own or P.hat == "Cap" then
		b:box("HairBack", { 8 * U, 3 * U, U }, { 0, y0 - 1.5 * U, 2 * U }, P.hair, { g = "head" })
	end
	b:box("Blush", { U, U, 0.2 }, { 3.5 * U, y0 - 3.5 * U, -2 * U }, K.mix(P.skin, "#FF5A5A", 0.35), { g = "head" })
	b:box("Blush", { U, U, 0.2 }, { -3.5 * U, y0 - 3.5 * U, -2 * U }, K.mix(P.skin, "#FF5A5A", 0.35), { g = "head" })
	b:box("PixelShade", { U, U, 0.18 }, { 2.5 * U, y0 - 10.5 * U, -1.5 * U }, pal.d)
	b:box("PixelShade", { U, U, 0.18 }, { -1.5 * U, y0 - 9.5 * U, -1.5 * U }, pal.d)
	b:box("PixelShade", { U, U, 0.18 }, { -2.5 * U, y0 - 5.5 * U, -1.5 * U }, K.light(P.color, 0.3))
	if P.hat == "Cap" then
		b:box("Bill", { 8 * U, U, 3 * U }, { 0, y0 + 0.5 * U, -4 * U }, pal.y, { g = "head" })
		b:box("CapLogo", { 2 * U, U, 0.2 }, { 0, y0 + 1.5 * U, -2.7 * U }, K.WHITE, { g = "head" })
	end
	-- right arm (viewer's left) reaches forward with a pixel phone
	b:box("ArmR", { 2 * U, 2 * U, 4 * U }, { 5 * U, y0 - 8 * U, -3 * U }, P.color, { g = "armR" })
	b:box("HandR", { 2 * U, 2 * U, U }, { 5 * U, y0 - 8 * U, -5.5 * U }, P.skin, { g = "armR" })
	b:box("Phone", { 2 * U, 4 * U, U / 2 }, { 5 * U, y0 - 5 * U, -5.75 * U }, K.BLACK, { g = "armR" })
	b:box("PhoneScreen", { 1.6 * U, 3.4 * U, 0.08 }, { 5 * U, y0 - 5 * U, -5.45 * U }, P.accent, { g = "armR", m = "Neon" })
	b.snap = U / 2
	b:chest(P, { y = y0 - 8.5 * U, z = -1.5 * U, w = 6 * U, h = 5 * U })
	b:traits(P, { y = y0 - 2.5 * U, w = 8 * U, h = 5 * U, d = 4 * U, top = y0, eye = y0 - 2 * U, mouth = y0 - 4.5 * U, ex = 1.5 * U, fz = -2 * U - 0.08 })
	if P.prop ~= "dumbbell" then
		b:prop(P, { -5 * U, y0 - 11.5 * U, -0.2 }, { scale = 1.1 })
	end
	b.snap = nil
	if P.prop == "dumbbell" then
		local dy = y0 - 12.5 * U
		b:box("Bar", { 5 * U, U, U }, { -5 * U, dy, 0 }, "#B9BEC6")
		b:box("Plate", { U, 3 * U, 3 * U }, { -3.4 * U, dy, 0 }, "#2A2C33")
		b:box("Plate", { U, 3 * U, 3 * U }, { -6.9 * U, dy, 0 }, "#2A2C33")
	end
	return K.finish(b, P, "voxel", SKIP)
end

G.samples = K.Characters
return G
