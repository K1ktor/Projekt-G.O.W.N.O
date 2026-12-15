-- Sky-island kit generator, variant C: "Sci-fi sky platforms"
-- Octagonal metal-rimmed land chunks held up by anti-gravity cores, neon bridges, holo level gates.
local G = {}

local function hx(c) c = c:gsub("#","") return tonumber(c:sub(1,2),16), tonumber(c:sub(3,4),16), tonumber(c:sub(5,6),16) end
local function toh(r,g,b)
	local function cl(v) return math.max(0, math.min(255, math.floor(v+0.5))) end
	return string.format("#%02X%02X%02X", cl(r), cl(g), cl(b))
end
local function mix(a,b,t) local r1,g1,b1 = hx(a) local r2,g2,b2 = hx(b) return toh(r1+(r2-r1)*t, g1+(g2-g1)*t, b1+(b2-b1)*t) end
local function dark(c,t) return mix(c,"#000000",t) end
local function light(c,t) return mix(c,"#FFFFFF",t) end
local function rd(v) return math.floor(v*100+0.5)/100 end

local function rng(seed)
	local s = (math.floor(seed or 1) * 9301 + 49297) % 233280
	return function(a, b)
		s = (s * 9301 + 49297) % 233280
		local f = s / 233280
		if a then return a + (b - a) * f end
		return f
	end
end

local METAL, METAL_L, METAL_D = "#3A404C", "#8A94A6", "#22262E"

local BIOMES = {
	meadow = { top="#5BC236", soil="#7A5534", rock="#5E5866", neon="#00E5FF", neon2="#FFE14D", title="Meadow" },
	forest = { top="#2F8A3A", soil="#5A3E26", rock="#4A4652", neon="#7CFF3B", neon2="#00E5FF", title="Forest" },
	desert = { top="#E0A85A", soil="#C98E4E", rock="#A9693A", neon="#FF8A00", neon2="#FF3B6B", title="Desert" },
	snow   = { top="#F2F8FF", soil="#C9DDF0", rock="#6E7A8C", neon="#59C8FF", neon2="#B98CFF", title="Snow" },
	neon   = { top="#1E1838", soil="#2A2148", rock="#2A2140", neon="#FF2BD6", neon2="#00F0FF", title="Neon City" },
}

-- regular N-gon slab (N even) from N/2 rotated blocks, apothem A
local function polygon(add, name, N, A, h, y, c, m, rot)
	local s = 2 * A * math.tan(math.pi / N)
	for k = 0, N/2 - 1 do
		add{ n=name..k, size={rd(2*A), h, rd(s)}, p={0, y, 0}, r={0, rd((rot or 0) + k*360/N), 0}, c=c, m=m }
	end
end

local function digitSegs(d)
	local map = { [0]="abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg" }
	return map[d] or ""
end

-- 7-seg digit; front plane at z, digit centre (x0,y0). +X is viewer's LEFT from the front.
local function digit(add, d, x0, y0, z, W, H, T, c)
	local segs = digitSegs(d)
	local R, L = x0 - (W/2 - T/2), x0 + (W/2 - T/2) -- viewer right / left
	local defs = {
		a = { {W, T}, {x0, y0 + H/2 - T/2} },
		g = { {W - 2*T + 0.2, T}, {x0, y0} },
		d = { {W, T}, {x0, y0 - H/2 + T/2} },
		b = { {T, H/2}, {R, y0 + H/4} },
		c = { {T, H/2}, {R, y0 - H/4} },
		f = { {T, H/2}, {L, y0 + H/4} },
		e = { {T, H/2}, {L, y0 - H/4} },
	}
	for i = 1, #segs do
		local k = segs:sub(i, i)
		local sd = defs[k]
		add{ n="Digit"..d.."_"..k, size={sd[1][1], sd[1][2], 0.6}, p={rd(sd[2][1]), rd(sd[2][2]), z}, c=c, m="Neon" }
	end
end

---------------------------------------------------------------- props
local function lampPost(add, x, z, B, h)
	h = h or 12
	add{ n="LampPole", s="Cylinder", size={h, 1, 1}, p={x, h/2, z}, r={0,0,90}, c=METAL_L, m="Metal" }
	add{ n="LampBase", size={2.4, 1, 2.4}, p={x, 0.5, z}, c=METAL, m="Metal" }
	add{ n="LampHead", s="Ball", size={2.4,2.4,2.4}, p={x, h + 0.8, z}, c=B.neon2, m="Neon" }
end

local function tree(add, R, x, z, B)
	local h = R(7, 11)
	add{ n="TreeTrunk", s="Cylinder", size={h, 1.6, 1.6}, p={x, h/2, z}, r={0,0,90}, c="#6B4528", m="Wood" }
	local d = R(8, 11)
	add{ n="TreeCanopy", s="Ball", size={d,d,d}, p={x, h + d*0.25, z}, c=mix(B.top, "#1E6B2A", R(0.2,0.5)), m="Grass" }
	add{ n="TreeCanopyTop", s="Ball", size={d*0.65,d*0.65,d*0.65}, p={rd(x + R(-1,1)), rd(h + d*0.7), rd(z + R(-1,1))}, c=light(B.top, 0.1), m="Grass" }
end

local function pine(add, R, x, z, B, snowy)
	local h = R(10, 15)
	add{ n="PineTrunk", s="Cylinder", size={3, 1.4, 1.4}, p={x, 1.5, z}, r={0,0,90}, c="#5A3A22", m="Wood" }
	local green = snowy and "#2E6B4A" or "#2C7A36"
	for i = 0, 2 do
		local w = (1 - i*0.28) * h * 0.55
		local hh = h * 0.36
		add{ n="PineTier"..i, size={rd(w), rd(hh), rd(w)}, p={x, rd(3 + i*h*0.24 + hh/2), z}, r={0, rd(45 + i*20), 0}, c=green, m="Grass" }
		if snowy then
			add{ n="PineSnow"..i, size={rd(w*0.8), 0.8, rd(w*0.8)}, p={x, rd(3 + i*h*0.24 + hh + 0.3), z}, r={0, rd(45 + i*20), 0}, c="#FFFFFF", m="Snow" }
		end
	end
end

local function cactus(add, R, x, z, B)
	local h = R(7, 11)
	local g = "#3FA046"
	add{ n="CactusStem", s="Cylinder", size={h, 2.2, 2.2}, p={x, h/2, z}, r={0,0,90}, c=g }
	add{ n="CactusTop", s="Ball", size={2.2,2.2,2.2}, p={x, h, z}, c=g }
	local side = R() > 0.5 and 1 or -1
	add{ n="CactusArmOut", s="Cylinder", size={2.4, 1.5, 1.5}, p={rd(x + side*1.6), rd(h*0.5), z}, c=g }
	add{ n="CactusArmUp", s="Cylinder", size={3.5, 1.5, 1.5}, p={rd(x + side*2.6), rd(h*0.5 + 1.6), z}, r={0,0,90}, c=g }
	add{ n="CactusFlower", s="Ball", size={1.2,1.2,1.2}, p={x, h + 1, z}, c="#FF5FA2" }
end

local function crystal(add, R, x, z, B, c)
	local h = R(6, 10)
	add{ n="CrystalBase", size={3, 1, 3}, p={x, 0.5, z}, r={0, 45, 0}, c=METAL, m="Metal" }
	add{ n="Crystal", size={2.2, h, 2.2}, p={x, h/2 + 0.6, z}, r={0, rd(R(0,90)), rd(R(-10,10))}, c=c, m="Neon" }
	add{ n="CrystalSmall", size={1.4, h*0.55, 1.4}, p={rd(x + 1.6), h*0.3, rd(z + 0.8)}, r={0, 20, -25}, c=light(c, 0.3), m="Glass", t=0.2 }
end

local function solar(add, x, z, ry, B)
	add{ n="SolarPost", s="Cylinder", size={3, 0.8, 0.8}, p={x, 1.5, z}, r={0,0,90}, c=METAL_L, m="Metal" }
	add{ n="SolarPanel", size={7, 0.4, 4.5}, p={x, 3.2, z}, r={0, ry, 25}, c="#1F3A7A", m="Glass", t=0 }
	add{ n="SolarEdge", size={7.2, 0.2, 0.3}, p={x, 3.5, z}, r={0, ry, 25}, c=B.neon, m="Neon" }
end

local function rockProp(add, R, x, z, c, sz)
	local s = sz or R(3, 6)
	add{ n="Boulder", size={rd(s*1.3), rd(s*0.8), rd(s)}, p={x, rd(s*0.3), z}, r={rd(R(-15,15)), rd(R(0,90)), rd(R(-10,10))}, c=c, m="Slate" }
end

local function tower(add, R, x, z, B, i)
	local h = R(14, 24)
	local w = R(5, 7)
	local col = (i % 2 == 0) and B.neon or B.neon2
	add{ n="TowerBody", size={rd(w), rd(h), rd(w)}, p={x, rd(h/2), z}, c="#2B2450", m="Glass", t=0.15 }
	add{ n="TowerCore", size={rd(w*0.6), rd(h - 1), rd(w*0.6)}, p={x, rd(h/2), z}, c=dark(col, 0.55), m="SmoothPlastic" }
	for j = 1, 3 do
		add{ n="TowerBand"..j, size={rd(w + 0.3), 0.5, rd(w + 0.3)}, p={x, rd(h * j/4), z}, c=col, m="Neon" }
	end
	add{ n="TowerCap", size={rd(w*0.3), 4, rd(w*0.3)}, p={x, rd(h + 2), z}, c=col, m="Neon" }
end

local function billboard(add, x, z, ry, B)
	add{ n="BillPole", s="Cylinder", size={8, 1, 1}, p={x, 4, z}, r={0,0,90}, c=METAL_L, m="Metal" }
	add{ n="BillScreen", size={12, 6, 0.6}, p={x, 11, z}, r={0, ry, 0}, c="#120E24", m="SmoothPlastic" }
	add{ n="BillFrame", size={12.6, 6.6, 0.4}, p={x, 11, z}, r={0, ry, 0}, c=B.neon, m="Neon" }
	-- "play button" triangle-ish glyph and like-heart blocks (generic, no logos)
	local rr = math.rad(ry)
	local fx, fz = -math.sin(rr) * 0.5, -math.cos(rr) * 0.5
	add{ n="BillGlyph", size={3.2, 3.2, 0.3}, p={rd(x + fx), 11, rd(z + fz)}, r={0, ry, 45}, c=B.neon2, m="Neon" }
end

local function holoRing(add, x, z, B)
	add{ n="HoloPad", s="Cylinder", size={0.6, 6, 6}, p={x, 0.3, z}, r={0,0,90}, c=METAL, m="Metal" }
	add{ n="HoloBeam", s="Cylinder", size={10, 3.2, 3.2}, p={x, 5.6, z}, r={0,0,90}, c=B.neon2, m="ForceField", t=0.2 }
	add{ n="HoloOrb", s="Ball", size={3,3,3}, p={x, 7, z}, c=B.neon, m="Neon" }
end

---------------------------------------------------------------- island
local function buildIsland(P, add, B, R)
	local A = P.radius or 50
	local N = 8
	local rot = 0 -- flat face toward -Z (bridge side)
	local side = 2 * A * math.tan(math.pi / N)
	local circR = A / math.cos(math.pi / N)

	-- walkable top (biome ground) + soil layer
	polygon(add, "Ground", N, A - 1, 2, -1, B.top, (P.biome == "snow") and "Snow" or ((P.biome == "desert") and "Sand" or ((P.biome == "neon") and "SmoothPlastic" or "Grass")), rot)
	polygon(add, "Soil", N, A - 0.5, 4, -4, B.soil, "Ground", rot)

	-- metal rim: segment per face + neon strip on top + neon strip on outside
	for i = 0, N - 1 do
		local phi = rot + i * 360 / N -- face normal angle (matches polygon block faces)
		local pr = math.rad(phi)
		local cx, cz = math.cos(pr), math.sin(pr)
		add{ n="Rim"..i, size={2.4, 6, rd(side + 1.6)}, p={rd(cx*(A + 0.2)), -3, rd(cz*(A + 0.2))}, r={0, rd(-phi), 0}, c=METAL, m="Metal" }
		add{ n="RimTopNeon"..i, size={0.8, 0.5, rd(side + 0.4)}, p={rd(cx*(A + 0.2)), 0.25, rd(cz*(A + 0.2))}, r={0, rd(-phi), 0}, c=B.neon, m="Neon" }
		add{ n="RimSideNeon"..i, size={0.4, 0.8, rd(side + 1.2)}, p={rd(cx*(A + 1.5)), -4.2, rd(cz*(A + 1.5))}, r={0, rd(-phi), 0}, c=B.neon2, m="Neon" }
		-- corner pylon at vertex
		local vphi = math.rad(phi + 180 / N)
		local vx, vz = math.cos(vphi) * (circR + 0.4), math.sin(vphi) * (circR + 0.4)
		add{ n="CornerPylon"..i, size={3.2, 8, 3.2}, p={rd(vx), -2, rd(vz)}, r={0, rd(-(phi + 180/N)), 0}, c=METAL_D, m="Metal" }
		add{ n="CornerCap"..i, size={2.2, 1.2, 2.2}, p={rd(vx), 2.6, rd(vz)}, r={0, rd(-(phi + 180/N) + 45), 0}, c=B.neon, m="Neon" }
		-- hover thruster under every other vertex
		if i % 2 == 0 then
			local tx, tz = math.cos(vphi) * (circR - 3), math.sin(vphi) * (circR - 3)
			add{ n="ThrusterBody"..i, s="Cylinder", size={5, 5, 5}, p={rd(tx), -9, rd(tz)}, r={0,0,90}, c=METAL_L, m="Metal" }
			add{ n="ThrusterNozzle"..i, s="Cylinder", size={1.5, 3.8, 3.8}, p={rd(tx), -12, rd(tz)}, r={0,0,90}, c=METAL_D, m="Metal" }
			add{ n="ThrusterGlow"..i, s="Cylinder", size={0.4, 3.2, 3.2}, p={rd(tx), -12.9, rd(tz)}, r={0,0,90}, c=B.neon, m="Neon" }
			add{ n="ThrusterFlame"..i, s="Ball", size={2.6, 5, 2.6}, p={rd(tx), -15, rd(tz)}, c=B.neon, m="ForceField", t=0.1 }
		end
	end

	-- landing pad markings (flat, flush, drivable)
	local padD = A * 0.62
	add{ n="PadRing", s="Cylinder", size={0.1, rd(padD), rd(padD)}, p={0, 0.03, 0}, r={0,0,90}, c=B.neon, m="Neon" }
	add{ n="PadInner", s="Cylinder", size={0.1, rd(padD - 2), rd(padD - 2)}, p={0, 0.06, 0}, r={0,0,90}, c=(P.biome=="neon") and "#2A2250" or dark(B.top, 0.18), m="Concrete" }
	add{ n="PadDot", s="Cylinder", size={0.1, 6, 6}, p={0, 0.09, 0}, r={0,0,90}, c=B.neon2, m="Neon" }
	for k = 0, 3 do
		local a = math.rad(k * 90 + 45)
		local d = padD * 0.32
		add{ n="PadChevron"..k, size={rd(padD*0.22), 0.1, 1.4}, p={rd(math.cos(a)*d), 0.09, rd(math.sin(a)*d)}, r={0, rd(-(k*90+45)), 0}, c=light(B.neon, 0.4), m="Neon" }
	end
	if P.biome == "neon" then
		-- grid lines on the dark ground
		for k = -2, 2 do
			if k ~= 0 then
				local off = k*A*0.38
				local hl = math.min(A, A*math.sqrt(2) - math.abs(off)) - 2
				add{ n="GridX"..k, size={rd(hl*2), 0.1, 0.5}, p={0, 0.02, rd(off)}, c=dark(B.neon2, 0.3), m="Neon" }
				add{ n="GridZ"..k, size={0.5, 0.1, rd(hl*2)}, p={rd(off), 0.025, 0}, c=dark(B.neon, 0.3), m="Neon" }
			end
		end
	end

	-- rocky underside: tapering octagon layers, then random chunks
	local depth = A * 0.75
	local layers = 6
	for k = 1, layers do
		local t = k / layers
		local ap = A * (1 - 0.82 * t^1.1)
		local h = depth / layers + 1
		local y = -6 - (k - 0.5) * depth / layers
		polygon(add, "Under"..k, N, rd(ap), rd(h), rd(y), mix(B.rock, dark(B.rock, 0.5), t), "Slate", rot + k * 9)
	end
	for k = 1, 10 do
		local a = R(0, 360)
		local yy = R(-depth * 0.75, -9)
		local t = (-yy - 6) / depth
		local rr = A * (1 - 0.82 * t) * R(0.75, 0.9)
		local s = R(A*0.12, A*0.18)
		add{ n="RockChunk"..k, size={rd(s), rd(s*1.4), rd(s)}, p={rd(math.cos(math.rad(a))*rr), rd(yy), rd(math.sin(math.rad(a))*rr)},
			r={rd(R(-25,25)), rd(R(0,90)), rd(R(-25,25))}, c=dark(B.rock, R(0.05, 0.35)), m="Slate" }
	end
	-- glowing energy veins on rock
	for k = 1, 4 do
		local a = math.rad(k * 90 + 20)
		local t = 0.35
		local rr = A * (1 - 0.82 * t) + 0.3
		add{ n="EnergyVein"..k, size={0.8, rd(depth*0.4), 1.2}, p={rd(math.cos(a)*rr), rd(-6 - depth*0.3), rd(math.sin(a)*rr)}, r={0, rd(-math.deg(a)), 12}, c=B.neon, m="Neon" }
	end

	-- anti-gravity engine + crystal core under the bottom
	local by = -6 - depth
	local eR = A * 0.34
	add{ n="EngineHousing", s="Cylinder", size={4, rd(eR*1.6), rd(eR*1.6)}, p={0, rd(by - 1), 0}, r={0,0,90}, c=METAL, m="Metal" }
	add{ n="EngineRingNeon", s="Cylinder", size={1, rd(eR*1.75), rd(eR*1.75)}, p={0, rd(by - 2.5), 0}, r={0,0,90}, c=B.neon, m="Neon" }
	add{ n="EngineRingPlate", s="Cylinder", size={1.2, rd(eR*1.45), rd(eR*1.45)}, p={0, rd(by - 2.6), 0}, r={0,0,90}, c=METAL_D, m="Metal" }
	for k = 0, 3 do
		local a = math.rad(k * 90 + 45)
		add{ n="EngineStrut"..k, size={1.6, rd(eR*0.55), 1.6}, p={rd(math.cos(a)*eR*0.42), rd(by - 3 - eR*0.22), rd(math.sin(a)*eR*0.42)}, r={rd(math.sin(a)*30), 0, rd(-math.cos(a)*30)}, c=METAL_L, m="Metal" }
	end
	local cs = eR * 0.95
	local cy = by - 3.5 - cs * 0.75
	add{ n="CoreCrystal", size={rd(cs), rd(cs), rd(cs)}, p={0, rd(cy), 0}, r={45, 0, 35.26}, c=B.neon2, m="Neon", g="core" }
	add{ n="CoreAura", s="Ball", size={rd(cs*1.35), rd(cs*1.35), rd(cs*1.35)}, p={0, rd(cy), 0}, c=B.neon2, m="ForceField", t=0.75, g="core" }
	add{ n="CoreHaloRing", s="Cylinder", size={0.6, rd(cs*2.1), rd(cs*2.1)}, p={0, rd(cy), 0}, r={0, 0, 80}, c=B.neon, m="Neon", g="core" }
	add{ n="CoreTip", size={rd(cs*0.35), rd(cs*1.2), rd(cs*0.35)}, p={0, rd(cy - cs*0.95), 0}, r={0, 45, 0}, c=light(B.neon2, 0.3), m="Neon", g="core" }

	-- props around the edge ring (centre stays clear)
	local nProps = math.clamp(math.floor(A / 4.5), 6, 14)
	local placed = 0
	for i = 0, nProps - 1 do
		local a = (i + R(-0.25, 0.25)) / nProps * 360 + 11
		local rr = A * R(0.72, 0.86)
		local x, z = rd(math.cos(math.rad(a)) * rr), rd(math.sin(math.rad(a)) * rr)
		-- keep a clear driving lane toward -Z (bridge entry) and +Z
		local laneOK = math.abs(x) > 14 or math.abs(z) < A * 0.4
		if laneOK then
			placed += 1
			local bi = P.biome
			local pick = (i % 3)
			if bi == "meadow" then
				if pick == 2 then lampPost(add, x, z, B) else tree(add, R, x, z, B) end
				if pick == 0 then rockProp(add, R, rd(x + 4), rd(z + 3), "#8C8794", 2.5) end
			elseif bi == "forest" then
				pine(add, R, x, z, B, false)
			elseif bi == "desert" then
				if pick == 0 then cactus(add, R, x, z, B)
				elseif pick == 1 then rockProp(add, R, x, z, B.rock) cactus(add, R, rd(x + 4), rd(z - 3), B)
				else solar(add, x, z, rd(-a), B) end
			elseif bi == "snow" then
				if pick == 1 then crystal(add, R, x, z, B, B.neon) else pine(add, R, x, z, B, true) end
				if pick == 2 then add{ n="SnowMound", s="Ellipsoid", size={7, 2.5, 5}, p={rd(x + 4), 0.3, rd(z + 2)}, c="#FFFFFF", m="Snow" } end
			elseif bi == "neon" then
				if pick == 0 then tower(add, R, x, z, B, i)
				elseif pick == 1 then billboard(add, x, z, rd(-a - 90), B)
				else holoRing(add, x, z, B) end
			end
		end
	end
	-- light posts flanking the bridge entry (-Z face)
	lampPost(add, 13, -(A - 4), B, 10)
	lampPost(add, -13, -(A - 4), B, 10)
	return B.title .. " Sky Platform"
end

---------------------------------------------------------------- bridge
local function buildBridge(P, add, B, R)
	local L = P.length or 80
	local W = 24
	add{ n="Deck", size={W, 2, L}, p={0, -1, 0}, c="#4A5160", m="DiamondPlate" }
	add{ n="DeckUnder", size={W - 4, 2, L}, p={0, -3, 0}, c=METAL_D, m="Metal" }
	add{ n="DeckSkirtL", size={1.2, 3, L}, p={W/2 + 0.6, -1.5, 0}, c=METAL_L, m="Metal" }
	add{ n="DeckSkirtR", size={1.2, 3, L}, p={-W/2 - 0.6, -1.5, 0}, c=METAL_L, m="Metal" }
	add{ n="SkirtNeonL", size={0.3, 0.6, L}, p={W/2 + 1.3, -1.6, 0}, c=B.neon, m="Neon" }
	add{ n="SkirtNeonR", size={0.3, 0.6, L}, p={-W/2 - 1.3, -1.6, 0}, c=B.neon, m="Neon" }
	-- road guide lines
	add{ n="GuideL", size={0.6, 0.1, L}, p={W/2 - 2, 0.03, 0}, c=B.neon, m="Neon" }
	add{ n="GuideR", size={0.6, 0.1, L}, p={-W/2 + 2, 0.03, 0}, c=B.neon, m="Neon" }
	local nd = math.floor(L / 10)
	for i = 0, nd - 1 do
		local z = -L/2 + (i + 0.5) * L / nd
		add{ n="CenterDash"..i, size={0.6, 0.1, 4}, p={0, 0.03, rd(z)}, c=B.neon2, m="Neon" }
	end
	-- railings: posts + two light-beam rails + glass guard
	local np = math.max(2, math.floor(L / 16) + 1)
	for _, sx in ipairs({1, -1}) do
		local x = sx * (W/2 + 0.2)
		for i = 0, np - 1 do
			local z = -L/2 + 1 + i * (L - 2) / (np - 1)
			add{ n="RailPost", size={1, 5, 1}, p={x, 2.5, rd(z)}, c=METAL_L, m="Metal" }
			add{ n="RailPostCap", size={1.3, 0.5, 1.3}, p={x, 5.25, rd(z)}, c=B.neon2, m="Neon" }
		end
		add{ n="RailBeamTop", size={0.5, 0.5, L - 2}, p={x, 4.6, 0}, c=B.neon, m="Neon" }
		add{ n="RailBeamLow", size={0.4, 0.4, L - 2}, p={x, 2.2, 0}, c=B.neon, m="Neon" }
		add{ n="RailGlass", size={0.2, 4, L - 2}, p={x, 2.5, 0}, c=light(B.neon, 0.5), m="Glass", t=0.6 }
	end
	-- hover pylons underneath
	local nh = math.max(1, math.floor(L / 40))
	for i = 1, nh do
		local z = -L/2 + i * L / (nh + 1)
		add{ n="HoverKeel", size={8, 6, 6}, p={0, -7, rd(z)}, c=METAL, m="Metal" }
		add{ n="HoverKeelL", size={3, 4, 6}, p={7, -5.5, rd(z)}, r={0,0,-30}, c=METAL_L, m="Metal" }
		add{ n="HoverKeelR", size={3, 4, 6}, p={-7, -5.5, rd(z)}, r={0,0,30}, c=METAL_L, m="Metal" }
		add{ n="HoverDisk", s="Cylinder", size={1, 7, 7}, p={0, -10.5, rd(z)}, r={0,0,90}, c=B.neon, m="Neon" }
		add{ n="HoverBeam", s="Cylinder", size={8, 3.5, 3.5}, p={0, -15, rd(z)}, r={0,0,90}, c=B.neon, m="ForceField", t=0.55 }
	end
	-- truss strip under the deck
	local nt = math.floor(L / 12)
	for i = 0, nt - 1 do
		local z = -L/2 + (i + 0.5) * L / nt
		add{ n="UnderRib", size={W - 2, 1.2, 1.2}, p={0, -4.6, rd(z)}, c=METAL_L, m="Metal" }
	end
	-- end lights
	for _, sz in ipairs({-1, 1}) do
		for _, sx in ipairs({1, -1}) do
			add{ n="EndBeacon", s="Cylinder", size={7, 1.6, 1.6}, p={sx * (W/2 + 0.2), 3.5, sz * (L/2 - 0.5)}, r={0,0,90}, c=METAL_D, m="Metal" }
			add{ n="EndBeaconLight", s="Ball", size={2.2,2.2,2.2}, p={sx * (W/2 + 0.2), 7.5, sz * (L/2 - 0.5)}, c=B.neon2, m="Neon" }
		end
	end
	return "Hover Bridge"
end

---------------------------------------------------------------- gate
local function buildGate(P, add, B, R)
	local lvl = math.max(0, math.floor(P.level or 10))
	local road = 24
	local hw = road/2 + 3      -- pillar centre x
	local H = 24
	-- base plate across road
	add{ n="GateSill", size={road + 12, 0.6, 6}, p={0, 0.3, 0}, c=METAL, m="DiamondPlate" }
	add{ n="SillNeon", size={road, 0.1, 0.6}, p={0, 0.65, -2.4}, c=B.neon2, m="Neon" }
	for _, sx in ipairs({1, -1}) do
		local x = sx * hw
		add{ n="PillarBase", size={8, 3, 8}, p={x, 1.5, 0}, c=METAL_D, m="Metal" }
		add{ n="Pillar", size={5, H, 5}, p={x, H/2 + 1, 0}, c=METAL, m="Metal" }
		add{ n="PillarFin", size={2, H - 4, 7}, p={rd(x + sx*2.6), H/2, 0}, c=METAL_L, m="Metal" }
		add{ n="PillarNeonF", size={0.6, H - 2, 0.4}, p={rd(x - sx*1.8), H/2 + 1, -2.6}, c=B.neon, m="Neon" }
		add{ n="PillarNeonB", size={0.6, H - 2, 0.4}, p={rd(x - sx*1.8), H/2 + 1, 2.6}, c=B.neon, m="Neon" }
		add{ n="PillarNeonO", size={0.4, H - 6, 0.6}, p={rd(x + sx*3.7), H/2, 0}, c=B.neon2, m="Neon" }
		add{ n="Emitter", s="Cylinder", size={2, 2.6, 2.6}, p={rd(x - sx*2.6), H*0.5, 0}, c=B.neon2, m="Neon" }
		add{ n="PillarTop", size={6, 1.4, 6}, p={x, H + 1.7, 0}, r={0, 45, 0}, c=B.neon, m="Neon" }
	end
	-- top header carrying the level number
	local hy = H + 6
	add{ n="Header", size={road + 18, 10, 4}, p={0, hy, 0}, c=METAL_D, m="Metal" }
	add{ n="HeaderFrameTop", size={road + 18.4, 0.6, 4.4}, p={0, hy + 5.1, 0}, c=B.neon, m="Neon" }
	add{ n="HeaderFrameBot", size={road + 18.4, 0.6, 4.4}, p={0, hy - 5.1, 0}, c=B.neon, m="Neon" }
	add{ n="HeaderWingL", size={6, 6, 3}, p={road/2 + 12, hy + 1, 0}, r={0, 0, 45}, c=METAL, m="Metal" }
	add{ n="HeaderWingR", size={6, 6, 3}, p={-road/2 - 12, hy + 1, 0}, r={0, 0, 45}, c=METAL, m="Metal" }
	add{ n="HeaderScreen", size={road + 14, 8.4, 0.3}, p={0, hy, -2.1}, c="#0E0B1E", m="SmoothPlastic" }
	add{ n="HeaderScreenBack", size={road + 14, 8.4, 0.3}, p={0, hy, 2.1}, c="#0E0B1E", m="SmoothPlastic" }
	-- "LV" + digits, viewer-left (+X) to viewer-right (-X)
	local str = tostring(lvl)
	local dW, dH, dT = 4.4, 7, 1
	local gap = 1.4
	-- "LV" glyph: L and V from bars
	local lx = (road + 14)/2 - 3.2
	local zf = -2.45
	add{ n="GlyphL_v", size={0.8, 5, 0.6}, p={lx + 0.8, hy, zf}, c=B.neon2, m="Neon" }
	add{ n="GlyphL_h", size={2.4, 0.8, 0.6}, p={lx, hy - 2.1, zf}, c=B.neon2, m="Neon" }
	add{ n="GlyphV_a", size={0.8, 5.2, 0.6}, p={lx - 2.6, hy, zf}, r={0, 0, -14}, c=B.neon2, m="Neon" }
	add{ n="GlyphV_b", size={0.8, 5.2, 0.6}, p={lx - 4.0, hy, zf}, r={0, 0, 14}, c=B.neon2, m="Neon" }
	local total = #str * dW + (#str - 1) * gap
	local start = total/2 - dW/2 - 2.5
	for i = 1, #str do
		local d = tonumber(str:sub(i, i))
		digit(add, d, rd(start - (i - 1) * (dW + gap)), hy, zf, dW, dH, dT, B.neon)
	end
	-- lock icon on the viewer-right
	local kx = -(road + 14)/2 + 3.5
	add{ n="LockBody", size={3.6, 3, 0.6}, p={kx, hy - 1.3, zf}, c="#FFD23C", m="Neon" }
	add{ n="LockShackleL", size={0.7, 2.4, 0.6}, p={kx + 1.2, hy + 1.2, zf}, c="#FFD23C", m="Neon" }
	add{ n="LockShackleR", size={0.7, 2.4, 0.6}, p={kx - 1.2, hy + 1.2, zf}, c="#FFD23C", m="Neon" }
	add{ n="LockShackleT", size={3.1, 0.7, 0.6}, p={kx, hy + 2.4, zf}, c="#FFD23C", m="Neon" }
	-- back face also shows the digits (simpler: just the number)
	for i = 1, #str do
		local d = tonumber(str:sub(i, i))
		-- mirrored order for viewers at +Z
		digit(add, d, rd(-(total/2 - dW/2) + (i - 1) * (dW + gap)), hy, 2.45, dW, dH, dT, B.neon)
	end
	-- holographic portal frame inside the arch
	add{ n="HoloFrameTop", size={road, 0.5, 0.5}, p={0, H - 1, -1}, c=B.neon2, m="Neon" }
	add{ n="HoloFrameMid", size={road, 0.3, 0.3}, p={0, H*0.5, -1.2}, c=light(B.neon2, 0.3), m="Neon", t=0.3 }
	add{ n="Barrier", size={road + 1, H - 1, 0.6}, p={0, (H - 1)/2 + 0.6, 0}, c=B.neon, m="ForceField", t=0.25, g="barrier" }
	add{ n="BarrierTint", size={road + 1, H - 1, 0.2}, p={0, (H - 1)/2 + 0.6, 0.6}, c=B.neon, m="Glass", t=0.8, g="barrier" }
	for k = 1, 3 do
		add{ n="ScanLine"..k, size={road, 0.25, 0.2}, p={0, rd(k * H/4), -0.45}, c=light(B.neon, 0.5), m="Neon", t=0.2, g="barrier" }
	end
	-- warning chevrons on the road in front
	for k = -2, 2 do
		add{ n="Chevron"..k, size={3, 0.1, 1.2}, p={k * 5, 0.05, -6}, r={0, 35, 0}, c="#FFD23C", m="Neon" }
	end
	return "Level " .. lvl .. " Gate"
end

function G.build(P)
	local parts = {}
	local function add(t) t.g = t.g or "body" parts[#parts+1] = t return t end
	local B = BIOMES[P.biome or "meadow"] or BIOMES.meadow
	local R = rng(P.seed or 1)
	local title
	if P.kind == "bridge" then title = buildBridge(P, add, B, R)
	elseif P.kind == "gate" then title = buildGate(P, add, B, R)
	else title = buildIsland(P, add, B, R) end
	-- optional lift (preview only): raise everything so the floating underside clears the y=0 viewer floor
	if P.lift then for _, pt in ipairs(parts) do pt.p[2] = rd(pt.p[2] + P.lift) end end
	return { id = P.id or "sky_island", title = title, parts = parts }
end

G.samples = {
	{ id="isl_meadow", kind="island", biome="meadow", radius=60, seed=11, lift=80 },
	{ id="isl_desert", kind="island", biome="desert", radius=50, seed=23, lift=68 },
	{ id="isl_snow",   kind="island", biome="snow",   radius=50, seed=37, lift=68 },
	{ id="isl_neon",   kind="island", biome="neon",   radius=50, seed=41, lift=68 },
	{ id="bridge",     kind="bridge", biome="meadow", length=80, seed=5, lift=20 },
	{ id="gate_lvl10", kind="gate",   biome="neon",   level=10,  seed=7 },
}
return G
