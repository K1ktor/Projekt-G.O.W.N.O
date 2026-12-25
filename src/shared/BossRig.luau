-- BossRig: builder + mover for the giant bosses (BossModel = crab, WasherModel = washing machine). Clients only.
-- local b = BossRig.new("Name", pivots, parents); b.joint("Arm"); b.box(...); return b.rig
-- pivots[group] = point it turns around ("Body" = everything), parents[group] = group it hangs on (default "Body").
-- Pose(rig, root, joints) -> one CFrame per part, in the order of rig.Parts, for workspace:BulkMoveTo.
-- Model space: ground at Y = 0, front = -Z.
local BossRig = {}

export type Rig = {
	Model: Model, Parts: { BasePart }, Offsets: { CFrame }, Joint: { string }, Glow: { BasePart }, Screen: { BasePart },
	Pivots: { [string]: Vector3 }, Parents: { [string]: string },
}

function BossRig.Rot(r: { number }?): CFrame
	return if r then CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3])) else CFrame.new()
end
local rot = BossRig.Rot

function BossRig.new(name: string, pivots: { [string]: Vector3 }, parents: { [string]: string }): any
	local model = Instance.new("Model")
	model.Name = name
	local rig: Rig = { Model = model, Parts = {}, Offsets = {}, Joint = {}, Glow = {}, Screen = {}, Pivots = pivots, Parents = parents }
	local joint = "Body"
	local b = { rig = rig }
	function b.joint(group: string)
		joint = group
	end
	function b.part(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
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
		table.insert(rig.Offsets, CFrame.new(-pivots[joint]) * cf)
		table.insert(rig.Joint, joint)
		return p
	end
	function b.box(x: number, y: number, z: number, sx: number, sy: number, sz: number, c: Color3, r: { number }?, m: Enum.Material?): Part
		return b.part(Vector3.new(sx, sy, sz), CFrame.new(x, y, z) * rot(r), c, m)
	end
	function b.ball(x: number, y: number, z: number, d: number, c: Color3, m: Enum.Material?): Part
		return b.part(Vector3.new(d, d, d), CFrame.new(x, y, z), c, m, Enum.PartType.Ball)
	end
	-- squashed ball
	function b.egg(x: number, y: number, z: number, sx: number, sy: number, sz: number, c: Color3, r: { number }?): Part
		local p = b.box(x, y, z, sx, sy, sz, c, r)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return p
	end
	-- cylinder whose axis looks forward
	function b.lens(x: number, y: number, z: number, thick: number, d: number, c: Color3, m: Enum.Material?): Part
		return b.part(Vector3.new(thick, d, d), CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0), c, m, Enum.PartType.Cylinder)
	end
	function b.pole(from: Vector3, to: Vector3, d: number, c: Color3): Part
		return b.part(Vector3.new((to - from).Magnitude, d, d), CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.pi / 2, 0), c, nil, Enum.PartType.Cylinder)
	end
	return b
end

-- joints[name] = rotation around the pivot of the group
function BossRig.Pose(rig: Rig, root: CFrame, joints: { [string]: CFrame }): { CFrame }
	local pivots, parents = rig.Pivots, rig.Parents
	local body = root * CFrame.new(pivots.Body) * (joints.Body or CFrame.identity) * CFrame.new(-pivots.Body)
	local world: { [string]: CFrame } = {}
	local function of(name: string): CFrame
		if not world[name] then
			local parent = if name == "Body" then root elseif parents[name] then of(parents[name]) * CFrame.new(-pivots[parents[name]]) else body
			world[name] = parent * CFrame.new(pivots[name]) * (joints[name] or CFrame.identity)
		end
		return world[name]
	end
	local out = table.create(#rig.Offsets)
	for i, offset in rig.Offsets do
		out[i] = of(rig.Joint[i]) * offset
	end
	return out
end

function BossRig.Smooth(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

-- 0 -> 1 -> 0 over an attack: up during the warning, down after the hit
function BossRig.Hump(t: number, rise: number, hold: number, fall: number): number
	return BossRig.Smooth(t / rise) * (1 - BossRig.Smooth((t - hold) / fall))
end

return BossRig
