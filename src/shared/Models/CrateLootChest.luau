-- Loot Chest crate generator (variant A)
local G = {}

local function hx(c) c = c:gsub("#","") return tonumber(c:sub(1,2),16), tonumber(c:sub(3,4),16), tonumber(c:sub(5,6),16) end
local function tohex(r,g,b)
	local function cl(v) return math.max(0, math.min(255, math.floor(v+0.5))) end
	return string.format("#%02X%02X%02X", cl(r), cl(g), cl(b))
end
local function mix(a, b, t) local r1,g1,b1 = hx(a) local r2,g2,b2 = hx(b) return tohex(r1+(r2-r1)*t, g1+(g2-g1)*t, b1+(b2-b1)*t) end
local function dark(c, t) return mix(c, "#000000", t) end
local function light(c, t) return mix(c, "#FFFFFF", t) end
local function lum(c) local r,g,b = hx(c) return (0.3*r+0.59*g+0.11*b)/255 end
local function has(tags, t) for _, v in ipairs(tags or {}) do if v == t then return true end end return false end

local GOLD, GOLDD, BLACK = "#FFC83C", "#C88A14", "#14101A"
local RAINBOW = {"#FF3B3B","#FF9F1C","#FFE600","#3BFF6B","#1CC8FF","#B03BFF","#FF00C8"}

function G.build(p)
	local order, col, tags = p.order or 1, p.color or "#AA8250", p.tags or {}
	local brain, block, space, parody = has(tags,"brainrot"), has(tags,"block"), has(tags,"space"), has(tags,"parody")
	local parts = {}
	local function add(t) t.g = t.g or "body" parts[#parts+1] = t return t end
	local rad = math.rad

	-- dimensions grow a little with tier
	local W = 3.0 + 0.06*order
	local D = W*0.72
	local Hb = 1.7 + 0.04*order
	local LB = 0.4
	local chest = order >= 3
	local hL = chest and (0.6 + 0.03*order) or 0
	local lidTop = Hb + (chest and LB or 0.3) + hL

	-- palette per tier
	local bodyC, bodyM, trimC, trimM = col, "SmoothPlastic", dark(col,0.35), "SmoothPlastic"
	local glow = (lum(col) < 0.15) and "#B400FF" or light(col, 0.15)
	if order == 1 then bodyM = "Fabric"
	elseif order == 2 then bodyM = "Wood"; trimC = "#7A7A82"; trimM = "Metal"
	elseif order <= 4 then bodyC = dark(col, 0.2); bodyM = "Metal"; trimC = light(col, 0.45); trimM = "Metal"
		if order == 4 then bodyC = "#6B3F1E"; bodyM = "Wood"; trimC = col; trimM = "Foil" end
	elseif order <= 7 then bodyC = dark(col, 0.78); bodyM = "SmoothPlastic"; trimC = col; trimM = "Neon"
	else bodyC = dark(col, 0.55); bodyM = "SmoothPlastic"; trimC = GOLD; trimM = "Foil" end
	local void = lum(col) < 0.15
	if void then bodyC = "#120A1E"; bodyM = "SmoothPlastic"; trimC = "#3A2452"; trimM = "Metal" end
	if brain then trimC = "#7CFF00" end
	if block then bodyC = "#3C3C44"; bodyM = "Concrete"; trimC = col; trimM = "Neon" end
	if space then bodyC = dark(col, 0.6) end
	local seamNeon = order >= 5
	local seamC = order >= 5 and glow or trimC

	-- ===== BODY =====
	add{n="Body", size={W,Hb,D}, p={0,Hb/2,0}, c=bodyC, m=bodyM}

	if not chest then
		-- simple box: flat lid with overhang
		add{n="Lid", size={W+0.12,0.3,D+0.12}, p={0,Hb+0.15,0}, c=dark(bodyC,0.08), m=bodyM, g="lid"}
		if order == 1 then
			add{n="FlapSeam", size={W+0.13,0.04,0.06}, p={0,Hb+0.31,0}, c=dark(col,0.45), g="lid"}
			add{n="TapeLid", size={0.7,0.04,D+0.16}, p={0,Hb+0.32,0}, c="#E8D9A8", m="Plastic", g="lid"}
			add{n="TapeLidFront", size={0.7,0.32,0.04}, p={0,Hb+0.15,-D/2-0.08}, c="#E8D9A8", m="Plastic", g="lid"}
			add{n="TapeFront", size={0.7,0.7,0.04}, p={0,Hb-0.35,-D/2-0.02}, c="#E8D9A8", m="Plastic"}
			add{n="TapeLidBack", size={0.7,0.32,0.04}, p={0,Hb+0.15,D/2+0.08}, c="#E8D9A8", m="Plastic", g="lid"}
			add{n="TapeBack", size={0.7,0.7,0.04}, p={0,Hb-0.35,D/2+0.02}, c="#E8D9A8", m="Plastic"}
			add{n="FragileMark", size={0.9,0.5,0.03}, p={W*0.28,Hb*0.4,-D/2-0.015}, c="#C0392B"}
			add{n="ArrowUp", size={0.12,0.5,0.03}, p={-W*0.3,Hb*0.45,-D/2-0.015}, c=dark(col,0.5)}
		else
			for i = 1, 2 do -- plank grooves
				local y = Hb*i/3
				add{n="GrooveF"..i, size={W+0.02,0.06,D+0.02}, p={0,y,0}, c=dark(bodyC,0.4), m="Wood"}
			end
			for ix = -1, 1, 2 do for iz = -1, 1, 2 do
				add{n="Post", size={0.3,Hb,0.3}, p={ix*(W/2-0.12),Hb/2,iz*(D/2-0.12)}, c=light(bodyC,0.15), m="Wood"}
			end end
			add{n="LatchPlate", size={0.6,0.5,0.1}, p={0,Hb-0.3,-D/2-0.08}, c=trimC, m=trimM}
			add{n="LatchHasp", size={0.34,0.45,0.08}, p={0,Hb+0.05,-D/2-0.13}, c=trimC, m=trimM, g="lid"}
		end
	else
		-- ===== CHEST BODY TRIM =====
		add{n="BottomRim", size={W+0.12,0.24,D+0.12}, p={0,0.12,0}, c=trimC, m=(trimM=="Neon") and "Metal" or trimM}
		add{n=seamNeon and "GlowSeam" or "TopRim", size={W+0.14,0.16,D+0.14}, p={0,Hb-0.08,0}, c=seamC, m=seamNeon and "Neon" or trimM}
		for ix = -1, 1, 2 do for iz = -1, 1, 2 do
			if block then
				add{n="CornerCube", size={0.55,0.55,0.55}, p={ix*W/2,0.5,iz*D/2}, c=col, m="Neon"}
			else
				add{n="CornerCap", size={0.36,Hb-0.1,0.36}, p={ix*(W/2-0.1),Hb/2,iz*(D/2-0.1)}, c=(trimM=="Neon") and dark(col,0.3) or trimC, m=(trimM=="Neon") and "Metal" or trimM}
			end
		end end

		-- ===== LID =====
		local yb = Hb + LB/2
		add{n="LidBase", size={W+0.06,LB,D+0.06}, p={0,yb,0}, c=bodyC, m=bodyM, g="lid"}
		add{n="LidSlopeFront", s="Wedge", size={W,hL,D/2}, p={0,Hb+LB+hL/2,-D/4}, c=bodyC, m=bodyM, g="lid"}
		add{n="LidSlopeBack", s="Wedge", size={W,hL,D/2}, p={0,Hb+LB+hL/2,D/4}, r={0,180,0}, c=bodyC, m=bodyM, g="lid"}
		add{n="RidgeBar", s="Cylinder", size={W+0.14,0.3,0.3}, p={0,lidTop,0}, c=trimC, m=trimM, g="lid"}
		-- straps over lid & body
		local a = math.atan(hL/(D/2))
		local sl = math.sqrt(hL*hL + D*D/4)
		local ymid = Hb + LB + hL/2
		local off = 0.05
		for ix = -1, 1, 2 do
			local x = ix*W*0.3
			add{n="StrapSlopeF", size={0.38,0.1,sl+0.04}, p={x, ymid+off*math.cos(a), -D/4-off*math.sin(a)}, r={-math.deg(a),0,0}, c=trimC, m=trimM, g="lid"}
			add{n="StrapSlopeB", size={0.38,0.1,sl+0.04}, p={x, ymid+off*math.cos(a), D/4+off*math.sin(a)}, r={math.deg(a),0,0}, c=trimC, m=trimM, g="lid"}
			add{n="StrapLidF", size={0.38,LB+0.02,0.1}, p={x,yb,-D/2-0.06}, c=trimC, m=trimM, g="lid"}
			add{n="StrapLidB", size={0.38,LB+0.02,0.1}, p={x,yb,D/2+0.06}, c=trimC, m=trimM, g="lid"}
			if not block then
				add{n="StrapBodyF", size={0.38,Hb-0.3,0.1}, p={x,Hb/2,-D/2-0.05}, c=(trimM=="Neon") and dark(col,0.3) or trimC, m=(trimM=="Neon") and "Metal" or trimM}
			end
		end

		-- ===== LOCK =====
		local zf = -D/2
		if parody then
			add{n="PlayPlate", size={1.3,0.95,0.16}, p={0,Hb-0.62,zf-0.1}, c="#E8202A", m="SmoothPlastic"}
			add{n="PlayTriTop", s="Wedge", size={0.08,0.28,0.5}, p={0.05,Hb-0.62+0.14,zf-0.2}, r={0,90,0}, c="#FFFFFF", m="Neon"}
			add{n="PlayTriBot", s="Wedge", size={0.08,0.28,0.5}, p={0.05,Hb-0.62-0.14,zf-0.2}, r={0,90,180}, c="#FFFFFF", m="Neon"}
			add{n="Hasp", size={0.45,0.5,0.1}, p={0,Hb+0.05,zf-0.12}, c=trimC, m=trimM, g="lid"}
		else
			add{n="LockPlate", size={0.95,1.0,0.14}, p={0,Hb-0.55,zf-0.09}, c=(trimM=="Neon") and "#2A2A33" or trimC, m="Metal"}
			if order >= 6 then
				add{n="LockGem", s="Ball", size={0.55,0.55,0.55}, p={0,Hb-0.6,zf-0.2}, c=glow, m="Neon"}
			else
				add{n="Keyhole", s="Ball", size={0.26,0.26,0.26}, p={0,Hb-0.48,zf-0.15}, c=BLACK}
				add{n="KeySlot", size={0.1,0.3,0.06}, p={0,Hb-0.7,zf-0.17}, c=BLACK}
			end
			add{n="Hasp", size={0.5,0.55,0.12}, p={0,Hb+0.02,zf-0.13}, c=(trimM=="Neon") and col or trimC, m=trimM, g="lid"}
		end

		-- top-tier gems on the lid
		if order >= 8 then
			local gc = brain and "#00FFFF" or (lum(col) < 0.15 and "#B400FF" or light(col,0.2))
			add{n="RidgeGem", s="Ball", size={0.55,0.55,0.55}, p={0,lidTop+0.15,0}, c=gc, m="Neon", g="lid"}
			for ix = -1, 1, 2 do
				add{n="LidGem", s="Block", size={0.3,0.3,0.3}, p={ix*W*0.3, yb, -D/2-0.13}, r={0,0,45}, c=gc, m="Neon", g="lid"}
			end
		end
	end

	-- ===== TAG FLAVOUR (body/lid) =====
	if brain and chest then
		local ey = Hb + LB + hL*0.45
		for ix = -1, 1, 2 do
			add{n="Eye", s="Ball", size={0.7,0.7,0.7}, p={ix*0.55, ey, -D/4-0.05}, c="#FFFFFF", g="lid"}
			add{n="Pupil", s="Ball", size={0.32,0.32,0.32}, p={ix*0.55+(ix>0 and 0.1 or -0.05), ey-0.08, -D/4-0.33}, c=BLACK, g="lid"}
		end
		add{n="Tongue", s="Ellipsoid", size={0.5,0.9,0.12}, p={-0.8, Hb-0.2, -D/2-0.12}, r={0,0,-8}, c="#FF5A8C", g="lid"}
	end
	if space then
		local dots = {{-0.9,0.5},{1.1,0.9},{-0.4,1.2},{0.6,0.35},{-1.2,1.1}}
		for i, d in ipairs(dots) do
			add{n="Star", s="Ball", size={0.22,0.22,0.22}, p={d[1], d[2], -D/2-0.06}, c="#FFFFFF", m="Neon"}
		end
	end
	if block then
		local pts = {{-0.8,0.6},{0.9,1.0},{0.5,0.4}}
		for i, d in ipairs(pts) do
			add{n="Pixel", size={0.4,0.4,0.06}, p={d[1], d[2], -D/2-0.02}, c=(i==2) and "#6A6A74" or "#25252B", m="Concrete"}
		end
	end

	if void and chest then
		local cr = {{0.9,0.9,30},{1.15,0.45,-40},{-1.0,0.7,-25}}
		for i, q in ipairs(cr) do
			add{n="VoidCrack"..i, size={0.09,0.8,0.05}, p={q[1], q[2], -D/2-0.03}, r={0,0,q[3]}, c=glow, m="Neon"}
		end
	end

	-- ===== INNER (opening light) =====
	local yIn = Hb + 0.05
	add{n="InnerGlow", size={W-0.4,0.06,D-0.4}, p={0,yIn,0}, c=glow, m="Neon", g="inner"}
	add{n="LightCore", s="Ball", size={1.3,1.3,1.3}, p={0,Hb+0.7,0}, c=light(glow,0.5), m="Neon", t=0.25, g="inner"}
	local nr = math.min(5, 3 + math.floor(order/4))
	local L = math.min(2.0 + order*0.05, (4.4 - Hb - 0.2)/math.cos(math.rad(28)))
	for i = 1, nr do
		local phi = rad(i*360/nr + 15)
		local tl = rad(28)
		local dx, dy, dz = -math.sin(tl)*math.cos(phi), math.cos(tl), math.sin(tl)*math.sin(phi)
		add{n="Ray"..i, size={0.12,L,0.12}, p={dx*L/2, Hb+0.2+dy*L/2, dz*L/2}, r={0, math.deg(phi), 28}, c=light(glow,0.35), m="Neon", t=0.2, g="inner"}
	end

	-- ===== FLOATING ORNAMENTS =====
	local function ring(cnt, R, H, size, fn)
		for i = 1, cnt do
			local phi = rad(i*360/cnt + 20)
			fn(i, math.cos(phi)*R, H + (i%2)*0.15, math.sin(phi)*R)
		end
	end
	local Hf = math.min(lidTop + 0.6, 4.6)
	if brain then
		local shapes = {"Ball","Block","Ball","Block","Ellipsoid"}
		ring(5, 1.75, Hf, 0, function(i,x,y,z)
			add{n="Chaos"..i, s=shapes[i], size={0.45,0.45,i==5 and 0.8 or 0.45}, p={x,y+(i%3)*0.2,z}, r={i*37,i*53,i*21}, c=RAINBOW[i], m="Neon", g="float"}
		end)
	elseif space then
		add{n="Planet", s="Ball", size={0.9,0.9,0.9}, p={-W*0.35, Hf+0.4, 0.2}, c="#FF8A3D", m="SmoothPlastic", g="float"}
		add{n="PlanetRing", s="Cylinder", size={0.06,1.6,1.6}, p={-W*0.35, Hf+0.4, 0.2}, r={0,0,70}, c="#FFD9A0", m="Neon", t=0.3, g="float"}
		add{n="Moon", s="Ball", size={0.45,0.45,0.45}, p={W*0.38, Hf+0.2, -0.3}, c="#9EE7FF", m="Neon", g="float"}
		for i = 1, 3 do
			add{n="FloatStar"..i, size={0.28,0.28,0.28}, p={(i-2)*1.0, Hf+0.6+(i%2)*0.3, D*0.3}, r={45,45,0}, c="#FFFFFF", m="Neon", g="float"}
		end
	elseif block then
		ring(4, 1.75, Hf-0.2, 0, function(i,x,y,z)
			add{n="FloatCube"..i, size={0.5,0.5,0.5}, p={x,y,z}, c=(i%2==0) and col or "#4A4A55", m=(i%2==0) and "Neon" or "Concrete", g="float"}
		end)
	elseif order >= 5 then
		local cnt = (order >= 8) and 4 or 2
		if parody then cnt = 0 end
		ring(cnt, 1.7, Hf, 0, function(i,x,y,z)
			add{n="FloatGem"..i, size={0.38,0.38,0.38}, p={x,y,z}, r={45,35,0}, c=(order>=8 and i%2==0) and GOLD or glow, m="Neon", g="float"}
		end)
	end
	if parody then
		local py = math.min(lidTop + 1.1, 5.0)
		add{n="FloatPlayBtn", size={1.3,0.9,0.18}, p={0, py, 0}, c="#E8202A", m="Neon", g="float"}
		add{n="FloatPlayTop", s="Wedge", size={0.1,0.25,0.45}, p={0.05,py+0.125,-0.12}, r={0,90,0}, c="#FFFFFF", m="Neon", g="float"}
		add{n="FloatPlayBot", s="Wedge", size={0.1,0.25,0.45}, p={0.05,py-0.125,-0.12}, r={0,90,180}, c="#FFFFFF", m="Neon", g="float"}
	end
	if order >= 11 then -- otherworldly halo
		local R, H, n = W*0.48, 5.1, 6
		local seg = 2*R*math.tan(math.pi/n) + 0.05
		for i = 1, n do
			local phi = rad(i*360/n)
			add{n="Halo"..i, size={seg,0.14,0.14}, p={math.cos(phi)*R, H, math.sin(phi)*R}, r={0, -(math.deg(phi)+90), 0}, c=(order==12) and GOLD or glow, m="Neon", g="float"}
		end
	end

	return { id = p.id, title = p.name or p.id, parts = parts }
end

G.samples = {
	{id="cardboard", name="Cardboard Crate", order=1, color="#AA8250", tags={}},
	{id="silver", name="Silver Crate", order=3, color="#AABED2", tags={}},
	{id="gold", name="Gold Crate", order=4, color="#FFC828", tags={}},
	{id="neon", name="Neon Crate", order=5, color="#00FFB4", tags={}},
	{id="brainrot", name="Brainrot Crate", order=6, color="#FF00C8", tags={"brainrot"}},
	{id="galaxy", name="Galaxy Crate", order=9, color="#5A28C8", tags={"space"}},
	{id="void", name="Void Crate", order=11, color="#0A0014", tags={}},
	{id="viral", name="Viral Crate", order=12, color="#FFE600", tags={"parody"}},
}
return G
