-- ViralRunService: "Viral Run", the adventure track on its own island north of the hub.
--   * Get there by car (bridge at X = -390) or through the portal next to the spawn / Crate Market.
--   * The start line is a paid gate: walk up to it, see the entry fee (grows with Fame level and income),
--     press PLAY. After a short head start a wave of haters chases you through the stage. The wave stops
--     at the SAFE ZONE at the end of the stage. There you choose: EXIT portal (keep everything you
--     picked up) or the next stage (better loot, more risk).
--   * Caught = ragdoll, loot of this run lost, back to the start. Nothing you owned before is ever lost.
--   * Fame level = run speed and which stages are open. Loot = crates and influencers standing on the
--     stages (shared by the server, they respawn). A run has a limited number of loot slots; with full
--     slots, better loot replaces the worst item. Picked loot runs beside the player (drawn by clients).
--   * EXIT sends everything straight to the base: influencers at once, crates to pads / stash. Crates
--     that don't fit wait in data.ViralRun.Pending and arrive as soon as there is space.
--   * Server-authoritative: fee, progress, wave, level doors, loot and a speed budget (no teleporting to
--     the last stage). The client draws the wave / hazards / HUD, applies WalkSpeed, mud and boost, and
--     decides whether its own runner was hit by a hazard (a hit only costs time).
--   * The VIP game pass gives extra loot slots in every run (Config.ViralRun.VipSlots).
--   * Robux: a speed boost (GrantBoost) and an occasional offer window, only at the gate or after a
--     successful run.
-- Tuning: Config.ViralRun. Track geometry, hazards and wave maths: Shared/ViralRunPlan.
--
-- Contract with ViralRun.client:
--   ReplicatedStorage.ViralRunState (Folder): attribute Origin (CFrame of the start line, +Z = forward);
--     one Configuration per runner: UserId, Stage, T0 (GetServerTimeNow when the stage was entered),
--     Wave (wave speed), and one child Model per picked item (template for the companion; attribute Slot).
--   Player attributes: InViralRun, ViralRunSpeed (nil outside a run), ViralRunNormal, ViralBest.
--   Remote ViralRunState(state) to the runner, ViralRunAction("Enter") from the gate window.
--   Tags: ViralDoor (MinLevel), ViralBelt (Velocity).
--
-- Public API (both "." and ":" calls work): IsRunning(player) -> boolean,
--   GrantBoost(player, "Speed", runs), EntryFee(player) -> number
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Plan = require(ReplicatedStorage.Shared.ViralRunPlan)
local CrateModels = require(ReplicatedStorage.Shared.CrateModels)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local ViralRunService = {}

local V = Config.ViralRun
local TICK = 0.1
local PORTAL_COOLDOWN = 2.5
local PICK_RADIUS = 6
local PORTAL_RADIUS = 5
local CATCH_MARGIN = 1.5 -- studs in the runner's favour (network delay)
local GATE_DEPTH = 16 -- the gate window opens this far in front of the start line
local PENDING_MAX = 30

local WHITE = Color3.new(1, 1, 1)
local DARK = Color3.fromRGB(20, 16, 34)
local METAL = Color3.fromRGB(52, 48, 74)
local PINK = Color3.fromRGB(255, 80, 200)
local CYAN = Color3.fromRGB(0, 235, 255)
local GREEN = Color3.fromRGB(80, 255, 140)
local RED = Color3.fromRGB(255, 70, 90)
local GOLD = Color3.fromRGB(255, 215, 60)

type Loot = { Kind: string, Id: string, Mutation: string?, Name: string, Rarity: string?, Color: Color3, Value: number }
type Item = { Slot: number, Loot: Loot, Model: Model? }
type Spot = { Stage: number, X: number, S: number, Kind: string, Loot: Loot?, Model: Instance?, RespawnAt: number }
type Run = {
	Stage: number, -- last stage entered
	Cleared: number, -- last stage whose safe zone was reached
	T0: number,
	Wave: number,
	LastS: number,
	LastX: number,
	Budget: number,
	Speed: number,
	LockNoteAt: number,
	Items: { Item },
	Slots: number,
	NextSlot: number,
	Fee: number,
	Fame: number,
	Started: number,
	FullNoteAt: number,
	Conf: Configuration,
	Char: Model,
}

local runs: { [Player]: Run } = {}
local busy: { [Player]: boolean } = {} -- ragdolling / being teleported
local portalAt: { [Player]: number } = {}
local announced: { [Player]: boolean } = {} -- "WENT VIRAL" banner once per visit
local gateFee: { [Player]: number } = {} -- standing at the gate; the fee shown in the window
local sinceOffer: { [Player]: { Runs: number, At: number, Next: number } } = {}
local spots: { Spot } = {}
local rng = Random.new()

local origin = CFrame.new() -- start line centre on the island top; +Z forward
local root: Folder
local lootFolder: Folder
local stateFolder: Folder
local built = false

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function call(svcName: string, fnName: string, ...: any): (boolean, any, any)
	local s = Registry[svcName]
	if type(s) ~= "table" or type(s[fnName]) ~= "function" then
		return false, nil, nil
	end
	local ok, a, b = pcall(s[fnName], ...)
	if not ok then
		warn(string.format("[ViralRunService] %s.%s failed: %s", svcName, fnName, tostring(a)))
	end
	return ok, a, b
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	Remotes.Event("Notify"):FireClient(player, text, color, duration or 4)
end

local function send(player: Player, state: any)
	Remotes.Event("ViralRunState"):FireClient(player, state)
end

local function levelOf(player: Player): number
	local ok, lv = call("LevelService", "GetLevel", player)
	return if ok and type(lv) == "number" then lv else tonumber(player:GetAttribute("Level")) or 1
end

local function getData(player: Player): any
	local ok, data = call("DataService", "Get", player)
	return if ok and type(data) == "table" then data else nil
end

local function record(data: any): any
	if type(data.ViralRun) ~= "table" then
		data.ViralRun = {}
	end
	local r = data.ViralRun
	for _, k in { "Best", "Runs", "Caught", "Secured", "SpeedRuns" } do
		r[k] = math.max(0, math.floor(tonumber(r[k]) or 0))
	end
	if type(r.Pending) ~= "table" then
		r.Pending = {}
	end
	return r
end

local function parts(player: Player): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or hum.Health <= 0 or not hrp or not hrp:IsA("BasePart") then
		return nil, nil, nil
	end
	return char, hum, hrp
end

local function at(x: number, y: number, s: number): CFrame
	return origin * CFrame.new(x, y, s)
end

-- standing CFrame on the island, looking forward (+Z) along the track
local function standAt(x: number, s: number): CFrame
	return at(x, 4, s) * CFrame.Angles(0, math.pi, 0)
end

local function lobbyCF(): CFrame
	return standAt(rng:NextNumber(-10, 10), -34)
end

local function weighted(weights: { [string]: number }): string
	local keys, total = {}, 0
	for k, w in weights do
		table.insert(keys, k)
		total += w
	end
	table.sort(keys)
	local x = rng:NextNumber() * total
	for _, k in keys do
		x -= weights[k]
		if x <= 0 then
			return k
		end
	end
	return keys[#keys]
end

----------------------------------------------------------------------
-- Building
----------------------------------------------------------------------
local function P(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, props: { [string]: any }?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = material or Enum.Material.SmoothPlastic
	p.Color = color
	if props then
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	p.Size = size
	p.CFrame = cf
	if p.Material == Enum.Material.Neon then
		p.CastShadow = false
	end
	p.Parent = parent
	return p
end

local function ghost(extra: { [string]: any }?): { [string]: any }
	local o: { [string]: any } = { CanCollide = false, CanQuery = false, CanTouch = false }
	for k, v in extra or {} do
		o[k] = v
	end
	return o
end

local function label(part: BasePart, face: Enum.NormalId, text: string, color: Color3): TextLabel
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 14
	sg.LightInfluence = 0
	sg.MaxDistance = 400
	sg.Parent = part
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(0.94, 0.86)
	tl.Position = UDim2.fromScale(0.03, 0.07)
	tl.BackgroundTransparency = 1
	tl.Text = text
	tl.TextScaled = true
	tl.Font = Enum.Font.FredokaOne
	tl.TextColor3 = color
	tl.TextStrokeTransparency = 0.5
	tl.Parent = sg
	return tl
end

local function billboard(part: BasePart, text: string, color: Color3, size: Vector2, offsetY: number, maxDist: number): TextLabel
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.fromScale(size.X, size.Y)
	g.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	g.LightInfluence = 0
	g.MaxDistance = maxDist
	g.Parent = part
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = color
	t.Parent = g
	local st = Instance.new("UIStroke")
	st.Thickness = 3
	st.Parent = t
	return t
end

-- standing portal ring; cf = ground point, the front faces cf's -Z
local function portal(parent: Instance, name: string, cf: CFrame, color: Color3, text: string): Model
	local m = Instance.new("Model")
	m.Name = name
	local R, N = 6.5, 16
	local centre = cf * CFrame.new(0, R + 0.6, 0)
	P(m, "Base", Vector3.new(15, 0.8, 7), cf * CFrame.new(0, 0.4, 0), METAL, Enum.Material.Metal)
	P(m, "BaseGlow", Vector3.new(15.4, 0.3, 7.4), cf * CFrame.new(0, 0.3, 0), color, Enum.Material.Neon, ghost())
	for k = 0, N - 1 do
		local a = k / N * math.pi * 2
		P(m, "Ring", Vector3.new(1.3, math.pi * 2 * R / N + 0.4, 1.6), centre * CFrame.Angles(0, 0, a) * CFrame.new(R, 0, 0), if k % 2 == 0 then color else color:Lerp(WHITE, 0.45), Enum.Material.Neon, ghost())
	end
	local disc = P(m, "Disc", Vector3.new(0.4, R * 1.9, R * 1.9), centre * CFrame.Angles(0, math.pi / 2, 0), color, Enum.Material.ForceField, ghost({ Shape = Enum.PartType.Cylinder, Transparency = 0.1 }))
	P(m, "DiscCore", Vector3.new(0.2, R * 1.85, R * 1.85), centre * CFrame.Angles(0, math.pi / 2, 0), color:Lerp(DARK, 0.4), Enum.Material.Neon, ghost({ Shape = Enum.PartType.Cylinder, Transparency = 0.55 }))
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Rate = 18
	pe.Lifetime = NumberRange.new(0.6, 1.2)
	pe.Speed = NumberRange.new(2, 6)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new(0.7, 0)
	pe.Color = ColorSequence.new(color, WHITE)
	pe.Parent = disc
	billboard(disc, text, color:Lerp(WHITE, 0.25), Vector2.new(20, 4), R + 3.5, 350)
	m.PrimaryPart = disc
	m.Parent = parent
	return m
end

-- decorative giant phone beside the track, screen towards the track
local function phone(parent: Instance, side: number, s: number, color: Color3, text: string)
	local cf = at(side * (Plan.HalfWidth + 26), 0, s) * CFrame.Angles(0, side * math.rad(62), 0)
	P(parent, "PhoneBase", Vector3.new(18, 2, 8), cf * CFrame.new(0, 1, 0), METAL, Enum.Material.Metal, ghost())
	P(parent, "PhoneBody", Vector3.new(17, 32, 1.8), cf * CFrame.new(0, 18, 0), DARK, Enum.Material.Metal, ghost())
	local screen = P(parent, "PhoneScreen", Vector3.new(15.4, 29, 0.3), cf * CFrame.new(0, 18, -1), color:Lerp(DARK, 0.55), Enum.Material.Neon, ghost())
	label(screen, Enum.NormalId.Front, text, WHITE)
end

local function arch(parent: Instance, s: number, color: Color3, text: string, sub: string)
	local hw = Plan.HalfWidth
	for _, sx in { -1, 1 } do
		P(parent, "ArchPost", Vector3.new(3, 26, 3), at(sx * (hw + 2.5), 13, s), METAL, Enum.Material.Metal)
		P(parent, "ArchPostNeon", Vector3.new(0.5, 25, 0.5), at(sx * (hw + 0.8), 13, s - 1.6), color, Enum.Material.Neon, ghost())
	end
	local beam = P(parent, "ArchBeam", Vector3.new(hw * 2 + 8, 9, 2.5), at(0, 28, s), DARK, Enum.Material.Metal, ghost())
	P(parent, "ArchBeamNeon", Vector3.new(hw * 2 + 8.4, 0.6, 2.9), at(0, 23.4, s), color, Enum.Material.Neon, ghost())
	P(parent, "ArchBeamNeon", Vector3.new(hw * 2 + 8.4, 0.6, 2.9), at(0, 32.6, s), color, Enum.Material.Neon, ghost())
	label(beam, Enum.NormalId.Front, text .. "\n" .. sub, color:Lerp(WHITE, 0.35))
end

local PHONE_TEXT = {
	"CRINGE\n👎 12K", "SKIP AD ▶", "WHO ASKED?", "👁️ 1.2M VIEWS", "FAKE!!!", "#DRAMA", "RATIO\n💬 99+", "L TAKE",
	"DISLIKED", "CLIP IT!", "YOU WON'T BELIEVE\nSTAGE 10", "TRENDING #1", "NPC BEHAVIOR", "BRO THINKS\nHE'S FAST", "GO TOUCH\nGRASS", "+1 FAME",
}

local function buildStage(i: number)
	local st = V.Stages[i]
	local f = Instance.new("Folder")
	f.Name = "Stage" .. i
	f.Parent = root
	local s0 = Plan.StageStart(i)
	local hw, L, SL = Plan.HalfWidth, Plan.StageLen, Plan.SafeLen
	local mid = s0 + L / 2
	local col = st.Color

	-- floor, edge glow, chevrons
	P(f, "Floor", Vector3.new(hw * 2, 0.5, L), at(0, 0.15, mid), col:Lerp(DARK, 0.78), Enum.Material.SmoothPlastic)
	for _, sx in { -1, 1 } do
		P(f, "FloorEdge", Vector3.new(0.8, 0.1, L), at(sx * (hw - 1.2), 0.45, mid), col, Enum.Material.Neon, ghost())
	end
	for k = 0, 3 do
		for _, sx in { -1, 1 } do
			P(f, "Chevron", Vector3.new(14, 0.08, 2), at(sx * 4.6, 0.44, s0 + 16 + k * 90) * CFrame.Angles(0, sx * math.rad(35), 0), col:Lerp(WHITE, 0.2), Enum.Material.Neon, ghost({ Transparency = 0.35 }))
		end
	end

	-- side walls: a low visible barrier and a tall invisible one over stage + safe zone
	local full = L + SL
	for _, sx in { -1, 1 } do
		P(f, "SideWall", Vector3.new(1.4, 5, full), at(sx * (hw + 0.7), 2.5, s0 + full / 2), METAL, Enum.Material.Metal)
		P(f, "SideWallNeon", Vector3.new(1.6, 0.5, L), at(sx * (hw + 0.7), 5.2, mid), col, Enum.Material.Neon, ghost())
		P(f, "SideWallNeon", Vector3.new(1.6, 0.5, SL), at(sx * (hw + 0.7), 5.2, s0 + L + SL / 2), GREEN, Enum.Material.Neon, ghost())
		P(f, "SideBlock", Vector3.new(1.4, 60, full), at(sx * (hw + 0.7), 30, s0 + full / 2), WHITE, nil, { Transparency = 1, CanQuery = false, CastShadow = false })
		for k = 0, 2 do
			phone(f, sx, s0 + 40 + k * 125, col, PHONE_TEXT[(i * 5 + k * 3 + (if sx > 0 then 7 else 2)) % #PHONE_TEXT + 1])
			local p = at(sx * (hw + 62), 8 + (k % 3) * 11, s0 + 90 + k * 110)
			P(f, "FloatCube", Vector3.new(12, 12, 12), p * CFrame.Angles(k, k * 2 + i, 0.6), if k % 2 == 1 then WHITE else col, Enum.Material.Neon, ghost({ Transparency = 0.35 }))
		end
	end
	arch(f, s0 + 1, col, string.format("STAGE %d · %s", i, string.upper(st.Name)), if st.Level > 1 then "FAME LEVEL " .. st.Level else "RUN FROM THE HATERS!")

	-- obstacles
	for _, b in Plan.Boxes[i] do
		local cf = at(b.X, 0.4 + b.H / 2, b.S)
		local size = Vector3.new(b.W, b.H, b.L)
		if b.Kind == "Hurdle" then
			P(f, "Hurdle", size, cf, col:Lerp(WHITE, 0.6), Enum.Material.SmoothPlastic)
			P(f, "HurdleNeon", Vector3.new(b.W, 0.4, b.L + 0.2), cf * CFrame.new(0, b.H / 2, 0), col, Enum.Material.Neon, ghost())
		elseif b.Kind == "Stone" then
			P(f, "Platform", size, cf, WHITE:Lerp(col, 0.25), Enum.Material.SmoothPlastic)
			P(f, "PlatformNeon", Vector3.new(b.W + 0.4, 0.4, b.L + 0.4), cf * CFrame.new(0, -b.H / 2 + 0.3, 0), col, Enum.Material.Neon, ghost())
		else
			P(f, b.Kind, size, cf, METAL:Lerp(WHITE, 0.12), Enum.Material.Metal)
			P(f, b.Kind .. "Neon", Vector3.new(b.W + 0.2, 0.5, b.L + 0.2), cf * CFrame.new(0, b.H / 2 - 1, 0), col, Enum.Material.Neon, ghost())
		end
	end
	-- hammers, balls, spinning bars, crushers, lasers and doors are drawn by ViralRun.client
	for _, z in Plan.Zaps[i] do
		local pool = P(f, "GlitchPool", Vector3.new(z.W, 0.14, z.L), at(z.X, 0.45, z.S), Color3.fromRGB(255, 0, 140), Enum.Material.Neon, ghost({ Transparency = 0.15 }))
		label(pool, Enum.NormalId.Top, "404   404   404   404", Color3.fromRGB(90, 0, 60))
	end
	for _, b in Plan.Belts[i] do
		local v = b.V or Vector3.zero
		local good = v.Z > 0
		local beltCol = if good then GREEN else Color3.fromRGB(255, 120, 60)
		local belt = P(f, "Belt", Vector3.new(b.W, 0.3, b.L), at(b.X, 0.4, b.S), DARK:Lerp(beltCol, 0.18), Enum.Material.DiamondPlate)
		belt.AssemblyLinearVelocity = origin:VectorToWorldSpace(v)
		belt:SetAttribute("Velocity", belt.AssemblyLinearVelocity) -- the client sets it again: it simulates its own runner
		CollectionService:AddTag(belt, "ViralBelt")
		local dir = CFrame.lookAt(Vector3.zero, v)
		for k = -1, 1 do
			for _, sx in { -1, 1 } do
				P(f, "BeltArrow", Vector3.new(8, 0.08, 1.4), at(b.X, 0.6, b.S) * CFrame.new(v.Unit * k * 11) * dir * CFrame.new(sx * 2.7, 0, 0) * CFrame.Angles(0, -sx * math.rad(35), 0), beltCol, Enum.Material.Neon, ghost())
			end
		end
	end
	for _, m in Plan.Mud[i] do
		P(f, "Mud", Vector3.new(m.W, 0.12, m.L), at(m.X, 0.44, m.S), Color3.fromRGB(110, 200, 60), Enum.Material.Glass, ghost({ Transparency = 0.1 }))
	end
	for _, b in Plan.Boost[i] do
		P(f, "Boost", Vector3.new(b.W, 0.14, b.L), at(b.X, 0.46, b.S), GOLD, Enum.Material.Neon, ghost())
		for _, sx in { -1, 1 } do
			P(f, "BoostArrow", Vector3.new(5, 0.1, 1.2), at(b.X + sx * 1.7, 0.56, b.S) * CFrame.Angles(0, sx * math.rad(40), 0), DARK, Enum.Material.SmoothPlastic, ghost())
		end
	end

	-- safe zone
	local z0 = s0 + L
	local zm = z0 + SL / 2
	P(f, "SafeFloor", Vector3.new(hw * 2, 0.5, SL), at(0, 0.17, zm), Color3.fromRGB(24, 90, 58), Enum.Material.SmoothPlastic)
	P(f, "SafeLine", Vector3.new(hw * 2, 0.12, 1.4), at(0, 0.47, z0 + 0.7), GREEN, Enum.Material.Neon, ghost())
	P(f, "SafeField", Vector3.new(hw * 2, 16, 0.4), at(0, 8, z0), GREEN, Enum.Material.ForceField, ghost({ Transparency = 0.55 }))
	local sign = P(f, "SafeSign", Vector3.new(40, 6, 0.8), at(0, 18, z0), DARK, Enum.Material.Metal, ghost())
	label(sign, Enum.NormalId.Front, "✅ SAFE ZONE", GREEN)
	portal(f, "ExitPortal", at(Plan.ExitX, 0.4, zm + 2), GREEN, "🚪 EXIT\nKEEP YOUR LOOT")
	if i < Plan.Count then
		local nx = V.Stages[i + 1]
		local board = P(f, "NextBoard", Vector3.new(26, 13, 0.8), at(23, 9, zm + 14), DARK, Enum.Material.Metal)
		P(f, "NextBoardLeg", Vector3.new(1.4, 3, 1.4), at(23, 1.5, zm + 14), METAL, Enum.Material.Metal)
		label(board, Enum.NormalId.Front, string.format("NEXT: %s\n%s\nBETTER LOOT ➜ FAME LEVEL %d", string.upper(nx.Name), nx.Tip, nx.Level), nx.Color)
		if nx.Level > 1 then
			-- open on the server; ViralRun.client makes it solid for players below the level
			local door = P(f, "StageDoor", Vector3.new(hw * 2, 24, 0.8), at(0, 12, Plan.StageStart(i + 1) - 1), nx.Color, Enum.Material.ForceField, ghost({ Transparency = 0.3 }))
			door:SetAttribute("MinLevel", nx.Level)
			CollectionService:AddTag(door, "ViralDoor")
		end
	else
		-- finale: a golden stage behind the last safe zone
		P(f, "EndWall", Vector3.new(hw * 2 + 3, 60, 1.4), at(0, 30, z0 + SL + 0.7), WHITE, nil, { Transparency = 1, CanQuery = false })
		P(f, "Finale", Vector3.new(66, 3, 34), at(0, 1.5, z0 + SL + 22), GOLD, Enum.Material.Foil, ghost())
		P(f, "FinaleTop", Vector3.new(48, 3, 24), at(0, 4.5, z0 + SL + 22), Color3.fromRGB(255, 240, 180), Enum.Material.Foil, ghost())
		local big = P(f, "FinaleBoard", Vector3.new(76, 22, 1.2), at(0, 40, z0 + SL + 34), DARK, Enum.Material.Metal, ghost())
		label(big, Enum.NormalId.Front, "🏆 YOU WENT VIRAL! 🏆", GOLD)
	end

	for _, sp in Plan.Loot[i] do
		P(f, "LootPad", Vector3.new(0.3, 9, 9), at(sp.X, 0.5, sp.S) * CFrame.Angles(0, 0, math.pi / 2), GOLD, Enum.Material.Neon, ghost({ Shape = Enum.PartType.Cylinder, Transparency = 0.4 }))
		table.insert(spots, { Stage = i, X = sp.X, S = sp.S, Kind = sp.Kind, RespawnAt = 0 })
	end
end

local function buildLobby()
	local f = Instance.new("Folder")
	f.Name = "Lobby"
	f.Parent = root
	local hw = Plan.HalfWidth
	local fenceW = Plan.IslandHalfWidth - hw - 4
	local fenceX = hw + 1.4 + fenceW / 2
	P(f, "Plaza", Vector3.new(230, 0.5, 74), at(0, 0.1, -38), Color3.fromRGB(58, 46, 92), Enum.Material.Slate)
	for _, sx in { -1, 1 } do
		P(f, "PlazaEdge", Vector3.new(0.8, 0.12, 74), at(sx * 114, 0.4, -38), PINK, Enum.Material.Neon, ghost())
		-- parking on both sides of the arrival road
		P(f, "Parking", Vector3.new(74, 0.4, 56), at(sx * 62, 0.08, -118), Color3.fromRGB(46, 46, 60), Enum.Material.Asphalt)
		for k = -2, 2 do
			P(f, "ParkingLine", Vector3.new(0.6, 0.08, 22), at(sx * 62 + k * 14, 0.33, -118), WHITE, Enum.Material.Neon, ghost({ Transparency = 0.4 }))
		end
		local pk = P(f, "ParkingSign", Vector3.new(14, 6, 0.6), at(sx * 62, 9, -92) , DARK, Enum.Material.Metal, ghost())
		label(pk, Enum.NormalId.Front, "🚗 PARK HERE", CYAN)
		P(f, "ParkingSignLeg", Vector3.new(0.8, 6, 0.8), at(sx * 62, 3, -92), METAL, Enum.Material.Metal)
		-- fence from the track to the island edge: nobody walks around the start
		P(f, "SideFence", Vector3.new(fenceW, 6, 1.6), at(sx * fenceX, 3, 0), METAL, Enum.Material.Metal)
		P(f, "SideFenceNeon", Vector3.new(fenceW, 0.5, 1.8), at(sx * fenceX, 6.2, 0), PINK, Enum.Material.Neon, ghost())
		P(f, "SideFenceBlock", Vector3.new(fenceW, 60, 1.6), at(sx * fenceX, 30, 0), WHITE, nil, { Transparency = 1, CanQuery = false })
	end
	-- the paid gate: solid for everybody, a paid run starts with a teleport to the other side
	P(f, "StartGate", Vector3.new(hw * 2, 60, 2), at(0, 30, 0), WHITE, nil, { Transparency = 1, CanQuery = false })
	P(f, "StartGateField", Vector3.new(hw * 2, 14, 0.4), at(0, 7, 0), PINK, Enum.Material.ForceField, ghost({ Transparency = 0.4 }))
	for _, x in { -26, 0, 26 } do
		P(f, "TicketPad", Vector3.new(0.3, 13, 13), at(x, 0.5, -9) * CFrame.Angles(0, 0, math.pi / 2), GREEN, Enum.Material.Neon, ghost({ Shape = Enum.PartType.Cylinder, Transparency = 0.35 }))
		local s1 = P(f, "TicketSign", Vector3.new(18, 5, 0.6), at(x, 10, -1), DARK, Enum.Material.Metal, ghost())
		label(s1, Enum.NormalId.Front, "🎟️ PLAY HERE", GREEN)
	end
	P(f, "StartLine", Vector3.new(hw * 2, 0.12, 2), at(0, 0.45, 0), WHITE, Enum.Material.Neon, ghost())

	local board = P(f, "RulesBoard", Vector3.new(30, 18, 1), at(68, 12, -20) * CFrame.Angles(0, math.rad(-25), 0), DARK, Enum.Material.Metal)
	P(f, "RulesLeg", Vector3.new(1.4, 4, 1.4), at(68, 2, -20), METAL, Enum.Material.Metal)
	label(board, Enum.NormalId.Front, "HOW TO GO VIRAL\n1. PAY the entry fee and RUN!\n2. GRAB crates & influencers\n3. SAFE ZONE: EXIT or risk the next stage\n4. EXIT sends all loot to your base\nMORE FAME = MORE SPEED", WHITE)

	portal(f, "HubPortal", at(-52, 0.35, -36) * CFrame.Angles(0, math.rad(-90), 0), CYAN, "🌀 BACK TO\nCRATE MARKET")
end

local hubPortalPos = Vector3.zero

local function buildAll(): boolean
	local ok, zones = call("MapService", "GetZones")
	local map = workspace:FindFirstChild("Map")
	if not ok or type(zones) ~= "table" or not map then
		return false
	end
	local zone: any = nil
	for _, z in zones do
		if z.Id == "viral" then
			zone = z
		end
	end
	if not zone then
		warn("[ViralRunService] no 'viral' island in MapService")
		return false
	end
	origin = CFrame.new(zone.Center + Vector3.new(0, 0, -zone.HalfZ + Plan.LobbyDepth))
	stateFolder:SetAttribute("Origin", origin)

	root = Instance.new("Folder")
	root.Name = "ViralRun"
	lootFolder = Instance.new("Folder")
	lootFolder.Name = "Loot"
	lootFolder.Parent = root
	buildLobby()
	for i = 1, Plan.Count do
		buildStage(i)
	end
	-- hub portal beside the spawn, facing it
	local hp = V.HubPortal
	hubPortalPos = hp
	portal(root, "ViralPortal", CFrame.lookAt(hp, Vector3.new(0, hp.Y, 44)), PINK, "🔥 VIRAL RUN\nOUTRUN THE HATERS")
	root.Parent = map
	return true
end

----------------------------------------------------------------------
-- Loot
----------------------------------------------------------------------
local byRarity: { [string]: { any } } = {}
local crateValue: { [string]: number } = {}

-- Loot is compared by status ($/s): an influencer's income, or the average income a crate rolls.
local function averageCrateIncome(crate: any): number
	local boost = crate.MutationBoost or 1
	local wSum, mSum = 0, 0
	for _, m in Config.Mutations do
		local w = if m.Name == "Normal" then (if crate.NoNormalMutation then 0 else m.Weight) else m.Weight * boost
		wSum += w
		mSum += w * m.Mult
	end
	local oSum, iSum = 0, 0
	for rarity, odds in crate.Odds do
		local pool = Config.CratePool(crate.Id, rarity)
		local sum = 0
		for _, inf in pool do
			sum += inf.Income
		end
		oSum += odds
		iSum += odds * sum / math.max(1, #pool)
	end
	return iSum / math.max(1e-6, oSum) * mSum / math.max(1e-6, wSum)
end

local function rollLoot(spot: Spot): Loot
	local st = V.Stages[spot.Stage]
	if spot.Kind == "Crate" then
		local id = weighted(st.Crates)
		local crate = Config.Crates[id]
		return { Kind = "Crate", Id = id, Name = crate.Name, Color = CrateModels.AccentColor(id), Value = crateValue[id] or 0 }
	end
	local pool = byRarity[weighted(st.Rarities)]
	local inf = pool[rng:NextInteger(1, #pool)]
	local weights = {}
	for _, m in Config.Mutations do
		weights[m.Name] = m.Weight
	end
	local mut = weighted(weights)
	local mult = 1
	for _, m in Config.Mutations do
		if m.Name == mut then
			mult = m.Mult
		end
	end
	return {
		Kind = "Influencer", Id = inf.Id, Mutation = mut, Rarity = inf.Rarity,
		Name = if mut == "Normal" then inf.Name else mut .. " " .. inf.Name,
		Color = Config.Rarities[inf.Rarity].Color,
		Value = inf.Income * mult,
	}
end

local function buildInfluencer(loot: Loot): Model?
	local ok, model = call("InfluencerService", "BuildInfluencerModel", loot.Id, loot.Mutation, { includeSet = false })
	return if ok and typeof(model) == "Instance" and model:IsA("Model") then model else nil
end

-- anchored, ghosted model of an item: stands on the track, or is the template of a companion
local function lootModel(loot: Loot, crateSize: number): Model?
	local model: Model? = if loot.Kind == "Crate" then CrateModels.Build(loot.Id, crateSize) else buildInfluencer(loot)
	if not model then
		return nil
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		elseif d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
	return model
end

local function clearSpot(spot: Spot)
	if spot.Model then
		spot.Model:Destroy()
	end
	spot.Model = nil
	spot.Loot = nil
	spot.RespawnAt = os.clock() + (if spot.Stage == Plan.Count then V.LootRespawnLast else V.LootRespawn)
end

local function fillSpot(spot: Spot)
	local loot = rollLoot(spot)
	local model: Model? = lootModel(loot, 4.5)
	if not model then
		spot.RespawnAt = os.clock() + 10
		return
	end
	model.Name = "ViralLoot"
	model:PivotTo(at(spot.X, 0.7, spot.S))
	local tag = P(model, "Tag", Vector3.new(0.2, 0.2, 0.2), at(spot.X, 6, spot.S), loot.Color, nil, ghost({ Transparency = 1 }))
	if loot.Kind == "Crate" then
		billboard(tag, "📦 " .. loot.Name, loot.Color:Lerp(WHITE, 0.25), Vector2.new(12, 2.2), 1.5, 220)
	end
	model.Parent = lootFolder
	spot.Loot = loot
	spot.Model = model
end

local function lootStep()
	local now = os.clock()
	for _, spot in spots do
		if not spot.Loot and now >= spot.RespawnAt then
			fillSpot(spot)
		end
	end
end

----------------------------------------------------------------------
-- Teleport + ragdoll
----------------------------------------------------------------------
-- keeps the player out of the referee loop while the target area streams in
local function teleport(player: Player, cf: CFrame, done: (() -> ())?)
	busy[player] = true
	portalAt[player] = os.clock() + PORTAL_COOLDOWN
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(cf.Position, 2)
		end)
		local char, hum, hrp = parts(player)
		if char and hum and hrp then
			char:PivotTo(cf)
			hrp.AssemblyLinearVelocity = Vector3.zero
		end
		task.wait(0.3) -- let the client's own position report catch up
		busy[player] = nil
		if done and player.Parent == Players then
			done()
		end
	end)
end

-- limp body: ball sockets instead of motors. Neck and root joints stay (head loss would kill).
local function ragdoll(char: Model, hum: Humanoid): () -> ()
	local made: { Instance } = {}
	local off: { any } = {}
	local function socket(a0: Attachment, a1: Attachment, p0: BasePart, p1: BasePart)
		local b = Instance.new("BallSocketConstraint")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.LimitsEnabled = true
		b.UpperAngle = 70
		b.TwistLimitsEnabled = true
		b.TwistLowerAngle = -40
		b.TwistUpperAngle = 40
		b.Parent = p0
		local n = Instance.new("NoCollisionConstraint")
		n.Part0 = p0
		n.Part1 = p1
		n.Parent = p0
		table.insert(made, b)
		table.insert(made, n)
	end
	for _, d in char:GetDescendants() do
		if d:IsA("Motor6D") then
			local p0, p1 = d.Part0, d.Part1
			if p0 and p1 and p0.Name ~= "HumanoidRootPart" and d.Name ~= "Neck" and p1.Parent == char then
				local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
				a0.CFrame, a1.CFrame = d.C0, d.C1
				a0.Parent, a1.Parent = p0, p1
				table.insert(made, a0)
				table.insert(made, a1)
				socket(a0, a1, p0, p1)
				d.Enabled = false
				table.insert(off, d)
			end
		elseif d.ClassName == "AnimationConstraint" then -- newer avatars: joints without Motor6D
			local c = d :: any
			local a0, a1 = c.Attachment0, c.Attachment1
			local p0 = a0 and a0.Parent
			local p1 = a1 and a1.Parent
			if p0 and p1 and p0.Name ~= "HumanoidRootPart" and p1.Name ~= "HumanoidRootPart" and d.Name ~= "Neck" then
				if not p1:FindFirstChildOfClass("BallSocketConstraint") then
					socket(a0, a1, p0, p1)
				end
				c.Enabled = false
				table.insert(off, c)
			end
		end
	end
	hum.PlatformStand = true
	return function()
		for _, j in off do
			if j.Parent then
				j.Enabled = true
			end
		end
		for _, m in made do
			m:Destroy()
		end
		if hum.Parent then
			hum.PlatformStand = false
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
end

----------------------------------------------------------------------
-- Runs
----------------------------------------------------------------------
local function normalSpeed(player: Player): (number, number)
	local ok, walk = call("PlotService", "GetSpeedBonus", player)
	local bonus = if ok and type(walk) == "number" then walk else 0
	return Config.Game.NormalWalkSpeed + bonus, bonus
end

-- closes the run bookkeeping (no teleport); returns the items collected so far
local function closeRun(player: Player): { Item }
	local run = runs[player]
	if not run then
		return {}
	end
	runs[player] = nil
	run.Conf:Destroy()
	if run.Char.Parent then
		run.Char:SetAttribute("InViralRun", nil)
	end
	player:SetAttribute("InViralRun", nil)
	player:SetAttribute("ViralRunSpeed", nil)
	local _, hum = parts(player)
	if hum then
		hum.WalkSpeed = (normalSpeed(player))
	end
	local o = sinceOffer[player]
	if o then
		o.Runs += 1
	end
	return run.Items
end

local function cancelRun(player: Player, why: string?)
	closeRun(player)
	send(player, { Kind = "Cancel" })
	if why then
		notify(player, why, RED)
	end
end

local function canStart(player: Player): string?
	if player:GetAttribute("CarryingInfluencer") ~= nil then
		return "Drop off the stolen influencer first!"
	end
	local ok, holding = call("CrateService", "IsCarryingOnFoot", player)
	if ok and holding == true then
		return "Deliver the crate in your hands first!"
	end
	if not getData(player) then
		return "Your data is still loading..."
	end
	return nil
end

local function enterStage(player: Player, run: Run, i: number)
	run.Stage = i
	run.T0 = workspace:GetServerTimeNow()
	run.Conf:SetAttribute("Stage", i)
	run.Conf:SetAttribute("T0", run.T0)
	run.Wave = Plan.WaveSpeed(i, run.Speed)
	run.Conf:SetAttribute("Wave", run.Wave)
	send(player, { Kind = if i == 1 then "Start" else "Stage", Stage = i, Slots = run.Slots })
end

local function startRun(player: Player, char: Model, hum: Humanoid, x: number, s: number, fee: number)
	local normal, bonus = normalSpeed(player)
	local speed = math.max(normal, Plan.RunSpeed(levelOf(player), bonus, tonumber(player:GetAttribute("Rebirths"))))
	local slots = V.Slots
	local data = getData(player)
	if data then
		local r = record(data)
		r.Runs += 1
		if r.SpeedRuns > 0 then
			r.SpeedRuns -= 1
			speed *= 1 + V.BoostSpeed
		end
	end
	local okVip, vip = call("MonetizationService", "HasPass", player, "VIP")
	if okVip and vip == true then
		slots += V.VipSlots
	end
	local conf = Instance.new("Configuration")
	conf.Name = tostring(player.UserId)
	conf:SetAttribute("UserId", player.UserId)
	local run: Run = {
		Stage = 1, Cleared = 0, T0 = 0, Wave = 0, LastS = s, LastX = x, Budget = 60, Speed = speed, LockNoteAt = 0, Conf = conf, Char = char,
		Items = {}, Slots = slots, NextSlot = 1, Fee = fee, Fame = 0, Started = os.clock(), FullNoteAt = 0,
	}
	runs[player] = run
	player:SetAttribute("ViralRunNormal", normal)
	player:SetAttribute("ViralRunSpeed", speed)
	player:SetAttribute("InViralRun", true)
	char:SetAttribute("InViralRun", true)
	hum.WalkSpeed = speed
	enterStage(player, run, 1)
	conf.Parent = stateFolder
end

local function onSafe(player: Player, run: Run, i: number)
	run.Cleared = i
	local fame = V.FamePerStage * i
	local first = false
	local data = getData(player)
	if data then
		local r = record(data)
		if i > r.Best then
			first = true
			r.Best = i
			player:SetAttribute("ViralBest", i)
			fame += V.FirstClearFame * i
		end
	end
	if i == Plan.Count then
		fame += V.FinishFame
		if not announced[player] then
			announced[player] = true
			Remotes.Event("Announce"):FireAllClients(string.format("🔥 %s WENT VIRAL! All %d Viral Run stages cleared!", player.DisplayName, Plan.Count), GOLD)
		end
	end
	run.Fame += fame
	call("LevelService", "AddXP", player, fame, "viralrun")
	local nx = V.Stages[i + 1]
	send(player, {
		Kind = "Safe", Stage = i, Fame = fame, First = first, HasLoot = #run.Items > 0,
		NextLevel = nx and nx.Level, Finished = i == Plan.Count,
	})
end

local function caught(player: Player, run: Run, char: Model, hum: Humanoid, hrp: BasePart)
	local stage = run.Stage
	local lost = closeRun(player)
	local data = getData(player)
	if data then
		record(data).Caught += 1
	end
	busy[player] = true
	char:SetAttribute("Knocked", true) -- other systems (aura farm, domains) treat it as knocked down
	Sounds.PlayAt("HeavyHit", hrp.Position)
	Sounds.PlayAt("Oof", hrp.Position)
	local okRag, stand = pcall(ragdoll, char, hum)
	if not okRag then
		warn("[ViralRunService] ragdoll: " .. tostring(stand))
	end
	-- the client owns its character's physics, so it applies the fling itself
	send(player, { Kind = "Caught", Stage = stage, Lost = #lost })
	task.delay(V.RagdollSeconds, function()
		if okRag then
			(stand :: any)()
		end
		if char.Parent then
			char:SetAttribute("Knocked", nil)
		end
		if player.Parent == Players and player.Character == char and hum.Health > 0 then
			teleport(player, lobbyCF())
		else
			busy[player] = nil
		end
	end)
end

-- crates that wait for free space in the base; called after a run and every few seconds
local function flushPending(player: Player, data: any): number
	local queue = record(data).Pending
	if #queue == 0 then
		return 0
	end
	local ok, free = call("CrateService", "FreeBaseSpace", player)
	local n = math.min(#queue, if ok and type(free) == "number" then free else 0)
	if n > 0 then
		local batch = {}
		for k = 1, n do
			batch[k] = { CrateId = queue[k] }
		end
		local okD, done = call("CrateService", "DeliverToBase", player, batch)
		for _ = 1, if okD and type(done) == "number" then done else 0 do
			table.remove(queue, 1)
		end
	end
	return #queue
end

local function sellable(player: Player, key: string): boolean
	local product = Config.Products[key]
	if product and product.PaidRandom and player:GetAttribute("PaidRandomOff") then
		return false
	end
	return product ~= nil and (product.Id > 0 or RunService:IsStudio())
end

-- the next product to advertise, if it is time for an offer (nil most of the time)
local function takeOffer(player: Player): string?
	local o = sinceOffer[player]
	local now = os.clock()
	local list = V.Offer.Products
	if not o or o.Runs < V.Offer.EveryRuns or now - o.At < V.Offer.MinSeconds then
		return nil
	end
	local data = getData(player)
	for k = 0, #list - 1 do
		local at = (o.Next + k - 1) % #list + 1
		local key = list[at]
		local boost = Config.Products[key] and Config.Products[key].Boost
		if sellable(player, key) and not (boost and data and record(data)[boost .. "Runs"] > 0) then
			o.Runs, o.At, o.Next = 0, now, at % #list + 1
			return key
		end
	end
	return nil
end

local function exitRun(player: Player, run: Run)
	local items = closeRun(player)
	local data = getData(player)
	local waiting = 0
	local list = {}
	for _, item in items do
		local loot = item.Loot
		table.insert(list, { Slot = item.Slot, Kind = loot.Kind, Name = loot.Name, Rarity = loot.Rarity, Color = loot.Color })
		if data then
			local r = record(data)
			r.Secured += 1
			if loot.Kind == "Crate" then
				if #r.Pending < PENDING_MAX then
					table.insert(r.Pending, loot.Id)
				end
			else
				call("InfluencerService", "AddInfluencer", player, loot.Id, loot.Mutation, { Quiet = true })
			end
		end
	end
	if data then
		waiting = flushPending(player, data)
	end
	call("DataService", "QueuePush", player)
	send(player, {
		Kind = "Secured", Items = list, Stage = run.Cleared, Fame = run.Fame, Fee = run.Fee,
		Seconds = os.clock() - run.Started, Waiting = waiting, Offer = takeOffer(player),
	})
	teleport(player, lobbyCF())
end

local function tryLoot(player: Player, run: Run, x: number, s: number)
	for _, spot in spots do
		local loot = spot.Loot
		if loot and spot.Stage == run.Stage and (Vector2.new(x, s) - Vector2.new(spot.X, spot.S)).Magnitude <= PICK_RADIUS then
			local swapped: string? = nil
			if #run.Items >= run.Slots then
				local worst = 1
				for k, item in run.Items do
					if item.Loot.Value < run.Items[worst].Loot.Value then
						worst = k
					end
				end
				if run.Items[worst].Loot.Value >= loot.Value then
					if os.clock() >= run.FullNoteAt then
						run.FullNoteAt = os.clock() + 4
						notify(player, "Slots full! Everything you have is better.", loot.Color, 2)
					end
					return
				end
				local old = table.remove(run.Items, worst) :: Item
				swapped = old.Loot.Name
				if old.Model then
					old.Model:Destroy()
				end
			end
			clearSpot(spot)
			local slot = run.NextSlot
			run.NextSlot += 1
			local model = lootModel(loot, 3.4)
			if model then
				model.Name = "Item" .. slot
				model:SetAttribute("Slot", slot)
				model.Parent = run.Conf
			end
			table.insert(run.Items, { Slot = slot, Loot = loot, Model = model })
			Sounds.PlayAt("CratePickup", at(spot.X, 3, spot.S).Position)
			send(player, { Kind = "Loot", Name = loot.Name, Color = loot.Color, Count = #run.Items, Slots = run.Slots, Swapped = swapped })
			return
		end
	end
end

----------------------------------------------------------------------
-- The paid gate
----------------------------------------------------------------------
local function entryFee(player: Player): number
	local ok, ips = call("InfluencerService", "GetIncomePerSecond", player)
	local income = if ok and type(ips) == "number" and ips == ips then ips else 0
	local fee = math.min(math.max(V.FeePerLevel * levelOf(player), V.FeeIncomeSeconds * income), V.FeeMax)
	local unit = 10 ^ math.max(0, math.floor(math.log10(math.max(1, fee))) - 1) -- two significant digits
	return math.floor(fee / unit + 0.5) * unit
end

local function openGate(player: Player)
	local fee = entryFee(player)
	gateFee[player] = fee
	local data = getData(player)
	local r = data and record(data)
	send(player, {
		Kind = "Gate", Fee = fee, Cash = data and data.Cash, Why = canStart(player), Best = r and r.Best or 0,
		SpeedRuns = r and r.SpeedRuns or 0, Offer = takeOffer(player),
	})
end

local function onEnter(player: Player)
	local fee = gateFee[player]
	local char, hum = parts(player)
	if not fee or busy[player] or runs[player] or not char or not hum then
		return
	end
	local why = canStart(player)
	if why then
		notify(player, why, RED)
		return
	end
	-- the loot is random, so Roblox rules for paid random items apply (PaidPolicyService)
	local policy = Registry.PaidPolicyService
	if policy and fee > 0 then
		local allowed, no = policy.CanSpendOnRandom(player)
		if not allowed then
			notify(player, no, RED)
			return
		end
	end
	local ok, paid = call("DataService", "SpendCash", player, fee)
	if not ok or paid ~= true then
		notify(player, "You need $" .. Config.FormatNumber(fee) .. " to enter!", RED)
		return
	end
	gateFee[player] = nil
	send(player, { Kind = "GateClose" })
	local x = rng:NextNumber(-8, 8)
	teleport(player, standAt(x, 5), function()
		local c, h = parts(player)
		if c and h then
			startRun(player, c, h, x, 5, fee)
		else
			call("DataService", "AddCash", player, fee) -- died during the teleport: no run, no fee
		end
	end)
end

----------------------------------------------------------------------
-- Referee loop
----------------------------------------------------------------------
local function near(a: Vector3, b: Vector3, r: number): boolean
	return math.abs(a.Y - b.Y) < 10 and Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude <= r
end

local function unseat(hum: Humanoid)
	local seat = hum.SeatPart
	local weld = seat and seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	hum.Sit = false
end

local function stepRun(player: Player, run: Run, char: Model, hum: Humanoid, hrp: BasePart, x: number, s: number, inside: boolean, dt: number)
	if run.Char ~= char or not inside then
		cancelRun(player)
		if run.Char == char and s > 0 then
			teleport(player, lobbyCF())
		end
		return
	end
	-- speed budget: forward progress can't outrun WalkSpeed * boost (lag bursts are allowed for)
	run.Budget = math.min(110, run.Budget + run.Speed * V.BoostMult * 1.15 * dt)
	local gain = s - run.LastS
	if gain > 0 then
		if gain > run.Budget then
			char:PivotTo(standAt(run.LastX, run.LastS))
			return
		end
		run.Budget -= gain
	end
	run.LastS, run.LastX = s, x

	local i, safe = Plan.Locate(s)
	if i > run.Stage then
		if run.Cleared < run.Stage then
			onSafe(player, run, run.Stage) -- crossed the whole safe zone between two ticks
		end
		local need = V.Stages[i].Level
		if not Config.PlayerFameUnlocked(player, need) then
			char:PivotTo(standAt(0, Plan.StageStart(i) - Plan.SafeLen / 2))
			run.LastS = Plan.StageStart(i) - Plan.SafeLen / 2
			if os.clock() >= run.LockNoteAt then
				run.LockNoteAt = os.clock() + 3
				notify(player, string.format("🔒 Stage %d needs Fame level %d!", i, need), RED)
			end
			return
		end
		enterStage(player, run, i)
	end
	if safe and i == run.Stage and run.Cleared < i then
		onSafe(player, run, i)
	end

	local wave = Plan.WaveAt(run.Stage, run.T0, workspace:GetServerTimeNow(), run.Wave)
	if wave and s < wave - CATCH_MARGIN then
		caught(player, run, char, hum, hrp)
		return
	end
	if safe then
		if near(hrp.Position, at(Plan.ExitX, 4, Plan.StageStart(i) + Plan.StageLen + Plan.SafeLen / 2 + 2).Position, PORTAL_RADIUS) then
			exitRun(player, run)
		end
	else
		tryLoot(player, run, x, s)
	end
end

local function step(player: Player, dt: number)
	local char, hum, hrp = parts(player)
	if not char or not hum or not hrp then
		if runs[player] then
			cancelRun(player)
		end
		return
	end

	if busy[player] then
		return
	end

	local rel = origin:PointToObjectSpace(hrp.Position)
	local x, y, s = rel.X, rel.Y, rel.Z
	local inside = math.abs(x) <= Plan.HalfWidth + 1.5 and s >= 0 and s <= Plan.Length + 2 and y > -8 and y < 64
	local run = runs[player]
	if run and hum.SeatPart then
		unseat(hum)
		cancelRun(player, "No cars on the Viral Run track!")
		teleport(player, lobbyCF())
		return
	end
	if run then
		stepRun(player, run, char, hum, hrp, x, s, inside, dt)
		return
	end
	if inside then
		if hum.SeatPart then
			unseat(hum)
			teleport(player, lobbyCF())
			return
		end
		-- no paid run: the only way in is the gate window
		teleport(player, lobbyCF())
		return
	end

	local atGate = not hum.SeatPart and math.abs(x) <= Plan.HalfWidth and s < 0 and s > -GATE_DEPTH and y > -8 and y < 20
	if atGate and not gateFee[player] and getData(player) then
		openGate(player)
	elseif not atGate and gateFee[player] then
		gateFee[player] = nil
		send(player, { Kind = "GateClose" })
	end

	-- hub <-> island portals, on foot only
	if not hum.SeatPart and os.clock() >= (portalAt[player] or 0) then
		if near(hrp.Position, hubPortalPos + Vector3.new(0, 3, 0), PORTAL_RADIUS) then
			Sounds.PlayAt("StealGrab", hrp.Position)
			teleport(player, lobbyCF())
		elseif near(hrp.Position, at(-52, 3, -36).Position, PORTAL_RADIUS) then
			Sounds.PlayAt("StealGrab", hrp.Position)
			local front = CFrame.lookAt(hubPortalPos, Vector3.new(0, hubPortalPos.Y, 44)) * CFrame.new(0, 4, -12)
			teleport(player, front)
		end
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function ViralRunService:Init()
	for _, inf in Config.InfluencerList do
		byRarity[inf.Rarity] = byRarity[inf.Rarity] or {}
		table.insert(byRarity[inf.Rarity], inf)
	end
	for _, crate in Config.CrateList do
		crateValue[crate.Id] = averageCrateIncome(crate)
	end
	stateFolder = Instance.new("Folder")
	stateFolder.Name = "ViralRunState"
	stateFolder.Parent = ReplicatedStorage
	local ok, res = pcall(buildAll) -- MapService.Init ran earlier in Main's ORDER
	built = ok and res == true
	if not ok then
		warn("[ViralRunService] build failed: " .. tostring(res))
	end
end

function ViralRunService:Start()
	if not built then
		return
	end
	Remotes.Event("ViralRunAction").OnServerEvent:Connect(function(player: Player, action: any)
		if action == "Enter" then
			onEnter(player)
		end
	end)
	local ds = Registry.DataService
	if ds and ds.Loaded then
		ds.Loaded:Connect(function(player: Player, data: any)
			player:SetAttribute("ViralBest", record(data).Best)
		end)
	end
	for _, p in Players:GetPlayers() do
		local data = getData(p)
		if data then
			p:SetAttribute("ViralBest", record(data).Best)
		end
	end
	local function track(player: Player)
		sinceOffer[player] = { Runs = 0, At = os.clock(), Next = 1 }
	end
	Players.PlayerAdded:Connect(track)
	for _, p in Players:GetPlayers() do
		track(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		local run = runs[player]
		if run then
			runs[player] = nil
			run.Conf:Destroy()
		end
		busy[player] = nil
		portalAt[player] = nil
		announced[player] = nil
		gateFee[player] = nil
		sinceOffer[player] = nil
	end)
	-- the hub portal disc breathes, so it reads as "active"
	local hubPortal = root:FindFirstChild("ViralPortal")
	local core = hubPortal and hubPortal:FindFirstChild("DiscCore")
	if core then
		TweenService:Create(core :: BasePart, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.15 }):Play()
	end

	local lootAcc, pendingAcc = 1, 0
	local last = os.clock()
	while true do
		task.wait(TICK)
		local now = os.clock()
		local dt = now - last
		last = now
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(step, player, dt)
			if not ok then
				warn("[ViralRunService] step: " .. tostring(err))
			end
		end
		pendingAcc += dt
		if pendingAcc >= 4 then
			pendingAcc = 0
			for _, player in Players:GetPlayers() do
				local data = getData(player)
				if data and type(data.ViralRun) == "table" and type(data.ViralRun.Pending) == "table" and #data.ViralRun.Pending > 0 then
					flushPending(player, data)
				end
			end
		end
		lootAcc += dt
		if lootAcc >= 1 then
			lootAcc = 0
			local ok, err = pcall(lootStep)
			if not ok then
				warn("[ViralRunService] loot: " .. tostring(err))
			end
		end
	end
end

function ViralRunService.IsRunning(a: any, b: any): boolean
	return runs[if a == ViralRunService then b else a] ~= nil
end

-- Robux boosts (MonetizationService): one use per run; throws when it can't be granted, so the receipt is retried
function ViralRunService.GrantBoost(a: any, b: any, c: any, d: any)
	local player, boost, count = a, b, c
	if a == ViralRunService then
		player, boost, count = b, c, d
	end
	assert(boost == "Speed", "unknown boost " .. tostring(boost))
	local data = getData(player)
	assert(data, "player data not loaded")
	local r = record(data)
	r[boost .. "Runs"] += count
	local runsLeft = r[boost .. "Runs"]
	notify(player, string.format("🔥 Viral Run boost ready for your next %d runs!", runsLeft), GREEN, 5)
	send(player, { Kind = "Boost", SpeedRuns = r.SpeedRuns })
end

-- Shared delivery queue: crates go to the pads / stash, the rest waits in data.ViralRun.Pending and arrives
-- as soon as there is space (VipFerryService brings its crates home through it). `data` is passed in
-- because a leaving player is saved this way too. Returns how many crates are still waiting.
function ViralRunService.SendHome(player: Player, data: any, crateIds: { string }): number
	local queue = record(data).Pending
	for _, id in crateIds do
		table.insert(queue, id)
	end
	return if player.Parent == Players then flushPending(player, data) else #queue
end

-- how many more crates may wait in the queue
function ViralRunService.PendingRoom(data: any): number
	return PENDING_MAX - #record(data).Pending
end

function ViralRunService.EntryFee(a: any, b: any): number
	return entryFee(if a == ViralRunService then b else a)
end

return ViralRunService
