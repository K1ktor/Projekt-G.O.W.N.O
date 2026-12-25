-- BossModel: KING CRABARAZZI, a giant crab paparazzo who lives in an old camera. Built and moved by every client (UI/Boss).
-- Build() -> rig; Pose(rig, root, joints) returns the CFrame of every part for BulkMoveTo; Animate(now, info) -> root offset, joints.
-- Model space: ground at Y = 0, front = -Z, about 46 wide and 48 tall.
local BossModel = {}

export type Rig = { Model: Model, Parts: { BasePart }, Offsets: { CFrame }, Joint: { string }, Glow: { BasePart }, Screen: { BasePart } }
export type Info = { Phase: string, StartAt: number, Attack: any?, Rage: boolean, Warn: { [string]: number }, Drop: number }

local CORAL, DARK, CREAM = Color3.fromRGB(255, 92, 104), Color3.fromRGB(196, 48, 92), Color3.fromRGB(255, 222, 186)
local CAMERA, CAMERA2, CHROME = Color3.fromRGB(44, 48, 78), Color3.fromRGB(74, 80, 122), Color3.fromRGB(206, 214, 232)
local GOLD, CYAN, INK, WHITE = Color3.fromRGB(255, 205, 60), Color3.fromRGB(70, 225, 255), Color3.fromRGB(24, 20, 34), Color3.fromRGB(255, 255, 255)
local PINK, LIME = Color3.fromRGB(255, 90, 190), Color3.fromRGB(130, 255, 90)

-- pivots of the moving groups; a jaw hangs on its arm
local PIVOTS: { [string]: Vector3 } = {
	Body = Vector3.new(0, 10, 0),
	EyeL = Vector3.new(-9, 18, -11),
	EyeR = Vector3.new(9, 18, -11),
	ArmL = Vector3.new(-17, 12, -8),
	ArmR = Vector3.new(17, 12, -8),
	JawL = Vector3.new(-24, 21, -21),
	JawR = Vector3.new(24, 21, -21),
}
local PARENT: { [string]: string } = { JawL = "ArmL", JawR = "ArmR" }
for _, side in { "L", "R" } do
	for i = 1, 3 do
		PIVOTS["Leg" .. side .. i] = Vector3.new(if side == "L" then -14 else 14, 9, -4 + (i - 1) * 7)
	end
end

local function rot(r: { number }?): CFrame
	return if r then CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3])) else CFrame.new()
end

function BossModel.Build(): Rig
	local model = Instance.new("Model")
	model.Name = "KingCrabarazzi"
	local rig: Rig = { Model = model, Parts = {}, Offsets = {}, Joint = {}, Glow = {}, Screen = {} }
	local joint = "Body"
	local function part(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.CastShadow = size.X * size.Y * size.Z > 400
		p.CFrame = cf
		p.Parent = model
		table.insert(rig.Parts, p)
		table.insert(rig.Offsets, CFrame.new(-PIVOTS[joint]) * cf)
		table.insert(rig.Joint, joint)
		return p
	end
	local function box(x: number, y: number, z: number, sx: number, sy: number, sz: number, c: Color3, r: { number }?, m: Enum.Material?): Part
		return part(Vector3.new(sx, sy, sz), CFrame.new(x, y, z) * rot(r), c, m)
	end
	local function ball(x: number, y: number, z: number, d: number, c: Color3, m: Enum.Material?): Part
		return part(Vector3.new(d, d, d), CFrame.new(x, y, z), c, m, Enum.PartType.Ball)
	end
	-- squashed ball
	local function egg(x: number, y: number, z: number, sx: number, sy: number, sz: number, c: Color3, r: { number }?): Part
		local p = box(x, y, z, sx, sy, sz, c, r)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return p
	end
	-- cylinder whose axis looks forward
	local function lens(x: number, y: number, z: number, thick: number, d: number, c: Color3, m: Enum.Material?): Part
		return part(Vector3.new(thick, d, d), CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0), c, m, Enum.PartType.Cylinder)
	end
	local function pole(from: Vector3, to: Vector3, d: number, c: Color3): Part
		return part(Vector3.new((to - from).Magnitude, d, d), CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.pi / 2, 0), c, nil, Enum.PartType.Cylinder)
	end

	-- body with a face
	egg(0, 11, 0, 40, 17, 32, CORAL)
	egg(0, 7.4, 1, 35, 12, 29, CREAM)
	for _, sx in { -1, 1 } do
		egg(sx * 13, 11.5, -11.6, 6, 3.6, 3, PINK, { 0, sx * -28, 0 }) -- cheeks
		egg(sx * 12, 18, 3, 5, 2.4, 5, DARK) -- dots
		egg(sx * 16, 15.5, 7, 4, 2, 4, DARK)
	end
	box(0, 10.6, -15.6, 11, 1.4, 1.6, INK) -- grin
	for _, sx in { -1, 1 } do
		box(sx * 5.9, 11.7, -15.1, 1.4, 2.6, 1.6, INK, { 0, 0, sx * -28 })
		box(sx * 1.5, 9.9, -16, 2.4, 2.2, 1, WHITE) -- two teeth
		box(sx * 2.6, 5.2, -14.6, 4.4, 3.4, 1.2, GOLD, { 0, 0, sx * 18 }) -- bow tie
	end
	ball(0, 5.2, -14.9, 2, PINK)

	-- the camera he lives in
	box(0, 26, 4, 34, 19, 17, CAMERA)
	box(0, 26, 4, 34.4, 7, 17.4, CAMERA2)
	box(0, 36.4, 4, 30, 2, 14, CHROME, nil, Enum.Material.Metal)
	box(0, 16.8, 4, 31, 1.6, 15, CHROME, nil, Enum.Material.Metal)
	lens(0, 26.4, -6.2, 5, 17, CHROME, Enum.Material.Metal)
	lens(0, 26.4, -8.2, 5, 14.4, INK)
	lens(0, 26.4, -10.4, 1, 11.4, Color3.fromRGB(40, 70, 170))
	lens(0, 26.4, -10.9, 0.6, 7, Color3.fromRGB(80, 60, 200))
	table.insert(rig.Glow, lens(0, 26.4, -11.3, 0.5, 11, WHITE, Enum.Material.Neon))
	egg(-3, 29.6, -11, 3, 2.2, 0.8, WHITE)
	box(-11, 39.4, 1, 9, 5, 7, CAMERA) -- flash
	table.insert(rig.Glow, box(-11, 39.4, -2.8, 7.4, 3.6, 0.6, WHITE, nil, Enum.Material.Neon))
	box(12.5, 38.4, 2, 5, 2.4, 5, DARK) -- shutter button
	table.insert(rig.Screen, box(12.6, 31.4, -4.8, 4.4, 2.6, 0.5, LIME, nil, Enum.Material.Neon)) -- battery light
	box(0, 26, 13, 20, 12, 1, INK) -- screen on the back
	box(0, 26, 13.6, 18, 10.4, 0.4, Color3.fromRGB(90, 200, 255), nil, Enum.Material.Neon)
	-- crown
	box(1.5, 38.8, 4, 11, 2.6, 9, GOLD, nil, Enum.Material.Metal)
	for i = -1, 1 do
		for _, z in { 0.4, 7.6 } do
			box(1.5 + i * 4.2, 41.8, z, 2.4, 4.4, 1.4, GOLD, nil, Enum.Material.Metal)
			ball(1.5 + i * 4.2, 44.6, z, 2, if i == 0 then PINK else CYAN, Enum.Material.Neon)
		end
	end

	-- eyes on stalks: camera lenses too
	for _, side in { "L", "R" } do
		local sx = if side == "L" then -1 else 1
		joint = "Eye" .. side
		pole(Vector3.new(sx * 9, 17, -11), Vector3.new(sx * 13, 27, -15), 2.6, CORAL)
		ball(sx * 13, 29.6, -15.4, 9, WHITE)
		lens(sx * 13, 29.6, -19.4, 1.6, 6, CHROME, Enum.Material.Metal)
		lens(sx * 12.6, 29.6, -20, 1.2, 4.8, INK)
		ball(sx * 12.6 + 1, 30.8, -20.6, 1.5, WHITE, Enum.Material.Neon)
		box(sx * 13, 33.2, -17.6, 8, 1.6, 6, DARK, { 14, 0, sx * -16 }) -- cheeky eyelid

		-- arms: a big pincer each, he films himself with the right one
		joint = "Arm" .. side
		pole(Vector3.new(sx * 16, 11, -7), Vector3.new(sx * 25, 13, -13), 5, DARK)
		ball(sx * 25, 13, -13, 6.4, CORAL)
		pole(Vector3.new(sx * 25, 13, -13), Vector3.new(sx * 24, 20, -19), 5, DARK)
		egg(sx * 24, 23, -21, 12, 13, 10, CORAL)
		egg(sx * 28, 32, -22, 6, 13, 6, CORAL, { 0, 0, sx * -12 })
		for i = 0, 2 do
			box(sx * (25.4 - i * 0.1), 28.6 + i * 3, -22, 2, 1.7, 2.6, CREAM, { 0, 0, 45 })
		end
		joint = "Jaw" .. side
		egg(sx * 19.6, 29.6, -22, 5, 11, 5.4, DARK, { 0, 0, sx * 20 })
		for i = 0, 1 do
			box(sx * (21.4 - i * 0.6), 28.4 + i * 3, -22, 1.8, 1.6, 2.4, CREAM, { 0, 0, 45 })
		end

		for i = 1, 3 do
			joint = "Leg" .. side .. i
			local z = -4 + (i - 1) * 7
			local out = z + (i - 2) * 6 + 1
			pole(Vector3.new(sx * 14, 9, z), Vector3.new(sx * 25, 13, out), 3.6, DARK)
			ball(sx * 25, 13, out, 4.6, CORAL)
			pole(Vector3.new(sx * 25, 13, out), Vector3.new(sx * 29, 0.8, out + (i - 2) * 2), 3, DARK)
			ball(sx * 29, 1, out + (i - 2) * 2, 2.4, INK)
		end
	end
	return rig
end

-- one CFrame per part, in the order of rig.Parts. joints[name] = rotation around the pivot of the group
function BossModel.Pose(rig: Rig, root: CFrame, joints: { [string]: CFrame }): { CFrame }
	local body = root * CFrame.new(PIVOTS.Body) * (joints.Body or CFrame.identity) * CFrame.new(-PIVOTS.Body)
	local world: { [string]: CFrame } = {}
	local function of(name: string): CFrame
		if not world[name] then
			local parent = if name == "Body" then root elseif PARENT[name] then of(PARENT[name]) * CFrame.new(-PIVOTS[PARENT[name]]) else body
			world[name] = parent * CFrame.new(PIVOTS[name]) * (joints[name] or CFrame.identity)
		end
		return world[name]
	end
	local out = table.create(#rig.Offsets)
	for i, offset in rig.Offsets do
		out[i] = of(rig.Joint[i]) * offset
	end
	return out
end

local function smooth(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

-- 0 -> 1 -> 0 over the attack: up during the warning, down after the hit
local function hump(t: number, rise: number, hold: number, fall: number): number
	return smooth(t / rise) * (1 - smooth((t - hold) / fall))
end

-- where his root is (relative to his place on the floor) and how every group is turned
function BossModel.Animate(now: number, info: Info): (CFrame, { [string]: CFrame }, number)
	local angry = if info.Rage then 1.6 else 1
	local w = now % 1000 * angry
	local y, tilt, roll, spin = math.sin(w * 2.2) * 0.5, 0, 0, 0
	local arms, snap, eyes, legs, glow = math.sin(w * 2.2) * 4, math.max(0, math.sin(w * 5)) * 16, math.sin(w * 1.7) * 5, 5, 0
	local t = now - info.StartAt

	if info.Phase == "Fight" and t < info.Drop then
		y = 320 * (1 - math.clamp(t / info.Drop, 0, 1))
		arms, legs, snap = 40, 30, 30
	elseif info.Phase == "Fight" and t < info.Drop + 0.5 then
		y = -3.5 * math.sin((t - info.Drop) / 0.5 * math.pi)
	elseif info.Phase == "Down" then
		-- flips onto his camera, kicks, then takes off like a rocket
		local a = smooth(t / 0.7)
		roll = 180 * a
		y = 16 * a + math.sin(math.clamp(t / 0.7, 0, 1) * math.pi) * 14 + math.max(0, t - 4.6) ^ 2 * 90
		spin = math.max(0, t - 4.2) * 500
		legs, arms, snap = 32, math.sin(now * 14) * 24, math.abs(math.sin(now * 12)) * 30
	elseif info.Phase == "Gone" then
		-- waves and jumps away
		arms = math.sin(now * 9) * 26
		y = if t < 2 then y else -4 * math.sin(math.clamp((t - 2) / 0.5, 0, 1) * math.pi) + math.max(0, t - 2.5) ^ 2 * 130
	end

	local attack = info.Attack
	if attack and info.Phase == "Fight" then
		local at = now - attack.At
		local warn = info.Warn[attack.Kind] or 1
		if attack.Kind == "Phones" and at < warn + 0.6 then
			local a = hump(at, 0.35, warn - 0.3, 0.5)
			arms += 46 * a + math.sin(now * 16) * 9 * a
			snap += 24 * a
			tilt = -8 * a
		elseif attack.Kind == "Flash" and at < warn + 0.7 then
			local a = hump(at, 0.6, warn, 0.5)
			tilt = -13 * a + 20 * hump(at - warn + 0.1, 0.1, 0.15, 0.35)
			eyes = -14 * a
			arms -= 12 * a
			glow = if at < warn then math.clamp(at / warn, 0, 1) ^ 2 * (0.6 + 0.4 * math.sin(now * 26)) else 1 - math.clamp((at - warn) / 0.5, 0, 1)
		elseif attack.Kind == "Flop" and at < warn + 0.6 then
			local crouch = 0.6
			if at < crouch then
				y = -4 * smooth(at / crouch)
			elseif at < warn then
				local a = (at - crouch) / (warn - crouch)
				y = 30 * 4 * a * (1 - a) -- up and down
				legs, arms, snap = 26, 34, 30
			else
				y = -4 * math.sin(math.clamp((at - warn) / 0.6, 0, 1) * math.pi)
			end
		elseif attack.Kind == "Low" and now < attack.Ends then
			local a = math.min(smooth(at / 0.6), smooth((attack.Ends - now) / 0.5))
			y = -4.5 * a + math.sin(now * 1.6) * 0.4
			tilt = 9 * a
			eyes = 52 * a
			arms = -34 * a
			snap = 0
			legs = 1
		end
	end

	local joints: { [string]: CFrame } = {}
	joints.Body = rot({ tilt, spin, roll })
	for _, side in { "L", "R" } do
		local sx = if side == "L" then -1 else 1
		joints["Eye" .. side] = rot({ -eyes, 0, sx * eyes * 0.4 })
		joints["Arm" .. side] = rot({ arms, 0, sx * arms * 0.35 })
		joints["Jaw" .. side] = rot({ 0, 0, sx * snap })
		for i = 1, 3 do
			joints["Leg" .. side .. i] = rot({ 0, math.sin(w * 6 + i * 2.1 + sx) * legs, sx * math.cos(w * 6 + i * 2.1) * legs * 0.4 })
		end
	end
	return CFrame.new(0, y, 0), joints, glow
end

return BossModel
