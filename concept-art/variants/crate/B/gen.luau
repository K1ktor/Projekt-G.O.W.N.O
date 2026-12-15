-- Mystery Capsule crate generator (variant B): sci-fi supply pod / gacha capsule
local G = {}

local function hx(c) c = c:gsub("#", "") return tonumber(c:sub(1,2),16), tonumber(c:sub(3,4),16), tonumber(c:sub(5,6),16) end
local function toh(r, g, b)
	local f = function(v) return math.floor(math.clamp(v, 0, 255) + 0.5) end
	return string.format("#%02x%02x%02x", f(r), f(g), f(b))
end
local function mix(a, b, k) local r1,g1,b1 = hx(a) local r2,g2,b2 = hx(b) return toh(r1+(r2-r1)*k, g1+(g2-g1)*k, b1+(b2-b1)*k) end
local function dark(c, k) return mix(c, "#000000", k) end
local function light(c, k) return mix(c, "#ffffff", k) end
local function lum(c) local r,g,b = hx(c) return 0.3*r + 0.59*g + 0.11*b end
local function rd(v) return math.floor(v*1000 + 0.5)/1000 end
local rad = math.rad

function G.build(p)
	local t = p.order or 1
	local tags = {}
	for _, v in ipairs(p.tags or {}) do tags[v] = true end
	local parts = {}
	local function add(n, s, size, pos, c, m, ex)
		local q = { n = n, s = s or "Block", size = {rd(size[1]), rd(size[2]), rd(size[3])},
			p = {rd(pos[1]), rd(pos[2]), rd(pos[3])}, c = c, m = m or "SmoothPlastic", g = "body" }
		if ex then for k, v in pairs(ex) do q[k] = v end end
		table.insert(parts, q)
		return q
	end
	local UP = {0, 0, 90}   -- upright cylinder
	local FWD = {0, 90, 0}  -- cylinder axis along Z

	local C = p.color or "#888888"
	local L = lum(C)
	local glow = L < 70 and light(mix(C, "#9a3cff", 0.85), 0.15) or light(C, 0.15)
	local cls = (t <= 2 and "scrap") or (t <= 4 and "metal") or (t <= 8 and "neon") or (t <= 10 and "energy") or "void"
	local hover = t >= 5
	local box = tags.block
	local D = hover and 2.6 or 3.0
	local R = D/2
	local H = 2.3
	local yb = hover and 0.95 or 0.55
	local floatLid = t >= 11
	local yt = yb + H
	local ym = yb + H*0.48

	-- palette per class
	local bodyC, bodyM, trimC, trimM
	if cls == "scrap" then
		bodyC = t == 1 and C or mix(C, "#7a7f85", 0.5); bodyM = t == 1 and "Plastic" or "Concrete"
		trimC = dark(mix(C, "#5a5650", 0.6), 0.25); trimM = "Metal"
	elseif cls == "metal" then
		bodyC = C; bodyM = (t == 4) and "Foil" or "Metal"
		trimC = dark(C, 0.35); trimM = "Metal"
	elseif cls == "neon" then
		bodyC = mix(C, "#14141e", 0.82); bodyM = "SmoothPlastic"
		trimC = mix(C, "#2a2a36", 0.6); trimM = "Metal"
	elseif cls == "energy" then
		bodyC = mix(C, "#ffffff", 0.08); bodyM = "Glass"
		trimC = mix(C, "#ffffff", 0.75); trimM = "Metal"
	else
		bodyC = (L < 70) and "#0b0612" or dark(C, 0.15); bodyM = (L < 70) and "Glass" or "Foil"
		trimC = (L < 70) and "#1c0f2e" or light(C, 0.4); trimM = "Metal"
	end
	if tags.space then bodyC = mix(C, "#0a0820", 0.55); bodyM = "Glass" end
	if tags.brainrot then bodyC = mix(C, "#ffffff", 0.1); bodyM = "SmoothPlastic"; trimC = "#ffe14a" end

	------------------------------------------------------------------ base / legs / hover
	if cls == "scrap" then
		for i = 0, 3 do
			local a = rad(45 + 90*i)
			add("Leg"..i, "Block", {0.5, 0.65, 0.5}, {math.sin(a)*R*0.72, 0.325, -math.cos(a)*R*0.72}, trimC, "Metal", {r = {0, -(45 + 90*i), 0}})
		end
		add("BaseRing", "Cylinder", {0.3, D + 0.1, D + 0.1}, {0, yb + 0.15, 0}, trimC, trimM, {r = UP})
	elseif cls == "metal" then
		add("PedestalFoot", "Cylinder", {0.3, D + 0.6, D + 0.6}, {0, 0.15, 0}, trimC, "Metal", {r = UP})
		add("PedestalNeck", "Cylinder", {0.3, D - 0.2, D - 0.2}, {0, 0.42, 0}, dark(trimC, 0.3), "Metal", {r = UP})
		add("BaseRing", "Cylinder", {0.25, D + 0.16, D + 0.16}, {0, yb + 0.12, 0}, trimC, trimM, {r = UP})
	else
		-- hover emitter + glowing pad + beam, pod floats above
		local pad = (t >= 9) and 3.6 or 3.2
		add("Emitter", "Cylinder", {0.25, D*0.75, D*0.75}, {0, 0.125, 0}, "#1a1a24", "Metal", {r = UP})
		add("HoverPad", "Cylinder", {0.06, pad, pad}, {0, 0.32, 0}, glow, "Neon", {r = UP, t = 0.45, g = "float"})
		add("HoverBeam", "Cylinder", {yb - 0.25, D*0.42, D*0.42}, {0, 0.25 + (yb - 0.25)/2, 0}, glow, "Neon", {r = UP, t = 0.55})
		add("Thruster", "Cylinder", {0.3, D*0.6, D*0.6}, {0, yb - 0.1, 0}, trimC, "Metal", {r = UP})
		add("BaseRing", "Cylinder", {0.14, D + 0.12, D + 0.12}, {0, yb + 0.07, 0}, glow, "Neon", {r = UP})
	end

	------------------------------------------------------------------ main body
	if box then
		add("PodBody", "Block", {D, H, D}, {0, yb + H/2, 0}, bodyC, bodyM)
	else
		add("PodBody", "Cylinder", {H, D, D}, {0, yb + H/2, 0}, bodyC, bodyM, {r = UP})
		if bodyM == "Glass" then -- glassy outer shell: dark inner core cylinder so it reads solid
			add("PodInner", "Cylinder", {H - 0.1, D - 0.3, D - 0.3}, {0, yb + H/2, 0}, dark(C, 0.6), "SmoothPlastic", {r = UP})
		end
	end
	local topBandC = (cls == "scrap" or cls == "metal") and trimC or glow
	local topBandM = (cls == "scrap" or cls == "metal") and trimM or "Neon"
	if box then
		add("TopBand", "Block", {D + 0.14, 0.2, D + 0.14}, {0, yt - 0.1, 0}, topBandC, topBandM)
	else
		add("TopBand", "Cylinder", {0.2, D + 0.14, D + 0.14}, {0, yt - 0.1, 0}, topBandC, topBandM, {r = UP})
	end

	-- side tech panels / strips (angles from front; 0 = front)
	local stripCols = {"#ff3df2", "#3dfff0", "#fff23d"}
	if cls == "scrap" then
		add("PatchL", "Block", {0.12, 0.9, 1.0}, {R + 0.0, ym + 0.35, 0.3}, mix(bodyC, "#4a4a4a", 0.5), "Metal", {r = {0, 0, 6}})
		add("PatchR", "Block", {0.12, 0.7, 0.9}, {-R - 0.0, ym - 0.3, 0.1}, mix(bodyC, "#a05a2a", 0.5), "Metal", {r = {0, 0, -5}})
		add("HazardBand", "Cylinder", {0.32, D + 0.08, D + 0.08}, {0, yb + H*0.85, 0}, "#e8b820", "Plastic", {r = UP})
		for i = 0, 3 do
			local a = rad(30 + 100*i)
			add("Bolt"..i, "Ball", {0.22, 0.22, 0.22}, {math.sin(a)*(R + 0.03), yt - 0.55, -math.cos(a)*(R + 0.03)}, "#8a8a8a", "Metal")
		end
		add("ExhaustPipe", "Cylinder", {1.4, 0.35, 0.35}, {R*0.55, yb + 1.2, R*0.85}, trimC, "Metal", {r = UP})
	elseif cls == "metal" then
		for i = 0, 3 do
			local ang = 45 + 90*i
			local a = rad(ang)
			add("Rib"..i, "Block", {0.28, H - 0.3, 0.28}, {math.sin(a)*R, yb + H/2, -math.cos(a)*R}, trimC, "Metal", {r = {0, -ang, 0}})
		end
		add("MidBand", "Cylinder", {0.16, D + 0.1, D + 0.1}, {0, yb + 0.5, 0}, trimC, "Metal", {r = UP})
		if t >= 4 then
			for i = 0, 1 do
				local ang = 90 + 180*i
				local a = rad(ang)
				add("Gem"..i, "Block", {0.42, 0.42, 0.42}, {math.sin(a)*(R + 0.08), ym, -math.cos(a)*(R + 0.08)}, "#ff3060", "Glass", {r = {45, 0, 45}})
			end
		end
	else
		local angs = {90, 180, 270}
		for i, ang in ipairs(angs) do
			local a = rad(ang)
			local sc = tags.brainrot and stripCols[i] or glow
			add("Strip"..i, "Block", {0.18, H - 0.5, 0.18}, {math.sin(a)*(R + 0.03), yb + H/2, -math.cos(a)*(R + 0.03)}, sc, "Neon", {r = {0, -ang, 0}})
		end
		for i, ang in ipairs({50, 310}) do
			local a = rad(ang)
			add("Panel"..i, "Block", {0.7, 1.4, 0.12}, {math.sin(a)*(R - 0.02), ym, -math.cos(a)*(R - 0.02)}, trimC, "Metal", {r = {0, -ang, 0}})
		end
	end

	------------------------------------------------------------------ core window with "?" silhouette
	local wd = box and 1.6 or (hover and 1.55 or 1.65)
	local wz = -R
	local winC = (cls == "scrap") and light(C, 0.55) or glow
	local winM = (cls == "scrap") and "SmoothPlastic" or "Neon"
	if box then
		add("WindowFrame", "Block", {wd + 0.35, wd + 0.35, 0.2}, {0, ym, wz - 0.05}, trimC, "Metal")
		add("WindowGlow", "Block", {wd, wd, 0.2}, {0, ym, wz - 0.1}, winC, winM)
	else
		add("WindowFrame", "Cylinder", {0.8, wd + 0.35, wd + 0.35}, {0, ym, wz + 0.3}, trimC, "Metal", {r = FWD})
		add("WindowGlow", "Cylinder", {0.8, wd, wd}, {0, ym, wz + 0.25}, winC, winM, {r = FWD})
	end
	if tags.parody then -- camera-lens style outer ring + REC light
		add("LensRing", "Cylinder", {0.5, wd + 0.6, wd + 0.6}, {0, ym, wz + 0.4}, "#202020", "Metal", {r = FWD})
		add("RecLight", "Ball", {0.3, 0.3, 0.3}, {0.95, yt - 0.35, -math.cos(math.asin(0.95/R))*R - 0.05}, "#ff2030", "Neon")
	end
	local u = wd/7.5
	local qz = wz - (box and 0.25 or 0.2)
	local qc = (cls == "scrap") and dark(C, 0.6) or mix(C, "#0a0a12", 0.85)
	local Q = { {0, 2.25, 2.4, 0.9}, {-1.05, 1.55, 0.9, 0.7}, {1.05, 1.35, 0.9, 1.5}, {0.4, 0.45, 1.3, 0.8}, {0, -0.35, 0.9, 1.1}, {0, -1.85, 0.9, 0.9} }
	for i, q in ipairs(Q) do
		add("Mark"..i, "Block", {q[3]*u, q[4]*u, 0.1}, {q[1]*u, ym + q[2]*u - 0.05*u, qz}, qc, "SmoothPlastic")
	end

	------------------------------------------------------------------ inner (opening reveal)
	local coreC = (L < 70) and "#e6c8ff" or light(C, 0.5)
	add("InnerCore", "Ball", {D*0.55, D*0.55, D*0.55}, {0, ym + 0.2, 0}, coreC, "Neon", {g = "inner"})
	for i = 0, 2 do
		add("BurstRay"..i, "Block", {0.12, H - 0.4, D*0.7}, {0, yb + H/2 + 0.1, 0}, coreC, "Neon", {g = "inner", r = {0, 60*i, 0}, t = 0.2})
	end

	------------------------------------------------------------------ lid / top cap (separable)
	local ly = floatLid and (yt + 0.35) or yt   -- top tiers: cap hovers above the pod
	local lidG = {g = "lid"}
	local function lid(n, s, size, pos, c, m, ex)
		ex = ex or {}
		ex.g = "lid"
		return add(n, s, size, pos, c, m, ex)
	end
	if box then
		lid("CapStep1", "Block", {D + 0.1, 0.35, D + 0.1}, {0, ly + 0.175, 0}, trimC, "Metal")
		lid("CapStep2", "Block", {D*0.7, 0.35, D*0.7}, {0, ly + 0.525, 0}, bodyC, bodyM == "Glass" and "SmoothPlastic" or bodyM)
		lid("CapStep3", "Block", {D*0.4, 0.3, D*0.4}, {0, ly + 0.85, 0}, glow, "Neon")
		lid("CapPixel", "Block", {0.35, 0.35, 0.35}, {0, ly + 1.2, 0}, trimC, "Metal")
	elseif cls == "scrap" then
		lid("CapPlate", "Cylinder", {0.35, D + 0.18, D + 0.18}, {0, ly + 0.175, 0}, trimC, "Metal", {r = UP})
		lid("CapHub", "Cylinder", {0.3, D*0.6, D*0.6}, {0, ly + 0.5, 0}, mix(bodyC, "#555555", 0.4), "Metal", {r = UP})
		lid("HandleL", "Block", {0.18, 0.5, 0.18}, {0.55, ly + 0.9, 0}, "#3a3a3a", "Metal")
		lid("HandleR", "Block", {0.18, 0.5, 0.18}, {-0.55, ly + 0.9, 0}, "#3a3a3a", "Metal")
		lid("HandleBar", "Block", {1.3, 0.18, 0.22}, {0, ly + 1.15, 0}, "#3a3a3a", "Metal")
	else
		local domeC = (cls == "metal") and C or light(glow, 0.2)
		local domeM = (cls == "metal") and bodyM or "Glass"
		lid("CapRim", "Cylinder", {0.28, D + 0.2, D + 0.2}, {0, ly + 0.14, 0}, trimC, "Metal", {r = UP})
		if domeM == "Glass" then
			lid("DomeGlow", "Ball", {D*0.45, D*0.45, D*0.45}, {0, ly + 0.45, 0}, glow, "Neon")
		end
		lid("Dome", "Ellipsoid", {D*0.92, 1.5, D*0.92}, {0, ly + 0.25, 0}, domeC, domeM)
		lid("TipStem", "Cylinder", {0.4, 0.22, 0.22}, {0, ly + 1.15, 0}, trimC, "Metal", {r = UP})
		lid("TipBeacon", "Ball", {0.45, 0.45, 0.45}, {0, ly + 1.45, 0}, (cls == "metal") and (t >= 4 and "#ff3060" or "#ffffff") or glow,
			(cls == "metal") and "Glass" or "Neon")
	end
	if floatLid then -- energy tether between body and hovering cap
		add("CapTether", "Cylinder", {0.4, D*0.5, D*0.5}, {0, yt + 0.17, 0}, glow, "Neon", {r = UP, t = 0.35})
	end

	------------------------------------------------------------------ tag flavour
	if tags.brainrot then
		for i, sx in ipairs({-1, 1}) do
			lid("Eye"..i, "Ball", {0.62, 0.62, 0.62}, {sx*0.42, ly + 0.55, -0.92}, "#ffffff", "SmoothPlastic")
			lid("Pupil"..i, "Ball", {0.3, 0.3, 0.3}, {sx*0.42 + (i == 1 and 0.08 or -0.1), ly + 0.5 + (i == 1 and 0.05 or -0.04), -1.2}, "#111111", "SmoothPlastic")
		end
		lid("PropHub", "Cylinder", {0.25, 0.3, 0.3}, {0, ly + 1.8, 0}, "#ff3df2", "SmoothPlastic", {r = UP})
		lid("PropBlade1", "Block", {1.6, 0.08, 0.32}, {0, ly + 1.95, 0}, "#3dfff0", "SmoothPlastic", {r = {0, 25, 8}})
		lid("PropBlade2", "Block", {0.32, 0.08, 1.6}, {0, ly + 1.95, 0}, "#fff23d", "SmoothPlastic", {r = {0, 25, -8}})
	end
	if tags.parody then
		local py = 5.0
		add("PlaySign", "Block", {1.5, 1.0, 0.2}, {0, py, 0}, "#ff2030", "SmoothPlastic", {g = "float"})
		add("PlayTri1", "Wedge", {0.12, 0.3, 0.55}, {0.12, py + 0.15, -0.1}, "#ffffff", "SmoothPlastic", {g = "float", r = {0, 90, 180}})
		add("PlayTri2", "Wedge", {0.12, 0.3, 0.55}, {0.12, py - 0.15, -0.1}, "#ffffff", "SmoothPlastic", {g = "float", r = {0, 90, 0}})
	end
	if tags.space then
		local stars = { {1.6, 4.9, -0.9}, {-1.7, 4.3, 0.6}, {1.2, 5.3, 1.3}, {-1.0, 5.2, -1.4}, {1.85, 3.0, 0.5} }
		for i, s in ipairs(stars) do
			add("Star"..i, "Block", {0.2, 0.2, 0.2}, s, "#ffffff", "Neon", {g = "float", r = {45, 45, 0}})
		end
		add("MiniPlanet", "Ball", {0.7, 0.7, 0.7}, {-1.45, 4.95, -0.4}, "#ff9a3c", "SmoothPlastic", {g = "float"})
		add("PlanetRing", "Cylinder", {0.04, 1.15, 1.15}, {-1.45, 4.95, -0.4}, "#ffe0a0", "Neon", {g = "float", r = {0, 0, 70}})
	end

	------------------------------------------------------------------ floating bits & orbit rings (high tiers)
	if t >= 6 and not tags.space and not tags.parody then
		local n = (t >= 11) and 4 or 3
		for i = 1, n do
			local a = rad(30 + 360/n*(i - 1))
			local sz = box and 0.4 or 0.3
			add("FloatBit"..i, "Block", {sz, sz, sz}, {math.sin(a)*1.7, 4.6 + 0.35*((i % 2)), -math.cos(a)*1.7}, glow, "Neon", {g = "float", r = {box and 0 or 45, box and 0 or 45, 0}})
		end
	end
	local function ring(name, yc, r, tilt, spin, n, c)
		for i = 0, n - 1 do
			local phi = 360/n*i + spin
			local x0, z0 = r*math.cos(rad(phi)), r*math.sin(rad(phi))
			local y = -z0*math.sin(rad(tilt))
			local z = z0*math.cos(rad(tilt))
			local seg = 2*math.pi*r/n*1.02
			add(name..i, "Block", {seg, 0.12, 0.12}, {x0, yc + y, z}, c, "Neon", {g = "float", r = {tilt, -(phi + 90), 0}})
		end
	end
	if t >= 7 then
		ring("OrbitA", ym + 0.1, 1.8, 18, 0, (t >= 11) and 8 or 10, glow)
	end
	if t >= 11 then
		local c2 = (L < 70) and "#ff40d0" or "#ffffff"
		ring("OrbitB", ym + 0.1, 1.8, -24, 22, 8, c2)
	end
	if t >= 11 and not tags.parody then
		add("Aura", "Ellipsoid", {3.9, 4.6, 3.9}, {0, 2.6, 0}, glow, "ForceField", {g = "float"})
	end

	return { id = p.id, title = p.name or p.id, parts = parts }
end

G.samples = {
	{id = "cardboard", name = "Cardboard Crate", order = 1, color = "#AA8250", tags = {}},
	{id = "silver", name = "Silver Crate", order = 3, color = "#AABED2", tags = {}},
	{id = "gold", name = "Gold Crate", order = 4, color = "#FFC828", tags = {}},
	{id = "neon", name = "Neon Crate", order = 5, color = "#00FFB4", tags = {}},
	{id = "brainrot", name = "Brainrot Crate", order = 6, color = "#FF00C8", tags = {"brainrot"}},
	{id = "galaxy", name = "Galaxy Crate", order = 9, color = "#5A28C8", tags = {"space"}},
	{id = "void", name = "Void Crate", order = 11, color = "#0A0014", tags = {}},
	{id = "viral", name = "Viral Crate", order = 12, color = "#FFE600", tags = {"parody"}},
}

return G
