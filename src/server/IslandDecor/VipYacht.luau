--!nonstrict
-- S.S. Clout, the flying yacht. Built once by VipFerryService into ReplicatedStorage; every client clones
-- and flies its own copy (UI/VipFerry), so nothing here collides.
-- Yacht space: bow = -Z, deck floor = y 0, pier on the port side (-X). Riders stand on VipFerryPlan.Spots.
local Kit = require(script.Parent.LavaCloudKit)
local WorldText = require(game:GetService("ReplicatedStorage").Shared.WorldText)

local rgb = Color3.fromRGB
local v3 = Vector3.new
local cfn = CFrame.new
local function rot(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local WHITE = rgb(250, 250, 252)
local NAVY = rgb(24, 32, 70)
local GOLD = rgb(255, 196, 55)
local TEAL = rgb(64, 224, 208)
local TEAK = rgb(196, 140, 86)
local GLASS = rgb(40, 60, 90)

local M = Enum.Material
local FOIL = { mat = M.Foil }
local GLOW = { mat = M.Neon }
local SHADE = { shadow = true }

local function text(part: BasePart, face: Enum.NormalId, msg: string)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.LightInfluence = 0
	sg.Parent = part
	WorldText.Sign(sg, msg, 2)
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Text = msg
	tl.TextScaled = true
	tl.Font = Enum.Font.FredokaOne
	tl.TextColor3 = GOLD
	tl.Parent = sg
end

return function(): Model
	local b = Kit.model("VipYacht", CFrame.new())
	local root = b:box(v3(2, 2, 2), cfn(0, -3, 0), WHITE, { alpha = 1, name = "Root" })
	-- hull: teak deck, white topsides, navy belly, each layer shorter and narrower
	b:box(v3(16, 0.4, 50), cfn(0, -0.2, 3), TEAK, { mat = M.WoodPlanks, shadow = true })
	for i, l in { { 17, 3.4, 52, -2, WHITE }, { 14.5, 2.6, 48, -5, WHITE }, { 11, 2.6, 42, -7.6, NAVY } } do
		b:box(v3(l[1], l[2], l[3]), cfn(0, l[4], 3), l[5], SHADE)
		-- pointed bow: two mirrored wedges lying on their side
		local len = 16 - i * 2
		for _, s in { -1, 1 } do
			b:wedge(v3(l[2], l[1] / 2, len), cfn(s * l[1] / 4, l[4], 3 - l[3] / 2 - len / 2) * rot(0, 0, s * -90), l[5], SHADE)
		end
	end
	b:box(v3(17.4, 0.6, 52.4), cfn(0, -3.6, 3), GOLD, FOIL)
	for _, s in { -1, 1 } do
		local side = b:box(v3(0.3, 2.6, 22), cfn(s * 8.6, -1.9, 6), NAVY)
		text(side, if s < 0 then Enum.NormalId.Left else Enum.NormalId.Right, "S.S. CLOUT")
		-- rails; the port side is open where the pier is
		for z = -20, 24, 4 do
			if s > 0 or z < -14 or z > -2 then
				b:box(v3(0.35, 2.6, 0.35), cfn(s * 8, 1.3, z), WHITE)
			end
		end
		if s > 0 then
			b:box(v3(0.5, 0.4, 49), cfn(8, 2.7, 3), GOLD, FOIL)
		else
			b:box(v3(0.5, 0.4, 8), cfn(-8, 2.7, -17.5), GOLD, FOIL)
			b:box(v3(0.5, 0.4, 29), cfn(-8, 2.7, 13), GOLD, FOIL)
		end
		b:bar(v3(s * 8, 2.7, -21.5), v3(0, 3.4, -35), 0.45, GOLD, FOIL)
		-- jet wings with turbines; they hang low so the port one fits under the pier
		b:bar(v3(s * 5, -6, 15), v3(s * 17, -10.5, 15), 9, WHITE, SHADE, 0.8)
		b:bar(v3(s * 5, -5.6, 10.4), v3(s * 17, -10.1, 10.4), 0.9, TEAL, GLOW, 0.4)
		b:cyl(12, 5.4, cfn(s * 18.5, -10.8, 15) * rot(90, 0, 0), NAVY, SHADE)
		b:cyl(1.4, 6, cfn(s * 18.5, -10.8, 9.6) * rot(90, 0, 0), GOLD, FOIL)
		b:cyl(0.8, 4.2, cfn(s * 18.5, -10.8, 21) * rot(90, 0, 0), TEAL, GLOW)
		local jet = b:box(v3(1, 1, 1), cfn(s * 18.5, -10.8, 21.6) * rot(90, 0, 0), TEAL, { alpha = 1, name = "Jet" })
		b:particles(jet, TEAL, WHITE, 26, 22, 3, 0.9)
		-- hover pads under the hull
		for _, z in { -12, 14 } do
			b:cyl(1.2, 5, cfn(s * 4, -9.4, z), GOLD, FOIL)
			b:cyl(0.6, 4, cfn(s * 4, -10.2, z), TEAL, GLOW)
		end
	end
	-- cabin in the stern, two decks + flybridge
	b:box(v3(12.5, 6, 20), cfn(0, 3, 14), WHITE, SHADE)
	b:box(v3(12.8, 2.4, 18), cfn(0, 3.6, 13.6), GLASS, { mat = M.Glass })
	b:box(v3(10, 2.4, 0.4), cfn(0, 3.6, 3.9), GLASS, { mat = M.Glass })
	b:box(v3(14.5, 0.7, 23), cfn(0, 6.3, 14), GOLD, FOIL)
	b:box(v3(9.5, 4.4, 12), cfn(0, 8.8, 16), WHITE, SHADE)
	b:box(v3(9.8, 1.9, 10.4), cfn(0, 9.2, 15.6), GLASS, { mat = M.Glass })
	b:box(v3(11, 0.6, 14), cfn(0, 11.3, 16), GOLD, FOIL)
	b:bar(v3(-4, 11.5, 20), v3(-2, 17, 21), 0.8, WHITE)
	b:bar(v3(4, 11.5, 20), v3(2, 17, 21), 0.8, WHITE)
	b:box(v3(6, 0.8, 2), cfn(0, 17, 21), WHITE)
	b:star(2.6, cfn(0, 20, 21), GOLD, GLOW)
	-- red carpet + lights on the front deck
	b:box(v3(4, 0.1, 24), cfn(0, 0.06, -9), rgb(190, 25, 50), { mat = M.Fabric })
	for _, p in { { -7, -20 }, { 7, -20 }, { 7, -1 }, { -7, 2 } } do
		b:ball(1.1, v3(p[1], 3.4, p[2]), rgb(255, 226, 130), GLOW)
	end
	b:light(root, rgb(255, 226, 130), 40, 1.2)

	-- only the root is anchored: moving it moves everything
	for _, d in b.Model:GetDescendants() do
		if d:IsA("BasePart") and d ~= root then
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = root, d
			w.Parent = d
			d.Anchored = false
			d.Massless = true
		end
	end
	b.Model.PrimaryPart = root -- 3 studs under the deck origin (UI/VipFerry ROOT_OFFSET)
	return b.Model
end
