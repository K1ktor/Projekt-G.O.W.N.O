-- Chaos.client: what a chaos minute looks and sounds like (rules and maths: Shared/Chaos, server: ChaosService).
--   * UI/Chaos sets the attribute ChaosShow = rule id on my player while I should see it (not in mini-games, not as a
--     newcomer). Influencer Disco is danced in IdleAnims.client, everything else is here.
--   * Body rules: the character of everybody with the attribute ChaosLook is hidden on this client only and a stand-in is
--     drawn in its place: copies of its parts, anchored, untouchable, following the real limbs every frame. The real
--     character is never moved, scaled or changed, so taking the stand-in away IS going back to normal.
--   * Bouncy Shoes: my own character gets a small hop after landing, always lower than a jump.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Chaos = require(Shared:WaitForChild("Chaos"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Feel = require(script.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local me = Players.LocalPlayer
local WHITE = Color3.new(1, 1, 1)
local FAR = { High = 260, Low = 130 } -- further away people look normal
local LEAVE = 1.15 -- a stand-in goes this much further away than it comes, so nothing flickers on the edge
local NEAR_CAMERA = 2.5 -- first person: don't look at my own head from the inside
local REBUILD = 0.4 -- s, accessories load one after another
local STEP = 4.5 -- studs between two squeaks
local KEEP = { "Decal", "DataModelMesh", "SurfaceAppearance", "SurfaceGui", "BaseWrap" } -- what a copied part keeps
local CLOTHES = { "Clothing", "ShirtGraphic", "BodyColors", "CharacterMesh" }

type Piece = { Limb: string, Offset: CFrame? } -- Offset = sits on the limb (hair, hat), nil = the limb itself
type StandIn = {
	Char: Model, Rule: string, Model: Model, Parts: { BasePart }, Pieces: { Piece }, Frames: { CFrame },
	Limbs: { [string]: BasePart }, Hidden: { any }, Tags: { [any]: { Was: Vector3, Mine: Vector3 } },
	Tall: number, Dirty: boolean, BuiltAt: number, Links: { RBXScriptConnection },
}
local standIns: { [Player]: StandIn } = {}
local walkers: { [Player]: { Pos: Vector3, Way: number, Fall: number } } = {}

local holder = Instance.new("Folder")
holder.Name = "ChaosFX"
holder.Parent = workspace

local function isOne(d: Instance, classes: { string }): boolean
	for _, class in classes do
		if d:IsA(class) then
			return true
		end
	end
	return false
end

local function rootOf(char: Model?): BasePart?
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function groundOf(char: Model, root: BasePart): CFrame
	local hum = char:FindFirstChildOfClass("Humanoid")
	local stand = if hum and hum.RigType == Enum.HumanoidRigType.R6 then 3 else root.Size.Y / 2 + (if hum then hum.HipHeight else 2)
	return root.CFrame * CFrame.new(0, -stand, 0)
end

local function limbsOf(char: Model): { [string]: BasePart }
	local out = {}
	for _, d in char:GetChildren() do
		if d:IsA("BasePart") and Chaos.Limbs[d.Name] then
			out[d.Name] = d
		end
	end
	return out
end

----------------------------------------------------------------------
-- Building a stand-in
----------------------------------------------------------------------
-- which limb every other part of the character hangs on: follows welds, otherwise the closest one
local function limbFinder(char: Model, limbs: { [string]: BasePart }): (BasePart) -> string?
	local near: { [Instance]: { Instance } } = {}
	for _, d in char:GetDescendants() do
		if d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("RigidConstraint") then
			local j = d :: any
			local a = if d:IsA("RigidConstraint") then j.Attachment0 and j.Attachment0.Parent else j.Part0
			local b = if d:IsA("RigidConstraint") then j.Attachment1 and j.Attachment1.Parent else j.Part1
			if a and b then
				near[a] = near[a] or {}
				near[b] = near[b] or {}
				table.insert(near[a], b)
				table.insert(near[b], a)
			end
		end
	end
	return function(part: BasePart): string?
		local seen: { [Instance]: boolean } = { [part] = true }
		local queue: { Instance } = { part }
		local i = 1
		while queue[i] do
			local at = queue[i]
			i += 1
			if limbs[at.Name] == at then
				return at.Name
			end
			for _, other in near[at] or {} do
				if not seen[other] then
					seen[other] = true
					table.insert(queue, other)
				end
			end
		end
		local best: string?, dist = nil, math.huge
		for name, limb in limbs do
			local d = (limb.Position - part.Position).Magnitude
			if d < dist then
				best, dist = name, d
			end
		end
		return best
	end
end

local function copyPart(from: BasePart, scale: Vector3): BasePart?
	local p = from:Clone()
	if not p then
		return nil
	end
	for _, d in p:GetDescendants() do
		if not isOne(d, KEEP) and d.Parent then
			d:Destroy()
		end
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.LocalTransparencyModifier = 0
	pcall(function()
		p.CollisionGroup = "ChaosStandIn"
	end)
	p.Size *= scale
	for _, d in p:GetDescendants() do
		if d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = 0
		elseif d:IsA("SpecialMesh") then
			local mesh = d :: SpecialMesh
			mesh.Offset *= scale
			if mesh.MeshType == Enum.MeshType.FileMesh then -- doesn't care about the size of its part
				mesh.Scale *= scale
			end
		end
	end
	return p
end

local function unhide(p: Player, s: StandIn)
	-- in first person the camera script keeps my body hidden and wouldn't notice that I showed it
	local head = s.Limbs.Head
	local inside = p == me and head ~= nil and (workspace.CurrentCamera.CFrame.Position - head.Position).Magnitude < 1.2
	for _, d in s.Hidden do
		d.LocalTransparencyModifier = if inside then 1 else 0
	end
	table.clear(s.Hidden)
	for tag, t in s.Tags do
		if tag.StudsOffsetWorldSpace == t.Mine then
			tag.StudsOffsetWorldSpace = t.Was
		end
	end
	table.clear(s.Tags)
end

local function remove(p: Player, quiet: boolean?)
	local s = standIns[p]
	if not s then
		return
	end
	standIns[p] = nil
	for _, link in s.Links do
		link:Disconnect()
	end
	s.Model:Destroy()
	s.Char:SetAttribute("ChaosStandIn", nil)
	unhide(p, s) -- a disguise or a funny dish hides it again in this very frame
	local root = rootOf(s.Char)
	if root and s.Char.Parent and not quiet and not Feel.Far(root.Position) then
		Feel.Impact(root.Position, 0.3, WHITE)
	end
end

local function create(p: Player, char: Model, rule: string)
	-- Clone Day: the parts come from somebody else, the movement stays mine
	local from: Model = char
	if rule == "clones" then
		local star = Chaos.Star()
		if not star or star == p or not star.Character then
			return
		end
		from = star.Character
	end
	local limbs, looks = limbsOf(char), limbsOf(from)
	local root = rootOf(char)
	local head = limbs.Head
	if not root or not head then
		return
	end
	for name in looks do
		if not limbs[name] then
			return -- not all here yet, or two different kinds of body
		end
	end

	local model = Instance.new("Model")
	model.Name = "StandIn"
	local hum, real = Instance.new("Humanoid"), from:FindFirstChildOfClass("Humanoid")
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.EvaluateStateMachine = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	if real then
		hum.RigType = real.RigType
	end
	hum.Parent = model -- clothes are only drawn next to a humanoid
	for _, d in from:GetChildren() do
		if isOne(d, CLOTHES) then
			local copy = d:Clone()
			if copy then
				copy.Parent = model
			end
		end
	end

	local parts: { BasePart }, pieces: { Piece } = {}, {}
	local limbFor = limbFinder(from, looks)
	for _, d in from:GetDescendants() do
		if not d:IsA("BasePart") or d.Name == "HumanoidRootPart" or d.Transparency >= 1 then
			continue
		end
		local limb = limbFor(d)
		if not limb then
			continue
		end
		local on = looks[limb]
		local scale = Chaos.Scale(rule, limb)
		local offset: CFrame? = nil
		if on ~= d then
			local o = on.CFrame:ToObjectSpace(d.CFrame)
			offset = o - o.Position + o.Position * scale
			scale = Chaos.Turned(scale, o)
		end
		local copy = copyPart(d, scale)
		if copy then
			copy.Parent = model
			table.insert(parts, copy)
			table.insert(pieces, { Limb = limb, Offset = offset })
		end
	end

	local s: StandIn = {
		Char = char, Rule = rule, Model = model, Parts = parts, Pieces = pieces, Frames = table.create(#parts, CFrame.new()),
		Limbs = limbs, Hidden = {}, Tags = {},
		Tall = groundOf(char, root):PointToObjectSpace(head.Position).Y + head.Size.Y / 2,
		Dirty = false, BuiltAt = os.clock(), Links = {},
	}
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			table.insert(s.Hidden, d)
		elseif d:IsA("BillboardGui") then
			local was = d.StudsOffsetWorldSpace
			local mine = was + Vector3.new(0, Chaos.TagLift(rule, s.Tall, head.Size.Y / 2), 0)
			d.StudsOffsetWorldSpace = mine
			s.Tags[d] = { Was = was, Mine = mine }
		end
	end
	local function changed(d: Instance)
		if d:IsA("BasePart") or d:IsA("Decal") or isOne(d, CLOTHES) or d:IsA("BillboardGui") then
			s.Dirty = true
		end
	end
	s.Links = { char.DescendantAdded:Connect(changed), char.DescendantRemoving:Connect(changed) }
	standIns[p] = s
	char:SetAttribute("ChaosStandIn", true) -- on this client only: photo mode leaves the body alone
end

local function draw(p: Player, s: StandIn, eye: Vector3)
	for _, d in s.Hidden do
		d.LocalTransparencyModifier = 1 -- every frame: the camera script writes the same property on my body
	end
	local root = rootOf(s.Char)
	if not root or (p == me and (eye - s.Limbs.Head.Position).Magnitude < NEAR_CAMERA) then
		s.Model.Parent = nil
		return
	end
	local ground = groundOf(s.Char, root)
	local posed: { [string]: CFrame } = {}
	for i, piece in s.Pieces do
		local at = posed[piece.Limb]
		if not at then
			local limb = s.Limbs[piece.Limb]
			at = ground * Chaos.Pose(s.Rule, piece.Limb, ground:ToObjectSpace(limb.CFrame), limb.Size.Y / 2, s.Tall)
			posed[piece.Limb] = at
		end
		s.Frames[i] = if piece.Offset then at * piece.Offset else at
	end
	workspace:BulkMoveTo(s.Parts, s.Frames, Enum.BulkMoveMode.FireCFrameChanged)
	s.Model.Parent = holder
end

local function drawBodies(rule: string?, eye: Vector3)
	local quality = me:GetAttribute("FxQuality")
	local far = if quality == "Low" or quality == "Off" then FAR.Low else FAR.High
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local root = rootOf(char)
		local s = standIns[p]
		local dist = if root then (root.Position - eye).Magnitude else math.huge
		-- CanLook again: the server's answer is a moment late
		local on = rule ~= nil and char ~= nil and dist < far * (if s then LEAVE else 1) and p:GetAttribute("ChaosLook") == true and Chaos.CanLook(p)
		if s and (not on or s.Char ~= char or s.Rule ~= rule) then
			remove(p)
			s = nil
		elseif s and s.Dirty and os.clock() - s.BuiltAt > REBUILD then
			remove(p, true)
			s = nil
		end
		if on and not s then
			create(p, char :: Model, rule :: string)
			s = standIns[p]
		end
		if s then
			draw(p, s, eye)
		end
	end
end

----------------------------------------------------------------------
-- Bouncy and squeaky shoes
----------------------------------------------------------------------
local function walk(rule: string?)
	if rule ~= "bounce" and rule ~= "squeak" then
		table.clear(walkers)
		return
	end
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local root = rootOf(char)
		if not char or not root or not p:GetAttribute("ChaosLook") or not Chaos.CanLook(p) then
			walkers[p] = nil
			continue
		end
		local w = walkers[p] or { Pos = root.Position, Way = 0, Fall = 0 }
		walkers[p] = w
		local v = root.AssemblyLinearVelocity
		local moved = root.Position - w.Pos
		w.Pos = root.Position
		if v.Y < -2 then
			w.Fall = math.max(w.Fall, -v.Y)
			continue
		end
		local fall = w.Fall
		w.Fall = 0
		if rule == "bounce" then
			local up = Chaos.Hop(fall)
			if up > 0 then
				if not Feel.Far(root.Position) then
					Sounds.PlayAt("ToyBoing", root.Position, { Pitch = 1.5 - up / 90, Volume = 0.2 + up / 90 })
				end
				if p == me and v.Y < up and not root.Anchored then -- a trampoline throws higher than that
					root.AssemblyLinearVelocity = Vector3.new(v.X, up, v.Z)
				end
			end
		elseif v.Y < 2 then
			w.Way += math.min(Vector3.new(moved.X, 0, moved.Z).Magnitude, STEP)
			if w.Way >= STEP or fall > 14 then
				w.Way = 0
				if not Feel.Far(root.Position) then
					Sounds.PlayAt("ChaosSqueak", root.Position, { Pitch = 0.85 + p.UserId % 7 * 0.08 })
				end
			end
		end
	end
end

RunService.RenderStepped:Connect(function()
	local id = me:GetAttribute("ChaosShow")
	local rule = Chaos.ById[id]
	if rule or next(standIns) then
		drawBodies(if rule and rule.Body then id else nil, workspace.CurrentCamera.CFrame.Position)
	end
	walk(id)
end)
Players.PlayerRemoving:Connect(function(p: Player)
	remove(p, true)
	walkers[p] = nil
end)
