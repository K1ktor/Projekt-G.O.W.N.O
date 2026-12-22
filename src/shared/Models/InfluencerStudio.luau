-- Content-creator diorama: influencer figure on a mini studio set. Pure Luau.
local G = {}

local RAR = { Common=1, Uncommon=2, Rare=3, Epic=4, Legendary=5, Mythic=6, Godly=7, Secret=8 }
local RCOL = { "#BEBEBE","#5ADC5A","#4696FF","#B450FF","#FFB41E","#FF3C5A","#FFFF78","#141414" }
local GOLD, WHITE, BLACK = "#FFB000", "#FFFFFF", "#111111"
local MAXP = 85

local function h2r(h) h = h:gsub("#","") return tonumber(h:sub(1,2),16), tonumber(h:sub(3,4),16), tonumber(h:sub(5,6),16) end
local function r2h(r,g,b)
	local function c(v) return math.clamp(math.floor(v+0.5),0,255) end
	return string.format("#%02X%02X%02X", c(r), c(g), c(b))
end
local function mix(a,b,t) local r1,g1,b1=h2r(a) local r2,g2,b2=h2r(b) return r2h(r1+(r2-r1)*t, g1+(g2-g1)*t, b1+(b2-b1)*t) end
local function dk(a,t) return mix(a,"#000000",t) end
local function lt(a,t) return mix(a,"#FFFFFF",t) end
local function lum(a) local r,g,b=h2r(a) return (0.3*r+0.59*g+0.11*b)/255 end
local function has(list, v) for _,x in ipairs(list or {}) do if x==v then return true end end return false end
local function kw(name, words)
	for word in string.gmatch(string.lower(name or ""), "%a+") do
		for _,w in ipairs(words) do if word == w or (#w >= 4 and string.sub(word,1,#w) == w) then return true end end
	end
	return false
end
local function hash(s) local h=7 for i=1,#s do h=(h*31+string.byte(s,i))%100003 end return h end

function G.build(P)
	local parts = {}
	local function add(n, s, size, p, c, m, g, r, t)
		local q = { n=n, s=s, size=size, p=p, c=c, m=m or "SmoothPlastic", g=g or "body" }
		if r then q.r = r end
		if t then q.t = t end
		table.insert(parts, q) return q
	end
	local function opt(...) if #parts < MAXP then return add(...) end end

	local tier = RAR[P.rarity] or 1
	local rc = RCOL[tier]
	local col = P.color or "#888888"
	local tags = P.tags or {}
	local brain, block, space, parody = has(tags,"brainrot"), has(tags,"block"), has(tags,"space"), has(tags,"parody")
	local hsh = hash(P.id or "x")
	local secret = tier == 8
	local glowc = secret and "#E0E0FF" or rc       -- colour used for neon accents
	local metal = tier >= 5 and GOLD or "#C8CDD2"

	------------------------------------------------------------------ PODIUM / SET
	local H = ({0.5,0.6,0.7,0.8,0.9,1.0,1.1,1.1})[tier]
	local W = 5.8
	local slabC, slabM = "#BEBEBE", "Plastic"
	if tier == 2 then slabC, slabM = "#9A6A3E", "Wood"
	elseif tier == 3 or tier == 4 then slabC, slabM = "#EDEBE6", "Marble"
	elseif tier == 5 then slabC, slabM = "#F2EEE6", "Marble"
	elseif tier == 6 then slabC, slabM = "#2A2228", "Marble"
	elseif tier == 7 then slabC, slabM = "#1A1440", "Glass"
	elseif tier == 8 then slabC, slabM = "#0A0A0A", "SmoothPlastic" end
	if space and tier <= 4 then slabC, slabM = "#26305A", "SmoothPlastic" end

	if tier >= 4 then
		add("StepLow","Block",{W,0.4,W},{0,0.2,0}, dk(slabC,0.25), slabM, "set")
		add("StageTop","Block",{W-0.6,H-0.4,W-0.6},{0,0.4+(H-0.4)/2,0}, slabC, slabM, "set")
		-- glowing lip around the upper stage
		add("StageLip","Block",{W-0.45,0.14,W-0.45},{0,H-0.12,0}, glowc, "Neon", "set")
		if tier >= 5 then add("GoldRim","Block",{W+0.05,0.12,W+0.05},{0,0.36,0}, GOLD, "SmoothPlastic", "set") end
	else
		add("Slab","Block",{W,H,W},{0,H/2,0}, slabC, slabM, "set")
		if tier == 2 then add("SlabTop","Block",{W-0.5,0.06,W-0.5},{0,H+0.03,0}, lt(slabC,0.25), "Wood", "set") end
		if tier >= 2 then add("Trim","Block",{W+0.08,0.2,W+0.08},{0,H-0.16,0}, rc, "SmoothPlastic", "set") end
	end
	if tier == 7 then
		-- galaxy floor: star dots
		for i=1,3 do local a=i*2.1+hsh%5 local rr=1.6+(i%3)*0.35
			add("FloorStar","Ball",{0.18,0.18,0.18},{math.cos(a)*rr, H+0.02, math.sin(a)*rr-0.2}, i%2==0 and "#FFFFFF" or "#B4F0FF","Neon","set") end
	end
	if tier >= 6 then
		add("GlowRing","Cylinder",{0.06,3.2,3.2},{0,H+0.03,0.3}, glowc, "Neon", "set", {0,0,90}, 0.35)
	end

	-- back wall (the studio backdrop), taller with rarity
	local wallH = 2.6 + tier*0.3
	local wallC = space and "#141A3C" or dk(col, 0.45)
	if lum(col) < 0.12 then wallC = "#3A3A44" end
	if secret then wallC = "#050505" end
	local wz = W/2 - 0.2
	add("BackWall","Block",{W-0.4,wallH,0.25},{0,H+wallH/2,wz}, wallC, tier>=6 and "Marble" or "SmoothPlastic", "set")
	-- rarity banner strip on top of wall (big readable colour band)
	add("WallBand","Block",{W-0.3,0.45,0.35},{0,H+wallH-0.1,wz}, glowc, tier>=4 and "Neon" or "SmoothPlastic", "set")
	if tier >= 5 then
		add("WallGoldL","Block",{0.3,wallH+0.1,0.35},{-(W-0.4)/2,H+wallH/2,wz}, GOLD, "SmoothPlastic", "set")
		add("WallGoldR","Block",{0.3,wallH+0.1,0.35},{(W-0.4)/2,H+wallH/2,wz}, GOLD, "SmoothPlastic", "set")
	end
	-- LIVE / REC sign on wall
	local fz = wz - 0.15
	add("LiveSign","Block",{0.8,0.6,0.08},{-1.65,H+wallH-0.75,fz}, "#1A1A1A", "SmoothPlastic", "set")
	add("LiveDot","Ball",{0.4,0.4,0.4},{-1.65,H+wallH-0.75,fz-0.08}, "#FF2030", "Neon", "set")
	-- follower counter / like heart on the wall (right side)
	add("HeartL","Block",{0.42,0.42,0.08},{1.55,H+wallH-0.72,fz}, "#FF3C78", tier>=3 and "Neon" or "SmoothPlastic", "set", {0,0,45})
	add("HeartR","Block",{0.42,0.42,0.08},{1.81,H+wallH-0.72,fz}, "#FF3C78", tier>=3 and "Neon" or "SmoothPlastic", "set", {0,0,45})
	add("HeartBot","Block",{0.5,0.5,0.08},{1.68,H+wallH-0.95,fz-0.01}, "#FF3C78", tier>=3 and "Neon" or "SmoothPlastic", "set", {0,0,45})

	------------------------------------------------------------------ CHARACTER
	local cz = 0.35
	local skins = {"#F2C9A0","#E0AC7E","#C68A5E","#8D5A3B","#FFDCC0","#B87850"}
	local skin = P.skin or skins[hsh % #skins + 1]
	local hairs = {"#2A1A10","#5A3A1E","#E8C060","#111111","#A0522D","#D0D0D8"}
	local hair = P.hair or hairs[(hsh//7) % #hairs + 1]
	local shirt = col
	local pants = lum(col) < 0.15 and "#3A4A6A" or dk(col, 0.6)
	if lum(col) > 0.6 then pants = "#2E2E3A" end
	local shoe = tier >= 5 and WHITE or "#EDEDED"
	local accent = lum(col) > 0.55 and "#222222" or WHITE

	-- legs + shoes
	for i,sx in ipairs({-0.45,0.45}) do
		add("Shoe"..i,"Block",{0.8,0.35,1.05},{sx,H+0.175,cz-0.1}, shoe, "SmoothPlastic")
		add("Leg"..i,"Block",{0.78,1.5,0.78},{sx,H+0.35+0.75,cz}, pants, block and "SmoothPlastic" or "Fabric")
	end
	if tier >= 4 then add("Soles","Block",{1.75,0.1,1.1},{0,H+0.05,cz-0.1}, glowc, "Neon") end
	local tY = H + 1.85
	local torsoW = kw(P.name,{"gym","bro","buff","lift","fit"}) and 2.3 or 1.95
	add("Torso","Block",{torsoW,2.0,1.0},{0,tY+1.0,cz}, shirt, "SmoothPlastic")
	-- shirt logo (fictional): diamond badge
	local lz = cz - 0.52
	add("LogoBadge","Block",{0.75,0.55,0.06},{0,tY+0.8,lz}, accent, "SmoothPlastic")
	add("LogoGem","Block",{0.26,0.26,0.06},{0,tY+0.8,lz-0.05}, tier>=3 and rc or WHITE, tier>=4 and "Neon" or "SmoothPlastic", "body", {0,0,45})
	-- left arm (down)
	local ax = torsoW/2 + 0.36
	add("ArmL","Block",{0.7,1.85,0.75},{-ax,tY+1.05,cz}, shirt, "SmoothPlastic")
	add("HandL","Block",{0.6,0.45,0.6},{-ax,tY-0.08,cz}, skin, "SmoothPlastic")
	-- right arm: raised forward holding the phone (selfie)
	local th = -62
	local dy, dz = math.cos(math.rad(th)), math.sin(math.rad(th))
	local sy = tY + 1.75
	add("ArmR","Block",{0.7,1.85,0.75},{ax, sy + dy*0.65, cz + dz*0.65}, shirt, "SmoothPlastic", "armR", {th,0,0})
	local hy, hz = sy + dy*1.6, cz + dz*1.6
	add("HandR","Block",{0.6,0.45,0.6},{ax, hy, hz}, skin, "SmoothPlastic", "armR", {th,0,0})
	local py, pz = hy + 0.45, hz - 0.15
	add("Phone","Block",{0.6,1.0,0.12},{ax, py, pz}, tier>=5 and GOLD or BLACK, tier>=5 and "SmoothPlastic" or "SmoothPlastic", "armR", {-12,0,0})
	add("PhoneScreen","Block",{0.5,0.85,0.04},{ax, py, pz+0.07}, lt(rc,0.3), "Neon", "armR", {-12,0,0})

	-- HEAD
	local hw, hh, hd = 1.75, 1.55, 1.5
	if block then hw, hh, hd = 1.85, 1.85, 1.85 end
	if brain then hw, hh, hd = 2.1, 1.8, 1.75 end
	local nY = tY + 2.0
	local hc = nY + hh/2
	local tilt = brain and 8 or 0
	add("Head","Block",{hw,hh,hd},{0,hc,cz}, skin, "SmoothPlastic", "head", tilt~=0 and {0,0,tilt} or nil)
	local fz2 = cz - hd/2
	local yT = nY + hh
	local function hp(n,s,size,x,y,z,c,m,r,t) -- head part, tilted with the head
		local a = math.rad(tilt)
		local dx, dyy = x, y - hc
		local rx, ry = dx*math.cos(a) - dyy*math.sin(a), dx*math.sin(a) + dyy*math.cos(a)
		local rr = r and {r[1],r[2],(r[3] or 0)+tilt} or (tilt~=0 and {0,0,tilt} or nil)
		return add(n,s,size,{rx,hc+ry,z},c,m,"head",rr,t)
	end
	-- face
	local sad = kw(P.name,{"sad","cry","emo","depress"})
	local ew = brain and 0.62 or 0.4
	local eh = brain and 0.62 or 0.42
	local ey = hc + 0.12
	local ex = brain and 0.48 or 0.4
	for i,sx in ipairs({-1,1}) do
		hp("EyeWhite"..i,"Block",{ew,eh,0.06},sx*ex,ey,fz2-0.05, WHITE)
		local pox = brain and (i==1 and 0.1 or -0.12) or 0.05*sx
		local poy = brain and (i==1 and 0.08 or -0.1) or -0.04
		hp("Pupil"..i,"Block",{ew*0.5,eh*0.55,0.05},sx*ex+pox,ey+poy,fz2-0.1, "#1A1A2A")
		local brot = sad and (sx*-14) or (brain and sx*-18 or sx*6)
		hp("Brow"..i,"Block",{0.46,0.11,0.06},sx*ex,ey+eh/2+0.17,fz2-0.05, dk(hair,0.2),"SmoothPlastic",{0,0,brot})
	end
	if sad then
		hp("MouthL","Block",{0.3,0.1,0.06},-0.13,hc-0.43,fz2-0.05,"#5A2020","SmoothPlastic",{0,0,20})
		hp("MouthR","Block",{0.3,0.1,0.06},0.13,hc-0.43,fz2-0.05,"#5A2020","SmoothPlastic",{0,0,-20})
		hp("Tear","Block",{0.12,0.3,0.06},-ex-0.05,ey-0.42,fz2-0.05,"#6EC8FF","Neon")
	elseif brain then
		hp("Mouth","Block",{0.95,0.42,0.06},0,hc-0.5,fz2-0.05,"#4A0F18")
		hp("Tongue","Block",{0.38,0.32,0.06},0.12,hc-0.66,fz2-0.1,"#FF6E8C")
		hp("Teeth","Block",{0.8,0.1,0.05},0,hc-0.33,fz2-0.1,WHITE)
	else
		hp("Mouth","Block",{0.6,0.14,0.06},0,hc-0.4,fz2-0.05,"#5A2020")
		hp("SmileL","Block",{0.12,0.18,0.06},-0.32,hc-0.34,fz2-0.05,"#5A2020")
		hp("SmileR","Block",{0.12,0.18,0.06},0.32,hc-0.34,fz2-0.05,"#5A2020")
	end
	if parody then
		hp("Mustache","Block",{0.8,0.16,0.08},0,hc-0.22,fz2-0.08,dk(hair,0.3))
	end
	-- hair
	local hat = P.hat
	local hairTop = (hat == nil or hat == "Halo" or hat == "Horns" or hat == "Headset")
	hp("HairBack","Block",{hw+0.08,hh*0.75,0.3},0,hc+hh*0.12,cz+hd/2+0.08, hair)
	if hairTop then
		hp("HairTop","Block",{hw+0.1,0.38,hd+0.1},0,yT+0.13,cz+0.02, hair)
		if hat == nil then
			hp("Quiff","Block",{hw*0.7,0.45,0.6},0.1,yT+0.4,cz-hd/2+0.35, hair,"SmoothPlastic",{-20,0,-6})
		end
		if hat ~= "Halo" then hp("Fringe","Block",{hw*0.6,0.22,0.12},-0.25,yT-0.1,fz2-0.04, hair,"SmoothPlastic",{0,0,-10}) end
	else
		hp("Sideburns","Block",{hw+0.06,0.6,hd*0.55},0,hc+0.25,cz+hd*0.24, hair)
	end

	-- HATS
	local hatC = (tier >= 5) and GOLD or lt(col, 0.1)
	if hat == "Cap" then
		local capC = lum(col) < 0.15 and "#E03030" or col
		hp("CapCrown","Block",{hw+0.12,0.55,hd+0.12},0,yT+0.2,cz, capC)
		hp("CapBill","Block",{hw*0.85,0.12,0.85},0,yT,fz2-0.38, dk(capC,0.25))
		hp("CapButton","Block",{0.3,0.12,0.3},0,yT+0.53,cz, tier>=4 and rc or WHITE, tier>=4 and "Neon" or "SmoothPlastic")
		hp("CapLogo","Block",{0.5,0.3,0.05},0,yT+0.2,fz2-0.1, tier>=3 and rc or WHITE, tier>=4 and "Neon" or "SmoothPlastic")
	elseif hat == "Beanie" then
		hp("BeanieTop","Ellipsoid",{hw+0.16,1.1,hd+0.16},0,yT+0.02,cz, col, "Fabric")
		hp("BeanieFold","Block",{hw+0.22,0.38,hd+0.22},0,yT-0.12,cz, dk(col,0.25), "Fabric")
		hp("Pompom","Ball",{0.5,0.5,0.5},0,yT+0.62,cz, lt(col,0.5), "Fabric")
	elseif hat == "Crown" then
		hp("CrownBand","Block",{hw+0.06,0.45,hd+0.06},0,yT+0.18,cz, GOLD, "SmoothPlastic")
		local pts = {{-0.7,-1},{0,-1},{0.7,-1},{-0.7,1},{0.7,1}}
		for i,q in ipairs(pts) do
			hp("CrownSpike"..i,"Block",{0.34,0.34,0.12},q[1]*hw/1.75,yT+0.46,cz+q[2]*(hd/2-0.03), GOLD,"SmoothPlastic",{0,0,45})
		end
		hp("CrownGem","Ball",{0.3,0.3,0.3},0,yT+0.18,fz2-0.06, brain and "#00FF90" or "#FF2050","Neon")
		hp("CrownGemL","Ball",{0.2,0.2,0.2},-0.55,yT+0.18,fz2-0.05, "#40A0FF","Neon")
		hp("CrownGemR","Ball",{0.2,0.2,0.2},0.55,yT+0.18,fz2-0.05, "#40A0FF","Neon")
	elseif hat == "Headset" then
		local hs = tier>=5 and GOLD or "#2A2A2A"
		hp("HSBand","Block",{hw+0.45,0.18,0.4},0,yT+0.36,cz, hs)
		for i,sx in ipairs({-1,1}) do
			hp("HSSide"..i,"Block",{0.18,0.9,0.4},sx*(hw/2+0.18),yT-0.1,cz, hs)
			hp("HSCup"..i,"Cylinder",{0.35,0.85,0.85},sx*(hw/2+0.22),hc+0.05,cz, "#1A1A1A")
			hp("HSGlow"..i,"Cylinder",{0.06,0.6,0.6},sx*(hw/2+0.42),hc+0.05,cz, glowc,"Neon")
		end
		hp("HSBoom","Block",{0.1,0.1,0.95},hw/2+0.05,hc-0.3,fz2+0.05, "#1A1A1A","SmoothPlastic",{0,-25,0})
		hp("HSMic","Ball",{0.22,0.22,0.22},hw/2-0.25,hc-0.35,fz2-0.32, glowc,"Neon")
	elseif hat == "Halo" then
		local R = 0.85
		for i=0,5 do
			local a = i*math.pi/3
			hp("Halo"..i,"Block",{1.0,0.2,0.28},math.cos(a)*R,yT+0.7,cz+math.sin(a)*R, tier>=7 and "#FFFFB4" or "#FFF5A0","Neon",{0,-math.deg(a)+90,0})
		end
	elseif hat == "Horns" then
		local hcol = brain and "#E8E0C8" or "#1A1A1A"
		if tier >= 6 then hcol = "#1A1A1A" end
		for i,sx in ipairs({-1,1}) do
			local bx = sx*(hw/2-0.25)
			hp("HornA"..i,"Block",{0.42,0.55,0.42},bx,yT+0.25,cz-0.1, hcol,"SmoothPlastic",{0,0,-sx*18})
			hp("HornB"..i,"Block",{0.3,0.5,0.3},bx+sx*0.14,yT+0.66,cz-0.1, hcol,"SmoothPlastic",{0,0,-sx*28})
			hp("HornTip"..i,"Block",{0.18,0.42,0.18},bx+sx*0.2,yT+1.0,cz-0.1, tier>=6 and glowc or hcol, tier>=6 and "Neon" or "SmoothPlastic",{0,0,-sx*12})
		end
	elseif hat == "TopHat" then
		local thc = "#151515"
		hp("THBrim","Cylinder",{0.12,hw+0.55,hw+0.55},0,yT+0.08,cz, thc,"SmoothPlastic",{0,0,90})
		hp("THTall","Cylinder",{1.25,hw*0.82,hw*0.82},0,yT+0.75,cz, thc,"SmoothPlastic",{0,0,90})
		hp("THBand","Cylinder",{0.28,hw*0.84,hw*0.84},0,yT+0.32,cz, tier>=4 and rc or col, tier>=5 and "Neon" or "SmoothPlastic",{0,0,90})
	end

	------------------------------------------------------------------ STUDIO PROPS
	-- camera on tripod, front-right of the figure (viewer's left), aimed at the figure
	local cx0, cz0 = 2.05, -1.95
	local legC = "#2A2A2A"
	local camH = H + 2.6
	add("TripodL1","Block",{0.1,2.5,0.1},{cx0-0.3,H+1.2,cz0}, legC,"Metal","set",{0,0,-12})
	add("TripodL2","Block",{0.1,2.5,0.1},{cx0+0.3,H+1.2,cz0}, legC,"Metal","set",{0,0,12})
	add("TripodL3","Block",{0.1,2.5,0.1},{cx0,H+1.2,cz0+0.3}, legC,"Metal","set",{12,0,0})
	local yaw = math.deg(math.atan2(0-cx0, cz-cz0))
	add("CamBody","Block",{0.75,0.6,1.0},{cx0,camH,cz0}, tier>=5 and GOLD or "#1E1E1E", tier>=5 and "SmoothPlastic" or "SmoothPlastic","set",{0,yaw,0})
	local fx, fzv = math.sin(math.rad(yaw)), math.cos(math.rad(yaw))
	add("CamLens","Cylinder",{0.5,0.48,0.48},{cx0+fx*0.7,camH,cz0+fzv*0.7}, "#3A3A3A","Metal","set",{0,yaw+90,0})
	add("CamGlass","Cylinder",{0.06,0.36,0.36},{cx0+fx*0.97,camH,cz0+fzv*0.97}, "#4060A0","Glass","set",{0,yaw+90,0})
	add("CamRec","Ball",{0.16,0.16,0.16},{cx0-fx*0.3+0.0,camH+0.36,cz0-fzv*0.3}, "#FF2030","Neon","set")

	-- ring light, front-left of the figure (viewer's right), facing the figure
	local rx0, rz0 = -2.0, 1.75
	local ry = 45
	local rH = H + 4.3
	add("RingPole","Block",{0.12,rH-H-0.6,0.12},{rx0,H+(rH-H-0.6)/2,rz0}, "#2A2A2A","Metal","set")
	add("RingBase","Cylinder",{0.12,0.9,0.9},{rx0,H+0.06,rz0}, "#2A2A2A","Metal","set",{0,0,90})
	local R = 0.75
	local ringC = tier>=6 and glowc or "#FFFFF0"
	for i=0,5 do
		local a = i*math.pi/3
		local lx, ly = math.cos(a)*R, math.sin(a)*R
		local s, c = math.sin(math.rad(ry)), math.cos(math.rad(ry))
		add("RingSeg"..i,"Block",{0.9,0.17,0.17},{rx0+lx*c, rH+ly, rz0-lx*s}, ringC,"Neon","set",{0,ry,math.deg(a)+90})
	end

	-- keyword props
	local isStream = kw(P.name,{"stream","gamer","game","play","twitch","clip"}) or P.hat=="Headset"
	local isGym = kw(P.name,{"gym","bro","buff","lift","fit","muscle"})
	local isMoney = kw(P.name,{"crypto","coin","stock","money","rich","cash","chad","nft"})
	local isRoyal = (P.hat=="Crown" or kw(P.name,{"rizz","lord","king","queen"}))
	if isStream then
		-- desk with monitor + mic (left side), gaming chair behind
		add("DeskTop","Block",{1.3,0.15,2.0},{-2.1,H+1.6,-0.8}, "#2A2A30","SmoothPlastic","set")
		add("DeskLeg","Block",{1.1,1.5,0.15},{-2.1,H+0.78,0.05}, "#2A2A30","SmoothPlastic","set")
		add("DeskLeg2","Block",{1.1,1.5,0.15},{-2.1,H+0.78,-1.65}, "#2A2A30","SmoothPlastic","set")
		add("Monitor","Block",{1.25,0.9,0.12},{-2.1,H+2.25,-0.15}, "#151515","SmoothPlastic","set")
		add("MonitorGlow","Block",{1.1,0.75,0.04},{-2.1,H+2.25,-0.23}, lt(col,0.3),"Neon","set")
		add("MicArm","Block",{0.1,0.1,1.0},{-1.7,H+2.25,-1.2}, "#1A1A1A","Metal","set",{0,-40,0})
		add("Mic","Ellipsoid",{0.32,0.55,0.32},{-1.35,H+2.25,-1.55}, "#3A3A3A","Metal","set")
		add("ChairBack","Block",{1.6,2.2,0.3},{0,H+2.0,2.15}, dk(col,0.1),"SmoothPlastic","set",{-8,0,0})
		add("ChairStripe","Block",{0.4,2.0,0.32},{0,H+2.05,2.13}, glowc, tier>=4 and "Neon" or "SmoothPlastic","set",{-8,0,0})
	elseif isGym then
		-- weight bench + dumbbell rack
		add("BenchPad","Block",{1.0,0.3,2.0},{-2.15,H+0.95,-0.8}, "#B02020","SmoothPlastic","set")
		add("BenchLeg","Block",{0.2,0.8,0.2},{-2.15,H+0.4,-1.5}, "#555555","Metal","set")
		add("BenchLeg2","Block",{0.2,0.8,0.2},{-2.15,H+0.4,-0.1}, "#555555","Metal","set")
		for i=0,1 do
			local zz = 0.35 + i*1.1 - 1.7
			add("DBBar"..i,"Cylinder",{1.0,0.14,0.14},{-2.15,H+1.3,zz}, "#888888","Metal","set")
			add("DBWeightA"..i,"Cylinder",{0.22,0.5,0.5},{-2.55,H+1.3,zz}, metal,"Metal","set")
			add("DBWeightB"..i,"Cylinder",{0.22,0.5,0.5},{-1.75,H+1.3,zz}, metal,"Metal","set")
		end
		add("ProteinTub","Cylinder",{0.7,0.55,0.55},{1.95,H+0.35,1.6}, col == "#1E1E1E" and "#E0E0E0" or col,"SmoothPlastic","set",{0,0,90})
		add("TubLid","Cylinder",{0.12,0.58,0.58},{1.95,H+0.75,1.6}, glowc,"SmoothPlastic","set",{0,0,90})
	elseif isMoney then
		-- trading monitor with green candle chart + coin stacks
		add("ChartScreen","Block",{1.7,1.3,0.12},{-1.95,H+1.95,-0.6}, "#101418","SmoothPlastic","set")
		add("ChartFrame","Block",{1.8,1.4,0.1},{-1.95,H+1.95,-0.52}, GOLD,"SmoothPlastic","set")
		add("ChartStand","Block",{0.15,1.3,0.15},{-1.95,H+0.65,-0.5}, "#333333","Metal","set")
		local hs = {0.25,0.4,0.3,0.55,0.75,1.0}
		for i,hh2 in ipairs(hs) do
			add("Candle"..i,"Block",{0.16,hh2,0.04},{-2.62+i*0.22,H+1.4+hh2/2,-0.68}, i==3 and "#FF3050" or "#30FF70","Neon","set")
		end
		for i=1,3 do
			add("CoinStack"..i,"Cylinder",{0.25+i*0.18,0.55,0.55},{1.4+i*0.38,H+(0.25+i*0.18)/2,1.7-i*0.25}, GOLD,"SmoothPlastic","set",{0,0,90})
		end
	elseif isRoyal then
		-- red carpet + velvet rope posts
		add("Carpet","Block",{1.8,0.05,2.6},{0,H+0.025,-1.6}, "#C0102A","Fabric","set")
		for i,sx in ipairs({-1,1}) do
			add("RopePost"..i,"Cylinder",{1.2,0.2,0.2},{sx*1.15,H+0.6,-2.5}, GOLD,"SmoothPlastic","set",{0,0,90})
			add("RopeTop"..i,"Ball",{0.3,0.3,0.3},{sx*1.15,H+1.25,-2.5}, GOLD,"SmoothPlastic","set")
		end
		add("Rope","Block",{2.2,0.12,0.12},{0,H+0.95,-2.5}, "#B0002A","Fabric","set")
	else
		-- generic: softbox light on the left back
		add("SoftPole","Block",{0.12,3.0,0.12},{2.2,H+1.5,1.5}, "#2A2A2A","Metal","set")
		add("SoftBox","Block",{1.1,1.1,0.5},{2.0,H+3.1,1.3}, "#202020","SmoothPlastic","set",{0,45,0})
		add("SoftFace","Block",{0.95,0.95,0.05},{1.85,H+3.1,1.15}, "#FFFFF0","Neon","set",{0,45,0})
	end

	------------------------------------------------------------------ RARITY BLING
	if tier >= 3 then
		local chC = tier >= 5 and GOLD or "#D8DDE2"
		local chM = tier >= 5 and "SmoothPlastic" or "Metal"
		opt("ChainL","Block",{0.1,0.8,0.06},{-0.25,tY+1.62,lz-0.02}, chC,chM,"body",{0,0,-30})
		opt("ChainR","Block",{0.1,0.8,0.06},{0.25,tY+1.62,lz-0.02}, chC,chM,"body",{0,0,30})
		opt("Pendant","Block",{0.3,0.3,0.08},{0,tY+1.22,lz-0.1}, tier>=5 and rc or chC, tier>=5 and "Neon" or chM,"body",{0,0,45})
	end
	if tier >= 5 then
		opt("Watch","Block",{0.66,0.22,0.66},{-ax,tY+0.28,cz}, GOLD,"SmoothPlastic")
		opt("ShoulderL","Block",{0.78,0.18,0.85},{-ax,tY+2.0,cz}, GOLD,"SmoothPlastic")
		opt("Collar","Block",{1.0,0.12,1.04},{0,tY+1.98,cz}, glowc,"Neon")
	end
	if tier >= 5 then
		-- hollywood marquee bulbs along the stage front
		for i=0,2 do
			opt("Bulb"..i,"Ball",{0.3,0.3,0.3},{-1.8+i*1.8,0.42,-W/2+0.1}, i%2==0 and WHITE or glowc,"Neon","set")
		end
	end
	------------------------------------------------------------------ TAG FLAVOUR
	if space then
		opt("Planet","Ball",{1.0,1.0,1.0},{-0.9,H+wallH+0.75,wz-0.7}, "#FF7A3C","SmoothPlastic","set")
		opt("PlanetRing","Cylinder",{0.05,1.8,1.8},{-0.9,H+wallH+0.75,wz-0.7}, "#FFD9A0","Neon","set",{0,0,70},0.2)
		opt("Moon","Ball",{0.5,0.5,0.5},{0.7,H+wallH+0.4,wz}, "#C8D0FF","SmoothPlastic","set")
		for i=1,2 do
			opt("WallStar"..i,"Block",{0.3,0.3,0.06},{-2.6+i*1.6,H+1.6+(i%2)*1.1,wz-0.15}, "#FFFFFF","Neon","set",{0,0,45})
		end
	end
	if block then
		opt("PixelCube1","Block",{0.6,0.6,0.6},{1.9,H+0.3,1.6}, lt(col,0.2),"SmoothPlastic","set")
		opt("PixelCube2","Block",{0.45,0.45,0.45},{1.9,H+0.83,1.6}, rc,"SmoothPlastic","set",{0,30,0})
		opt("PixelCube3","Block",{0.5,0.5,0.5},{1.3,H+0.25,2.0}, dk(col,0.2),"SmoothPlastic","set",{0,15,0})
	end
	if brain then
		-- floating "?!" thought bubble cubes
		opt("Bubble","Ball",{0.7,0.7,0.7},{-1.45,yT+1.3,cz}, WHITE,"SmoothPlastic","head")
		opt("BubbleS","Ball",{0.3,0.3,0.3},{-1.05,yT+0.75,cz}, WHITE,"SmoothPlastic","head")
		opt("BubbleMark","Block",{0.12,0.4,0.05},{-1.45,yT+1.35,cz-0.36}, "#FF3050","Neon","head")
	end

	if tier >= 7 then
		-- floating sparkles + aura
		for i=1,4 do
			local a = i*math.pi/2 + 0.4
			opt("Sparkle"..i,"Block",{0.25,0.25,0.25},{math.cos(a)*1.9, H+2.2+(i%3)*1.4, cz+math.sin(a)*1.6}, i%2==0 and GOLD or WHITE,"Neon","set",{45,0,45})
		end
	end
	if secret then
		opt("GlitchA","Block",{2.2,0.3,1.2},{0.3,tY+1.4,cz}, "#FF00FF","Neon","body",nil,0.4)
		opt("GlitchB","Block",{2.2,0.2,1.2},{-0.3,tY+0.6,cz}, "#00FFFF","Neon","body",nil,0.4)
	end

	-- sanity: clamp everything inside limits (debug info only)
	return { id = P.id, title = P.name, parts = parts, floor = H } -- floor = top of the podium
end

G.samples = {
	{id="sad_streamer", name="Sad Streamer", rarity="Common", color="#5A5A8C", hat="Beanie", quote="chat is dead again...", tags={}},
	{id="gym_bro_brody", name="Gym Bro Brody", rarity="Uncommon", color="#1E1E1E", hat="Cap", quote="never skip leg day", tags={}},
	{id="rizz_lord", name="Rizz Lord", rarity="Rare", color="#C80078", hat="Crown", quote="unspoken rizz", tags={"brainrot"}},
	{id="crypto_chad", name="Crypto Chad", rarity="Epic", color="#FFAA00", hat="TopHat", quote="to the moon", tags={}},
	{id="ohio_overlord", name="Ohio Overlord", rarity="Mythic", color="#780000", hat="Horns", quote="only in ohio", tags={"brainrot"}},
	{id="the_algorithm", name="The Algorithm", rarity="Godly", color="#00FFC8", hat="Halo", quote="I decide what you see", tags={"space"}},
}

return G
