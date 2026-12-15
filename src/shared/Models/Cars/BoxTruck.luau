--!nonstrict
-- "Box Truck" — European-style cab-over rigid truck with a big dry-freight box (roll-up rear door).
-- Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Box Truck", category = "truck" }

function G.build(p)
	local col = p.color or "#f2f2f2" -- cab
	local boxC = p.box or "#f4f5f6"
	local stripe = p.stripe or "#1f5fbf"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.8)
	local alu = "#c4c9cf"
	-- ===== manifest (studs) =====
	local W = 8.2
	local r, ww = 1.7, 1.1
	local zFA, zRA = -10.2, 5.6 -- front / rear axle
	local trackF = W / 2 - ww / 2 - 0.05
	local trackR = W / 2 - ww - 0.1
	local cabW = 8.0
	local zFace, zCabBack = -12.6, -7.0 -- cab front face (lower), cab back
	local yCabB, yLowTop, yRoof = 2.3, 6.2, 9.85 -- cab bottom, top of lower cab (windshield base), roof underside
	local rake = 0.45 -- windshield top set back
	local zBox0, zBox1 = -6.6, 13.0
	local yBox0, yBox1 = 3.75, 11.5
	local boxW = 8.2
	local railX = 1.5
	local yFrameB, yFrameT = 2.0, 3.0
	local R = r + 0.3

	-- ===== wheels & running gear =====
	K.wheels(b, trackF, r, ww, { { z = zFA } }, { style = "truck", rim = p.rim or "#cfd3d8" })
	K.wheels(b, trackR, r, ww, { { z = zRA, dual = true } }, { style = "truck", rim = p.rim or "#cfd3d8" })
	for _, z in ipairs({ zFA, zRA }) do
		b:cylX("Axle", W - 2.6, 0.45, { 0, r, z }, C.black)
	end
	b:P("Diff", "Ball", { 1.3, 1.1, 1.1 }, { 0, r, zRA }, "#2a2b30")
	K.sym(function(sx)
		b:P("FrameRail", "Block", { 0.35, yFrameT - yFrameB, zBox1 - 0.6 - (zFace + 0.6) }, { sx * railX, (yFrameB + yFrameT) / 2, (zBox1 - 0.6 + zFace + 0.6) / 2 }, "#1e1f24")
		for _, z in ipairs({ zFA, zRA }) do
			b:P("Spring", "Block", { 0.4, 0.35, 3.0 }, { sx * railX, r + 0.45, z }, "#2c2d33", "Metal")
		end
		-- subframe runner under the box
		b:P("BoxRunner", "Block", { 0.4, yBox0 - yFrameT, zBox1 - zBox0 - 0.4 }, { sx * railX, (yBox0 + yFrameT) / 2, (zBox0 + zBox1) / 2 }, "#2a2c31")
	end)
	-- box cross members visible from the side
	for i = 0, 13 do
		local z = zBox0 + 0.6 + i * 1.4
		if math.abs(z - zRA) > R then
			b:P("BoxCross", "Block", { boxW - 0.6, 0.3, 0.25 }, { 0, yBox0 - 0.15, z }, "#2a2c31")
		end
	end

	-- ===== cab lower (with front arch) =====
	K.lowerBody(b, { w = cabW, yBottom = yCabB, yTop = yLowTop, zFront = zFace + 0.4, zRear = zCabBack, color = col, arches = { { z = zFA, y = r, R = R } }, slices = 12 })
	b:P("CabFace", "Block", { cabW - 0.8, yLowTop - yCabB, 0.42 }, { 0, (yCabB + yLowTop) / 2, zFace + 0.2 }, col)
	K.sym(function(sx)
		b:cylY("CabCorner", yLowTop - yCabB, 0.8, { sx * (cabW / 2 - 0.4), (yCabB + yLowTop) / 2, zFace + 0.4 }, col)
		K.archLip(b, { x = sx * (cabW / 2 - 0.12), y = r, z = zFA, R = R, color = "#2a2c31", width = 0.3, thick = 0.18, segments = 11, from = -80, to = 80 })
	end)
	-- ===== cab upper: raked windshield, pillars, roof =====
	local zWsB, zWsT = zFace + 0.05, zFace + rake
	local yWsB, yWsT = yLowTop + 0.15, yRoof - 0.35
	local hG = yWsT - yWsB
	local wsLen = math.sqrt(rake ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan(rake / hG))
	K.glass(b, "Windshield", { cabW - 0.8, wsLen, 0.1 }, { 0, (yWsB + yWsT) / 2, (zWsB + zWsT) / 2 + 0.05 }, { wsAng, 0, 0 })
	b:P("WsSeal", "Block", { cabW - 0.6, 0.18, 0.2 }, { 0, yWsB - 0.05, zWsB + 0.05 }, C.black)
	b:P("CabHeader", "Block", { cabW - 0.4, yRoof - yWsT + 0.05, 0.5 }, { 0, (yRoof + yWsT) / 2, zWsT + 0.2 }, col)
	local upL = zCabBack - (zFace + rake)
	b:roundTopZ("CabRoof", { cabW, 0.45, upL + 0.1 }, { 0, yRoof + 0.2, (zFace + rake + zCabBack) / 2 - 0.05 }, 0.35, col)
	K.sym(function(sx)
		local x = sx * (cabW / 2 - 0.2)
		b:P("APillar", "Block", { 0.42, wsLen, 0.5 }, { x, (yWsB + yWsT) / 2, (zWsB + zWsT) / 2 + 0.2 }, col, nil, { wsAng, 0, 0 })
		b:cylY("APillarRound", wsLen, 0.5, { sx * (cabW / 2 - 0.25), (yWsB + yWsT) / 2, (zWsB + zWsT) / 2 + 0.35 }, col)
		-- door: window + panel behind
		local dz0, dz1 = zFace + rake + 0.4, zCabBack - 1.3
		K.glass(b, "DoorGlass", { 0.1, yRoof - yLowTop - 0.5, dz1 - dz0 - 0.3 }, { sx * (cabW / 2 - 0.05), (yRoof + yLowTop) / 2 - 0.05, (dz0 + dz1) / 2 + 0.1 })
		b:P("DoorWinFrameT", "Block", { 0.14, 0.25, dz1 - dz0 }, { sx * (cabW / 2 - 0.05), yRoof - 0.15, (dz0 + dz1) / 2 }, col)
		b:P("BPillar", "Block", { 0.3, yRoof - yLowTop + 0.1, zCabBack - dz1 + 0.15 }, { sx * (cabW / 2 - 0.15), (yRoof + yLowTop) / 2, (dz1 + zCabBack) / 2 }, col)
		b:P("SmallWin", "Block", { 0.06, 1.2, 0.5 }, { sx * (cabW / 2 + 0.0), (yRoof + yLowTop) / 2, (dz1 + zCabBack) / 2 + 0.1 }, C.glass, "Glass", nil, K.GLASS_T, "glass")
		b:P("BeltTrim", "Block", { 0.08, 0.1, zCabBack - zFace - 0.5 }, { sx * (cabW / 2 + 0.03), yLowTop + 0.02, (zFace + zCabBack) / 2 + 0.25 }, C.black)
		local xs = sx * (cabW / 2 + 0.01)
		b:P("DoorSeamF", "Block", { 0.04, yLowTop - yCabB - 1.9, 0.05 }, { xs, (yLowTop + yCabB + 1.9) / 2, dz0 - 0.05 }, C.black)
		b:P("DoorSeamR", "Block", { 0.04, yLowTop - yCabB - 0.3, 0.05 }, { xs, (yLowTop + yCabB) / 2 + 0.1, dz1 + 0.05 }, C.black)
		b:P("DoorSeamB", "Block", { 0.04, 0.05, dz1 - zFA - R }, { xs, yCabB + 0.3, (zFA + R + dz1) / 2 }, C.black)
		K.handle(b, xs, yLowTop - 0.55, dz1 - 0.5, sx)
		b:P("SideIndicator", "Block", { 0.06, 0.18, 0.45 }, { xs + sx * 0.02, 4.4, zFace + 0.9 }, C.amber, "Neon")
		b:P("CabSideStripe", "Block", { 0.05, 0.35, dz1 - zFA - R + 0.6 }, { xs, 4.85, (zFA + R - 0.6 + dz1) / 2 }, stripe)
		-- mirrors on arms from the A-pillar
		local mx, mz = sx * (cabW / 2 + 0.9), zFace + 0.75
		b:P("MirrorArm", "Block", { 0.95, 0.1, 0.1 }, { sx * (cabW / 2 + 0.42), 9.05, mz }, C.black)
		b:P("MirrorArm", "Block", { 0.95, 0.1, 0.1 }, { sx * (cabW / 2 + 0.42), 6.85, mz }, C.black)
		b:P("MirrorSpine", "Block", { 0.1, 2.3, 0.1 }, { mx - sx * 0.2, 7.95, mz }, C.black)
		b:P("Mirror", "Block", { 0.3, 1.6, 0.7 }, { mx, 8.25, mz }, C.black)
		b:P("MirrorGlass", "Block", { 0.22, 1.45, 0.04 }, { mx, 8.25, mz + 0.37 }, "#9fb4c8", "Glass")
		b:P("WideMirror", "Block", { 0.3, 0.75, 0.62 }, { mx, 6.85, mz }, C.black)
		b:P("WideMirrorGlass", "Block", { 0.22, 0.62, 0.04 }, { mx, 6.85, mz + 0.33 }, "#9fb4c8", "Glass")
		-- wipers parked at the windshield base
		b:P("Wiper", "Block", { 2.4, 0.07, 0.07 }, { sx * 1.5, yWsB + 0.22, zWsB - 0.05 }, C.black, nil, { 0, 0, sx * 8 })
		b:P("WiperArm", "Block", { 0.1, 0.1, 0.25 }, { sx * 2.6, yWsB + 0.1, zWsB - 0.05 }, C.black)
		-- entry steps behind the front wheel + grab handle
		local zs0, zs1 = zFA + R + 0.05, zCabBack - 0.05
		b:P("StepWell", "Block", { 1.1, yLowTop - 3.9 - yCabB + 2.3, zs1 - zs0 }, { sx * (cabW / 2 - 0.5), 2.0, (zs0 + zs1) / 2 }, "#1a1b1f")
		for _, sy in ipairs({ 1.05, 2.15 }) do
			b:P("StepTread", "Block", { 1.2, 0.12, zs1 - zs0 - 0.1 }, { sx * (cabW / 2 - 0.52), sy, (zs0 + zs1) / 2 }, C.steel, "DiamondPlate")
		end
		b:P("StepSide", "Block", { 0.1, 1.6, 0.1 }, { sx * (cabW / 2 - 0.0), 1.7, zs0 + 0.05 }, "#2a2c31")
		b:P("StepSide", "Block", { 0.1, 1.6, 0.1 }, { sx * (cabW / 2 - 0.0), 1.7, zs1 - 0.05 }, "#2a2c31")
		b:cylY("GrabHandle", 2.2, 0.12, { sx * (cabW / 2 + 0.12), 4.0, zCabBack + 0.15 }, C.chrome, "Metal")
		-- cab side extender (air deflector) bridging the gap to the box
		b:P("SideExtender", "Block", { 0.12, yRoof - 3.2, zBox0 - zCabBack + 0.25 }, { sx * (cabW / 2 - 0.05), (yRoof + 3.2) / 2 + 0.1, (zCabBack + zBox0) / 2 }, dark)
	end)
	-- passenger kerb window (lower door, right side = +X)
	K.glass(b, "KerbWindow", { 0.08, 1.2, 1.0 }, { cabW / 2 + 0.01, 4.9, zFA + R + 0.65 })
	-- sun visor
	b:P("SunVisor", "Block", { cabW - 0.5, 0.12, 0.85 }, { 0, yRoof + 0.05, zFace + rake - 0.3 }, "#26303d", nil, { -10, 0, 0 })
	-- roof air deflector
	local defZ0, defZ1 = zFace + rake + 1.2, zCabBack - 0.4
	b:P("RoofDeflector", "Wedge", { cabW - 1.0, yBox1 - yRoof - 0.75, defZ1 - defZ0 }, { 0, (yRoof + 0.45 + yBox1 - 0.3) / 2, (defZ0 + defZ1) / 2 }, col)
	K.sym(function(sx)
		b:P("DeflectorSide", "Wedge", { 0.2, yBox1 - yRoof - 0.75, defZ1 - defZ0 }, { sx * (cabW / 2 - 0.6), (yRoof + 0.45 + yBox1 - 0.3) / 2, (defZ0 + defZ1) / 2 }, dark)
	end)
	b:P("DeflectorBack", "Block", { cabW - 1.0, yBox1 - yRoof - 0.75, 0.15 }, { 0, (yRoof + 0.45 + yBox1 - 0.3) / 2, defZ1 + 0.07 }, dark)
	for i = -2, 2 do
		b:P("CabMarker", "Block", { 0.35, 0.15, 0.2 }, { i * 0.9, yRoof + 0.47, zFace + rake + 0.35 }, C.amber, "Neon")
	end

	-- ===== face: grille, lights, bumper, front step =====
	local zF = zFace - 0.02
	b:P("GrillePanel", "Block", { 5.4, 1.6, 0.1 }, { 0, 5.15, zF + 0.02 }, "#1b1c21")
	for i = 0, 4 do
		b:P("GrilleSlat", "Block", { 5.2, 0.12, 0.1 }, { 0, 4.55 + i * 0.3, zF - 0.02 }, "#3a3c44")
	end
	b:P("GrilleBand", "Block", { 5.6, 0.16, 0.1 }, { 0, 6.0, zF - 0.03 }, stripe)
	b:P("Badge", "Cylinder", { 0.08, 0.55, 0.55 }, { 0, 5.15, zF - 0.08 }, C.chrome, "Metal", { 0, 90, 0 })
	b:P("FacePanel", "Block", { cabW - 0.6, 0.06, 0.06 }, { 0, 4.1, zF - 0.01 }, dark)
	b:P("LampBand", "Block", { cabW - 0.5, 1.0, 0.06 }, { 0, 3.3, zF + 0.03 }, "#3b3e46")
	K.sym(function(sx)
		K.lamp(b, { name = "Headlight", x = sx * 2.75, y = 3.3, z = zF, w = 1.6, h = 0.62, dir = -1, drl = true })
		b:P("HeadIndicator", "Block", { 0.4, 0.62, 0.1 }, { sx * 3.75, 3.3, zF - 0.02 }, C.amber, "Neon")
		-- grab handle beside the windshield
		b:cylY("FrontGrab", 1.6, 0.12, { sx * (cabW / 2 - 0.55), yLowTop + 1.0, zFace - 0.15 }, "#2a2c31")
	end)
	-- bumper
	b:roundBoxX("Bumper", { cabW + 0.1, 1.35, 0.7 }, { 0, 2.15, zFace - 0.2 }, 0.3, "#3b3e46")
	K.sym(function(sx)
		b:cylY("BumperCorner", 1.35, 0.7, { sx * (cabW / 2 - 0.3), 2.15, zFace - 0.2 }, "#3b3e46")
		K.lamp(b, { name = "Fog", x = sx * 3.0, y = 2.2, z = zFace - 0.57, w = 0.6, h = 0.3, dir = -1 })
	end)
	-- fold-down front step (centre of bumper) for windshield cleaning
	b:P("FrontStep", "Block", { 1.8, 0.1, 0.5 }, { 0, 2.85, zFace - 0.35 }, C.steel, "DiamondPlate")
	b:P("FrontStepRecess", "Block", { 1.8, 0.55, 0.1 }, { 0, 2.45, zFace - 0.56 }, "#16171b")
	K.plate(b, 1.75, zFace - 0.55, -1, 1.5)

	-- ===== the box =====
	local boxL = zBox1 - zBox0
	local bz = (zBox0 + zBox1) / 2
	local by = (yBox0 + yBox1) / 2
	b:P("BoxShell", "Block", { boxW - 0.3, yBox1 - yBox0 - 0.3, boxL - 0.3 }, { 0, by, bz }, boxC)
	-- aluminium frame: corner posts, top/bottom rails, rub rails
	K.sym(function(sx)
		local x = sx * (boxW / 2 - 0.15)
		for _, z in ipairs({ zBox0 + 0.15, zBox1 - 0.15 }) do
			b:P("CornerPost", "Block", { 0.32, yBox1 - yBox0, 0.32 }, { x, by, z }, alu, "Metal")
		end
		b:P("TopRail", "Block", { 0.32, 0.32, boxL }, { x, yBox1 - 0.16, bz }, alu, "Metal")
		b:P("BottomRail", "Block", { 0.34, 0.45, boxL }, { x, yBox0 + 0.2, bz }, alu, "Metal")
		for _, ry in ipairs({ 5.6, 7.4 }) do
			b:P("RubRail", "Block", { 0.1, 0.16, boxL - 0.4 }, { x + sx * 0.12, ry, bz }, alu, "Metal")
		end
		-- vertical logistics posts / panel seams
		for i = 1, 11 do
			local z = zBox0 + i * boxL / 12
			b:P("PanelSeam", "Block", { 0.05, yBox1 - yBox0 - 0.7, 0.08 }, { sx * (boxW / 2 - 0.13), by, z }, K.shade(boxC, 0.9))
		end
		-- livery stripes
		b:P("BoxStripe", "Block", { 0.05, 0.9, boxL - 0.5 }, { sx * (boxW / 2 - 0.12), 9.2, bz }, stripe)
		b:P("BoxStripeThin", "Block", { 0.05, 0.22, boxL - 0.5 }, { sx * (boxW / 2 - 0.12), 8.35, bz }, stripe)
		b:P("BoxStripeAccent", "Block", { 0.05, 0.22, boxL * 0.45 }, { sx * (boxW / 2 - 0.12), 10.1, bz + boxL * 0.27 }, p.stripe2 or "#f2b705")
		-- side marker lights along the bottom rail
		for i = 0, 3 do
			b:P("SideMarker", "Block", { 0.08, 0.16, 0.35 }, { sx * (boxW / 2 + 0.03), yBox0 + 0.2, zBox0 + 1.0 + i * 5.6 }, C.amber, "Neon")
		end
	end)
	-- box front wall top rail + header markers
	b:P("FrontTopRail", "Block", { boxW, 0.32, 0.32 }, { 0, yBox1 - 0.16, zBox0 + 0.15 }, alu, "Metal")
	b:P("RoofPanel", "Block", { boxW - 0.3, 0.1, boxL - 0.3 }, { 0, yBox1 - 0.1, bz }, "#e4e6e8")

	-- rear frame + roll-up door
	local zR = zBox1
	b:P("RearHeader", "Block", { boxW, 0.75, 0.35 }, { 0, yBox1 - 0.38, zR - 0.15 }, alu, "Metal")
	b:P("RearSill", "Block", { boxW, 0.45, 0.4 }, { 0, yBox0 + 0.2, zR - 0.15 }, alu, "Metal")
	local dW, dY0, dY1 = boxW - 0.9, yBox0 + 0.42, yBox1 - 0.75
	b:P("RollDoor", "Block", { dW, dY1 - dY0, 0.08 }, { 0, (dY0 + dY1) / 2, zR - 0.02 }, "#eceef0")
	local nSl = 12
	for i = 1, nSl - 1 do
		b:P("DoorSlat", "Block", { dW, 0.05, 0.05 }, { 0, dY0 + i * (dY1 - dY0) / nSl, zR + 0.03 }, "#b9bdc3")
	end
	b:P("DoorHandle", "Block", { 1.0, 0.14, 0.12 }, { 0, dY0 + 0.45, zR + 0.06 }, C.steel, "Metal")
	b:P("DoorLatch", "Block", { 0.3, 0.35, 0.12 }, { 0, dY0 + 0.22, zR + 0.06 }, "#2a2c31")
	b:P("DoorStrap", "Block", { 0.12, 1.4, 0.05 }, { 0.7, dY0 + 0.75, zR + 0.05 }, "#2a2c31")
	K.sym(function(sx)
		b:P("RearPost", "Block", { 0.45, yBox1 - yBox0, 0.4 }, { sx * (boxW / 2 - 0.22), by, zR - 0.15 }, alu, "Metal")
		b:P("DoorTrack", "Block", { 0.06, dY1 - dY0, 0.06 }, { sx * (dW / 2 + 0.02), (dY0 + dY1) / 2, zR + 0.03 }, "#8d939b", "Metal")
		b:P("RearMarkerTop", "Block", { 0.3, 0.18, 0.08 }, { sx * (boxW / 2 - 0.25), yBox1 - 0.38, zR + 0.06 }, C.tail, "Neon")
		b:P("RearReflector", "Block", { 0.12, 2.2, 0.04 }, { sx * (boxW / 2 - 0.22), by - 0.5, zR + 0.06 }, "#e03030")
	end)
	for i = -1, 1 do
		b:P("RearIdLight", "Block", { 0.3, 0.16, 0.08 }, { i * 0.6, yBox1 - 0.38, zR + 0.06 }, C.tail, "Neon")
	end
	-- underride guard with lights
	b:P("Underride", "Block", { boxW - 1.0, 0.45, 0.35 }, { 0, 1.35, zR + 0.05 }, "#3b3e46")
	K.sym(function(sx)
		b:P("UnderrideLeg", "Block", { 0.3, yBox0 - 1.35, 0.3 }, { sx * (railX + 0.1), (yBox0 + 1.35) / 2, zR - 0.15 }, "#2a2c31")
		K.lamp(b, { name = "Taillight", x = sx * 2.7, y = 2.6, z = zR + 0.06, w = 1.3, h = 0.45, dir = 1 })
		b:P("Reverse", "Block", { 0.35, 0.3, 0.1 }, { sx * 1.75, 2.6, zR + 0.08 }, C.reverse, "Neon")
		b:P("LampBar", "Block", { 3.3, 0.7, 0.2 }, { sx * 2.4, 2.6, zR - 0.08 }, "#2a2c31")
	end)
	K.plate(b, 1.35, zR + 0.24, 1, 1.4)

	-- ===== rear wheel fenders + mud flaps =====
	K.sym(function(sx)
		K.archLip(b, { x = sx * trackR, y = r, z = zRA, R = r + 0.25, width = 2 * ww + 0.4, thick = 0.14, from = -85, to = 85, segments = 9, color = "#1b1c20", name = "RearFender" })
		b:P("MudFlap", "Block", { 2.3, 1.9, 0.08 }, { sx * trackR, 1.45, zRA + r + 0.45 }, "#141418")
		b:P("FlapHanger", "Block", { 2.3, 0.2, 0.2 }, { sx * trackR, 2.45, zRA + r + 0.45 }, "#2a2c31")
	end)

	-- ===== side guards, tank, battery box =====
	local gz0, gz1 = zCabBack + 0.3, zRA - R - 0.2
	K.sym(function(sx)
		local x = sx * (W / 2 - 0.15)
		for _, gy in ipairs({ 1.35, 2.55 }) do
			b:P("SideGuard", "Block", { 0.1, 0.38, gz1 - gz0 }, { x, gy, (gz0 + gz1) / 2 }, alu, "Metal")
		end
		for _, z in ipairs({ gz0 + 0.3, (gz0 + gz1) / 2, gz1 - 0.3 }) do
			b:P("GuardBracket", "Block", { W / 2 - railX - 0.3, 0.2, 0.2 }, { sx * (railX + W / 2 - 0.15) / 2, 2.55, z }, "#2a2c31")
		end
	end)
	b:cylZ("FuelTank", 3.6, 1.7, { -(W / 2 - 1.2), 2.2, gz0 + 2.6 }, "#b8bdc4", "Metal")
	b:cylZ("FuelTankStrap", 0.15, 1.75, { -(W / 2 - 1.2), 2.2, gz0 + 1.5 }, "#222328")
	b:cylZ("FuelTankStrap", 0.15, 1.75, { -(W / 2 - 1.2), 2.2, gz0 + 3.7 }, "#222328")
	b:P("BatteryBox", "Block", { 1.6, 1.3, 2.0 }, { W / 2 - 1.2, 2.2, gz0 + 2.0 }, "#26272c")
	b:cylZ("AirTank", 3.0, 0.8, { W / 2 - 1.2, 2.0, gz0 + 5.0 }, "#26272c")
	b:cylZ("AirTank", 3.0, 0.8, { -(W / 2 - 1.2), 1.9, gz0 + 6.3 }, "#26272c")
	b:P("ToolBox", "Block", { 1.6, 1.3, 2.2 }, { W / 2 - 1.2, 2.3, gz1 - 1.5 }, "#3b3e46")
	b:P("Exhaust", "Block", { 0.4, 0.4, 1.2 }, { W / 2 - 1.0, 1.4, gz1 + 0.2 }, C.steel, "Metal")

	-- ===== interior =====
	local yFloor = 4.9
	b:P("CabFloor", "Block", { cabW - 0.4, 0.1, zCabBack - zFace - 1.0 }, { 0, yFloor, (zFace + zCabBack) / 2 + 0.3 }, C.interior, nil, nil, nil, "interior")
	b:P("Dash", "Block", { cabW - 0.6, 1.0, 1.1 }, { 0, yLowTop - 0.3, zFace + 1.05 }, C.interior, nil, nil, nil, "interior")
	b:P("DashTop", "Block", { cabW - 0.6, 0.12, 1.2 }, { 0, yLowTop + 0.23, zFace + 1.05 }, C.black, nil, { -6, 0, 0 }, nil, "interior")
	K.seat(b, -2.0, yFloor + 0.4, -8.9, nil, 1.15)
	K.seat(b, 2.0, yFloor + 0.4, -8.9, nil, 1.15)
	b:P("CenterSeat", "Block", { 1.3, 0.5, 1.3 }, { 0, yFloor + 0.6, -8.6 }, C.seat, "Fabric", nil, nil, "interior")
	K.steering(b, -2.0, yLowTop + 0.55, zFace + 1.9, 1.3)
	b:P("CabBackWall", "Block", { cabW - 0.4, yRoof - yLowTop + 3.0, 0.15 }, { 0, (yRoof + yLowTop - 3.0) / 2, zCabBack - 0.15 }, C.interior, nil, nil, nil, "interior")
	b:P("Curtain", "Block", { cabW - 0.6, 1.4, 0.1 }, { 0, yRoof - 0.8, zCabBack - 0.3 }, "#3e3f48", "Fabric", nil, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = r, w = ww, track = trackF, axles = { zFA, zRA }, length = zBox1 - zFace + 0.6, width = W, height = yBox1 }) })
end

G.samples = {
	{ id = "truck_box", color = "#f2f2f2", box = "#f4f5f6", stripe = "#1f5fbf", stripe2 = "#f2b705" },
	{ id = "truck_box_express", color = "#d0342c", box = "#e9eaec", stripe = "#d0342c", stripe2 = "#222428" },
}

return G
