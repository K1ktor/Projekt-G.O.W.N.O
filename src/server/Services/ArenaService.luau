-- ArenaService (Kim Jong-un — combat): Pokemon-style influencer battles in the PvP arena.
-- Players standing on the arena floor pick a team of up to 3 of their influencers, then queue
-- for another player (or fight a bot). Turn-based: each turn both sides pick Hot Take / Special /
-- Guard / Swap; faster influencer acts first; type triangle Hype > Drama > Chill > Hype.
-- Battle math lives in Shared/ArenaStats (client uses it for previews).
--
-- Arena location (first found wins):
--   1. workspace.Map.Arena: ArenaFloor (zone) + ArenaPadA / ArenaPadB (where the two teams stand)
--   2. any BasePart tagged "ArenaZone" (CollectionService)
--   3. fallback: a temporary arena pad next to the plaza spawn
-- Public API (dot or colon):
--   ArenaService.BattleEnded : Signal(winner: Player?, loser: Player?, vsBot: boolean)
--   ArenaService.IsInBattle(player) -> boolean
-- Remotes: ArenaAction (client->server: action, arg), ArenaState (server->client: state table)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local ArenaStats = require(ReplicatedStorage.Shared.ArenaStats)

local ArenaService = {}
ArenaService.BattleEnded = Signal.new()

local ZONE_TAG = "ArenaZone"
local TURN_TIME = 12
local BOT_TURN_DELAY = 0.6
local QUEUE_BOT_AFTER = 15
local MAX_TURNS = 40
local BOT_REWARD_COOLDOWN = 45
local RESULT_SHOW = 6
local ACTION_PAUSE = 1.0
local SLOT_SPACING = 30
local PAD_DISTANCE = 9 -- fallback half-distance between the two teams
local ARENA_XP_PVP = 60
local ARENA_XP_BOT = 15

local ELO_DEFAULT = 1000
local ELO_K = 32
local ELO_MIN_DELTA = 8
local ELO_FLOOR = 100
local BOT_ELO_GAIN = 5
local BOT_ELO_CAP = 1100
local RATING_STORE_NAME = "InfluencerCrates_ArenaRating_v1"
local LEADERBOARD_LIMIT = 10
local LEADERBOARD_REFRESH = 60

type Fighter = {
	Id: string,
	Mutation: string,
	Name: string,
	Type: string,
	MaxHP: number,
	HP: number,
	Atk: number,
	Spd: number,
	SpecialCd: number,
	LastGuard: boolean,
	Model: Model?,
	Bar: Frame?,
}
type Side = {
	Player: Player?,
	UserId: number?,
	StartRating: number?,
	Name: string,
	Team: { Fighter },
	Active: number,
	Choice: { Kind: string, Arg: any }?,
	Guarding: boolean,
	Spot: CFrame,
}
type Battle = {
	A: Side,
	B: Side,
	Turn: number,
	Deadline: number,
	Log: { string },
	Resolving: boolean,
	Ended: boolean,
	VsBot: boolean,
	Arena: any,
	Slot: number,
	Folder: Folder,
}
type PState = {
	Phase: string, -- Out | Lobby | Queue | Battle | Result
	Arena: any?,
	Team: { string },
	QueuedAt: number,
	Battle: Battle?,
	Result: any?,
	LastBotReward: number,
}

local states: { [Player]: PState } = {}
local queue: { Player } = {}
local arenas: { any } = {}
local slotsUsed: { [any]: { [number]: boolean } } = {}
local leaving: { [Player]: boolean } = {}
local StateEvent: RemoteEvent

local ratingStore: OrderedDataStore? = nil
local ratingStoreAvailable = true
local nameCache: { [number]: string } = {}
local knownStats: { [number]: { Name: string, Rating: number, Wins: number } } = {}
local leaderboardCache: { { Name: string, UserId: number, Rating: number, Wins: number, Tier: string } } = {}
local refreshingBoard = false

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
local function strip(a: any, ...: any): ...any
	if a == ArenaService then
		return ...
	end
	return a, ...
end

local function svc(name: string, fn: string, ...: any): (boolean, any)
	local s = Registry[name]
	if not s or type(s[fn]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(s[fn], ...)
	if not ok then
		warn("[ArenaService] " .. name .. "." .. fn .. " failed: " .. tostring(res))
	end
	return ok, res
end

local function notify(player: Player?, text: string, color: Color3?)
	if player and player.Parent == Players and not leaving[player] then
		pcall(function()
			Remotes.Event("Notify"):FireClient(player, text, color)
		end)
	end
end

local soundsLib: any = nil
do
	local m = ReplicatedStorage.Shared:FindFirstChild("Sounds")
	if m then
		local ok, lib = pcall(require, m)
		if ok then
			soundsLib = lib
		end
	end
end
local function playAt(name: string, pos: Vector3)
	if soundsLib and type(soundsLib.PlayAt) == "function" then
		pcall(soundsLib.PlayAt, name, pos)
	end
end

local function getState(p: Player): PState
	local s = states[p]
	if not s then
		s = { Phase = "Out", Arena = nil, Team = {}, QueuedAt = 0, Battle = nil, Result = nil, LastBotReward = -math.huge }
		states[p] = s
	end
	return s
end

local function removeFromQueue(p: Player)
	local i = table.find(queue, p)
	if i then
		table.remove(queue, i)
	end
end

----------------------------------------------------------------------
-- arenas
----------------------------------------------------------------------
local function addArena(floor: BasePart, padA: BasePart?, padB: BasePart?)
	for _, a in arenas do
		if a.Floor == floor then
			return
		end
	end
	table.insert(arenas, { Floor = floor, PadA = padA, PadB = padB })
end

local function buildFallbackArena(): BasePart
	local ok, plaza = svc("MapService", "GetPlazaCFrame")
	local base = if ok and typeof(plaza) == "CFrame" then plaza.Position else Vector3.new(0, 1, 0)
	local center = Vector3.new(base.X + 55, 0.4, base.Z + 55)
	local folder = Instance.new("Folder")
	folder.Name = "ArenaFallback"
	folder.Parent = workspace
	local floor = Instance.new("Part")
	floor.Name = "ArenaFloor"
	floor.Anchored = true
	floor.CanCollide = false
	floor.CanQuery = false
	floor.CanTouch = false
	floor.Size = Vector3.new(36, 0.2, 36)
	floor.CFrame = CFrame.new(center)
	floor.Material = Enum.Material.Neon
	floor.Color = Color3.fromRGB(255, 70, 200)
	floor.Transparency = 0.55
	floor.Parent = folder
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(300, 60)
	bb.StudsOffset = Vector3.new(0, 10, 0)
	bb.MaxDistance = 250
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "⚔️ INFLUENCER ARENA"
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0
	t.Parent = bb
	bb.Parent = floor
	return floor
end

local function discoverArenas()
	local map = workspace:FindFirstChild("Map")
	local arena = map and map:FindFirstChild("Arena")
	if arena then
		local floor = arena:FindFirstChild("ArenaFloor", true)
		if floor and floor:IsA("BasePart") then
			local a = arena:FindFirstChild("ArenaPadA", true)
			local b = arena:FindFirstChild("ArenaPadB", true)
			addArena(floor, if a and a:IsA("BasePart") then a else nil, if b and b:IsA("BasePart") then b else nil)
		end
	end
	for _, z in CollectionService:GetTagged(ZONE_TAG) do
		if z:IsA("BasePart") then
			addArena(z, nil, nil)
		end
	end
end

local function arenaAt(pos: Vector3): any?
	for _, a in arenas do
		local f: BasePart = a.Floor
		if f.Parent then
			local lp = f.CFrame:PointToObjectSpace(pos)
			if math.abs(lp.X) <= f.Size.X / 2 + 2 and math.abs(lp.Z) <= f.Size.Z / 2 + 2 and lp.Y > -8 and lp.Y < 40 then
				return a
			end
		end
	end
	return nil
end

-- two facing CFrames (feet level) for a battle slot
local function slotSpots(a: any, slot: number): (CFrame, CFrame)
	local f: BasePart = a.Floor
	local side = if slot % 2 == 1 then 1 else -1
	local shift = f.CFrame.RightVector * (math.ceil(slot / 2) * SLOT_SPACING * side)
	local top = f.Position + f.CFrame.UpVector * (f.Size.Y / 2)
	local pa: Vector3, pb: Vector3
	if a.PadA and a.PadB and a.PadA.Parent and a.PadB.Parent then
		pa = a.PadA.Position + Vector3.new(0, a.PadA.Size.Y / 2, 0)
		pb = a.PadB.Position + Vector3.new(0, a.PadB.Size.Y / 2, 0)
	else
		pa = top - f.CFrame.LookVector * PAD_DISTANCE
		pb = top + f.CFrame.LookVector * PAD_DISTANCE
	end
	pa += shift
	pb += shift
	local flatB = Vector3.new(pb.X, pa.Y, pb.Z)
	local flatA = Vector3.new(pa.X, pb.Y, pa.Z)
	return CFrame.lookAt(pa, flatB), CFrame.lookAt(pb, flatA)
end

local function takeSlot(a: any): number
	local used = slotsUsed[a]
	if not used then
		used = {}
		slotsUsed[a] = used
	end
	local i = 0
	while used[i] do
		i += 1
	end
	used[i] = true
	return i
end

----------------------------------------------------------------------
-- fighters & visuals
----------------------------------------------------------------------
local function newFighter(id: string, mutation: string?): Fighter
	local inf = Config.Influencers[id]
	local st = ArenaStats.Get(id, mutation)
	return {
		Id = id,
		Mutation = mutation or "Normal",
		Name = inf and inf.Name or id,
		Type = st.Type,
		MaxHP = st.HP,
		HP = st.HP,
		Atk = st.Atk,
		Spd = st.Spd,
		SpecialCd = 0,
		LastGuard = false,
	}
end

local function active(s: Side): Fighter
	return s.Team[s.Active]
end

local function aliveCount(s: Side): number
	local n = 0
	for _, f in s.Team do
		if f.HP > 0 then
			n += 1
		end
	end
	return n
end

local function hpColor(r: number): Color3
	if r > 0.5 then
		return Color3.fromRGB(70, 230, 90)
	elseif r > 0.2 then
		return Color3.fromRGB(255, 200, 40)
	end
	return Color3.fromRGB(255, 60, 70)
end

local function updateBar(f: Fighter)
	local bar = f.Bar
	if bar and bar.Parent then
		local r = math.clamp(f.HP / f.MaxHP, 0, 1)
		TweenService:Create(bar, TweenInfo.new(0.35), { Size = UDim2.fromScale(r, 1), BackgroundColor3 = hpColor(r) }):Play()
	end
end

local function despawnModel(f: Fighter)
	if f.Model then
		f.Model:Destroy()
		f.Model = nil
		f.Bar = nil
	end
end

local function spawnModel(b: Battle, s: Side, f: Fighter)
	despawnModel(f)
	local ok, model = svc("InfluencerService", "BuildInfluencerModel", f.Id, f.Mutation)
	if not ok or typeof(model) ~= "Instance" then
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
		elseif d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
	model:PivotTo(s.Spot)
	model.Parent = b.Folder
	f.Model = model

	local head = model:FindFirstChild("Head") or model.PrimaryPart
	local bb = Instance.new("BillboardGui")
	bb.Name = "ArenaHP"
	bb.Size = UDim2.fromOffset(150, 22)
	bb.StudsOffset = Vector3.new(0, 5.2, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 120
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(20, 15, 35)
	back.Parent = bb
	Instance.new("UICorner", back).CornerRadius = UDim.new(0, 8)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(math.clamp(f.HP / f.MaxHP, 0, 1), 1)
	fill.BackgroundColor3 = hpColor(f.HP / f.MaxHP)
	fill.Parent = back
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 8)
	local t = ArenaStats.Types[f.Type]
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = (t and t.Emoji or "") .. " " .. s.Name
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.ZIndex = 2
	label.Parent = back
	bb.Parent = head
	f.Bar = fill

	-- summon flash
	local ring = Instance.new("Part")
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Shape = Enum.PartType.Cylinder
	ring.Color = t and t.Color or Color3.new(1, 1, 1)
	ring.Size = Vector3.new(0.3, 2, 2)
	ring.CFrame = s.Spot * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = b.Folder
	TweenService:Create(ring, TweenInfo.new(0.5), { Size = Vector3.new(0.3, 12, 12), Transparency = 1 }):Play()
	Debris:AddItem(ring, 0.6)
	playAt("Summon", s.Spot.Position)
end

local function lunge(f: Fighter, toward: CFrame)
	local m = f.Model
	if not m then
		return
	end
	local start = m:GetPivot()
	local dir = (toward.Position - start.Position)
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 0.1 then
		return
	end
	local v = Instance.new("CFrameValue")
	v.Value = start
	v.Changed:Connect(function(cf)
		if m.Parent then
			m:PivotTo(cf)
		end
	end)
	local fwd = TweenService:Create(v, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = start + dir.Unit * math.min(5, dir.Magnitude * 0.4) })
	fwd:Play()
	fwd.Completed:Once(function()
		local back = TweenService:Create(v, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Value = start })
		back:Play()
		back.Completed:Once(function()
			v:Destroy()
		end)
	end)
end

local function hitFx(f: Fighter, dmg: number, crit: boolean, color: Color3)
	local m = f.Model
	if not m then
		return
	end
	local hl = Instance.new("Highlight")
	hl.FillColor = Color3.fromRGB(255, 50, 50)
	hl.FillTransparency = 0.3
	hl.OutlineTransparency = 1
	hl.Parent = m
	Debris:AddItem(hl, 0.18)
	local head = m:FindFirstChild("Head") or m.PrimaryPart
	if head then
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(120, 44)
		bb.StudsOffset = Vector3.new(math.random(-10, 10) / 10, 3, 0)
		bb.AlwaysOnTop = true
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = (if crit then "CRIT -" else "-") .. tostring(dmg)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = color
		t.TextStrokeTransparency = 0
		t.Parent = bb
		bb.Parent = head
		TweenService:Create(bb, TweenInfo.new(0.7), { StudsOffset = bb.StudsOffset + Vector3.new(0, 3, 0) }):Play()
		TweenService:Create(t, TweenInfo.new(0.7), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		Debris:AddItem(bb, 0.8)
		playAt(if crit then "BattleCrit" else "BattleHit", head.Position)
	end
end

local function faintFx(f: Fighter)
	local m = f.Model
	if not m then
		return
	end
	local start = m:GetPivot()
	local v = Instance.new("CFrameValue")
	v.Value = start
	v.Changed:Connect(function(cf)
		if m.Parent then
			m:PivotTo(cf)
		end
	end)
	playAt("BattleFaint", start.Position)
	TweenService:Create(v, TweenInfo.new(0.5, Enum.EasingStyle.Bounce), { Value = start * CFrame.Angles(math.rad(-85), 0, 0) }):Play()
	task.delay(1.2, function()
		v:Destroy()
		if f.Model == m then
			despawnModel(f)
		end
	end)
end

----------------------------------------------------------------------
-- ELO ranking & top-10 leaderboard
----------------------------------------------------------------------
local TIERS = {
	{ Name = "Bronze", Min = 0, Order = 1 },
	{ Name = "Silver", Min = 1050, Order = 2 },
	{ Name = "Gold", Min = 1200, Order = 3 },
	{ Name = "Diamond", Min = 1400, Order = 4 },
	{ Name = "Viral Legend", Min = 1650, Order = 5 },
}

local function tierFor(rating: number): (string, number)
	local r = if type(rating) == "number" and rating == rating then rating else ELO_DEFAULT
	local name, order = TIERS[1].Name, TIERS[1].Order
	for _, t in TIERS do
		if r >= t.Min then
			name, order = t.Name, t.Order
		end
	end
	return name, order
end

function ArenaService.TierFor(...: any): string
	local rating = strip(...)
	local name = tierFor(tonumber(rating) or ELO_DEFAULT)
	return name
end

local function isNoAccessError(err: any): boolean
	local s = tostring(err)
	return s:find("StudioAccessToApisNotAllowed") ~= nil
		or s:find("API Services") ~= nil
		or s:find("must publish") ~= nil
		or s:find("Place has to be published") ~= nil
end

local function ratingFromData(data: any): number
	local stats = type(data) == "table" and data.Stats
	local raw = type(stats) == "table" and stats.ArenaRating
	if type(raw) == "number" and raw == raw then
		return math.max(ELO_FLOOR, math.floor(raw + 0.5))
	end
	return ELO_DEFAULT
end

local function readPlayerStats(p: Player): (number, number, number, string)
	local ok, data = svc("DataService", "Get", p)
	local rating = ELO_DEFAULT
	local wins = 0
	local losses = 0
	if ok and type(data) == "table" then
		rating = ratingFromData(data)
		local stats = type(data.Stats) == "table" and data.Stats or nil
		if stats then
			wins = if type(stats.ArenaWins) == "number" then math.max(0, math.floor(stats.ArenaWins)) else 0
			losses = if type(stats.ArenaLosses) == "number" then math.max(0, math.floor(stats.ArenaLosses)) else 0
		end
		knownStats[p.UserId] = { Name = p.Name, Rating = rating, Wins = wins }
		nameCache[p.UserId] = p.Name
	elseif knownStats[p.UserId] then
		rating = knownStats[p.UserId].Rating
		wins = knownStats[p.UserId].Wins
	end
	local tier = tierFor(rating)
	return rating, wins, losses, tier
end

local function resolveName(userId: number): string
	local plr = Players:GetPlayerByUserId(userId)
	if plr then
		nameCache[userId] = plr.Name
		return plr.Name
	end
	if nameCache[userId] then
		return nameCache[userId]
	end
	if userId > 0 then
		local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
		if ok and type(name) == "string" and name ~= "" then
			nameCache[userId] = name
			return name
		end
	end
	return "Player " .. tostring(userId)
end

local function buildFallbackLeaderboard(): { { Name: string, UserId: number, Rating: number, Wins: number, Tier: string } }
	local entries = {}
	for _, p in Players:GetPlayers() do
		local rating, wins, _, tier = readPlayerStats(p)
		table.insert(entries, {
			Name = p.Name,
			UserId = p.UserId,
			Rating = rating,
			Wins = wins,
			Tier = tier,
		})
	end
	table.sort(entries, function(a, b)
		if a.Rating ~= b.Rating then
			return a.Rating > b.Rating
		end
		if a.Wins ~= b.Wins then
			return a.Wins > b.Wins
		end
		return a.UserId < b.UserId
	end)
	local out = {}
	for i = 1, math.min(LEADERBOARD_LIMIT, #entries) do
		out[i] = entries[i]
	end
	return out
end

local function copyLeaderboard(src: { any }): { any }
	local out = table.create(#src)
	for i, row in src do
		out[i] = {
			Name = row.Name,
			UserId = row.UserId,
			Rating = row.Rating,
			Wins = row.Wins,
			Tier = row.Tier,
		}
	end
	return out
end

local function upsertLocalLeaderboard(userId: number, name: string, rating: number, wins: number)
	knownStats[userId] = { Name = name, Rating = rating, Wins = wins }
	if not ratingStoreAvailable or #leaderboardCache == 0 then
		leaderboardCache = buildFallbackLeaderboard()
		return
	end
	local tier = tierFor(rating)
	local updated = false
	for _, row in leaderboardCache do
		if row.UserId == userId then
			row.Name = name
			row.Rating = rating
			row.Wins = wins
			row.Tier = tier
			updated = true
			break
		end
	end
	if not updated then
		table.insert(leaderboardCache, {
			Name = name,
			UserId = userId,
			Rating = rating,
			Wins = wins,
			Tier = tier,
		})
	end
	table.sort(leaderboardCache, function(a, b)
		if a.Rating ~= b.Rating then
			return a.Rating > b.Rating
		end
		if a.Wins ~= b.Wins then
			return a.Wins > b.Wins
		end
		return a.UserId < b.UserId
	end)
	while #leaderboardCache > LEADERBOARD_LIMIT do
		table.remove(leaderboardCache)
	end
end

local function saveOrderedRating(userId: number?, rating: number)
	if not userId or userId <= 0 or not ratingStore or not ratingStoreAvailable then
		return
	end
	local val = math.max(ELO_FLOOR, math.floor(rating + 0.5))
	task.spawn(function()
		local ok, err = pcall(function()
			(ratingStore :: OrderedDataStore):SetAsync(tostring(userId), val)
		end)
		if not ok then
			if isNoAccessError(err) or RunService:IsStudio() then
				ratingStoreAvailable = false
			else
				warn("[ArenaService] OrderedDataStore SetAsync failed: " .. tostring(err))
			end
		end
	end)
end

local function refreshLeaderboard()
	if refreshingBoard then
		return
	end
	refreshingBoard = true
	if ratingStore and ratingStoreAvailable then
		local ok, pages = pcall(function()
			return (ratingStore :: OrderedDataStore):GetSortedAsync(false, LEADERBOARD_LIMIT)
		end)
		if ok and pages then
			local okPage, items = pcall(function()
				return pages:GetCurrentPage()
			end)
			if okPage and type(items) == "table" then
				local nextBoard = {}
				for _, entry in items do
					local uid = tonumber(entry.key)
					local rating = tonumber(entry.value)
					if uid and rating then
						rating = math.max(ELO_FLOOR, math.floor(rating))
						local plr = Players:GetPlayerByUserId(uid)
						local wins = 0
						if plr then
							local _, w = readPlayerStats(plr)
							wins = w
						elseif knownStats[uid] then
							wins = knownStats[uid].Wins or 0
						end
						local tier = tierFor(rating)
						table.insert(nextBoard, {
							Name = resolveName(uid),
							UserId = uid,
							Rating = rating,
							Wins = wins,
							Tier = tier,
						})
					end
				end
				if #nextBoard > 0 then
					leaderboardCache = nextBoard
					refreshingBoard = false
					return
				end
			end
		else
			if isNoAccessError(pages) or RunService:IsStudio() then
				ratingStoreAvailable = false
			else
				warn("[ArenaService] OrderedDataStore GetSortedAsync failed: " .. tostring(pages))
			end
		end
	end
	leaderboardCache = buildFallbackLeaderboard()
	refreshingBoard = false
end

local function getLeaderboardSnapshot(): { any }
	if #leaderboardCache > 0 and ratingStoreAvailable then
		return copyLeaderboard(leaderboardCache)
	end
	return buildFallbackLeaderboard()
end

----------------------------------------------------------------------
-- state push
----------------------------------------------------------------------
local function sideView(s: Side)
	local team = {}
	for _, f in s.Team do
		table.insert(team, {
			Id = f.Id,
			Mutation = f.Mutation,
			Name = f.Name,
			Type = f.Type,
			HP = f.HP,
			MaxHP = f.MaxHP,
			Atk = f.Atk,
			Spd = f.Spd,
			SpecialCd = f.SpecialCd,
			LastGuard = f.LastGuard,
		})
	end
	return { Name = s.Name, Active = s.Active, Team = team }
end

local function push(p: Player?)
	if not p or p.Parent ~= Players or leaving[p] then
		return
	end
	local st = getState(p)
	local myRating, myWins, myLosses, myTier = readPlayerStats(p)
	local view: any = {
		Phase = st.Phase,
		Team = st.Team,
		Result = st.Result,
		MyRating = myRating,
		MyWins = myWins,
		MyLosses = myLosses,
		MyTier = myTier,
		Leaderboard = getLeaderboardSnapshot(),
	}
	if st.Phase == "Queue" then
		view.QueueTime = os.clock() - st.QueuedAt
		view.BotAfter = QUEUE_BOT_AFTER
	end
	local b = st.Battle
	if b and (st.Phase == "Battle" or st.Phase == "Result") then
		local mine = if b.A.Player == p then b.A else b.B
		local other = if mine == b.A then b.B else b.A
		view.Battle = {
			Turn = b.Turn,
			TimeLeft = math.max(0, b.Deadline - os.clock()),
			You = sideView(mine),
			Foe = sideView(other),
			Log = b.Log,
			Waiting = mine.Choice ~= nil or b.Resolving or b.Ended,
		}
	end
	StateEvent:FireClient(p, view)
end

local function pushBattle(b: Battle)
	push(b.A.Player)
	push(b.B.Player)
end

local function pushLobbyPlayers()
	for p, st in states do
		if p.Parent == Players and not leaving[p] and (st.Phase == "Lobby" or st.Phase == "Queue") then
			push(p)
		end
	end
end

----------------------------------------------------------------------
-- teams
----------------------------------------------------------------------
local function teamRecords(p: Player): { any }
	local ok, data = svc("DataService", "Get", p)
	local owned = (ok and data and data.Influencers) or {}
	local st = getState(p)
	local out = {}
	local seen = {}
	for _, uid in st.Team do
		local rec = owned[uid]
		if rec and not seen[uid] and #out < ArenaStats.TEAM_SIZE then
			seen[uid] = true
			table.insert(out, rec)
		end
	end
	if #out == 0 then
		for _, uid in ArenaStats.AutoTeam(owned) do
			table.insert(out, owned[uid])
		end
	end
	return out
end

local function buildSide(p: Player, spot: CFrame): Side?
	local recs = teamRecords(p)
	if #recs == 0 then
		return nil
	end
	local team = {}
	for _, r in recs do
		table.insert(team, newFighter(r.Id, r.Mutation))
	end
	local rating = readPlayerStats(p)
	return { Player = p, UserId = p.UserId, StartRating = rating, Name = p.DisplayName, Team = team, Active = 1, Choice = nil, Guarding = false, Spot = spot }
end

local function botSide(against: Side, spot: CFrame): Side
	local sum = 0
	for _, f in against.Team do
		local inf = Config.Influencers[f.Id]
		local r = inf and Config.Rarities[inf.Rarity]
		sum += (r and r.Order) or 1
	end
	local avg = math.floor(sum / math.max(1, #against.Team) + 0.5)
	local pool = {}
	for _, inf in Config.InfluencerList do
		local r = Config.Rarities[inf.Rarity]
		local o = (r and r.Order) or 1
		if math.abs(o - avg) <= 1 and o <= 6 then
			table.insert(pool, inf.Id)
		end
	end
	if #pool == 0 then
		for _, inf in Config.InfluencerList do
			table.insert(pool, inf.Id)
		end
	end
	local team = {}
	for _ = 1, ArenaStats.TEAM_SIZE do
		local id = pool[math.random(1, #pool)]
		local mut = if avg >= 4 and math.random() < 0.25 then "Gold" else "Normal"
		table.insert(team, newFighter(id, mut))
	end
	return { Player = nil, Name = "🤖 Arena Bot", Team = team, Active = 1, Choice = nil, Guarding = false, Spot = spot }
end

----------------------------------------------------------------------
-- battle flow
----------------------------------------------------------------------
local endBattle: (Battle, Side?, string?) -> ()

local function addLog(b: Battle, line: string)
	table.insert(b.Log, line)
	while #b.Log > 6 do
		table.remove(b.Log, 1)
	end
end

local function botChoose(me: Side, foe: Side)
	local f = active(me)
	local o = active(foe)
	-- swap if badly matched and a better-typed fighter is on the bench
	if ArenaStats.TypeMult(o.Type, f.Type) > 1 and math.random() < 0.35 then
		for i, g in me.Team do
			if i ~= me.Active and g.HP > 0 and ArenaStats.TypeMult(g.Type, o.Type) > 1 then
				me.Choice = { Kind = "Swap", Arg = i }
				return
			end
		end
	end
	if f.SpecialCd <= 0 and math.random() < 0.6 then
		me.Choice = { Kind = "Move", Arg = "Special" }
	elseif f.HP / f.MaxHP < 0.35 and not f.LastGuard and math.random() < 0.4 then
		me.Choice = { Kind = "Move", Arg = "Guard" }
	else
		me.Choice = { Kind = "Move", Arg = "Attack" }
	end
end

local function doAttack(b: Battle, me: Side, foe: Side, key: string)
	local a = active(me)
	local d = active(foe)
	local power, acc, heal, moveName = 1.0, 1.0, 0, ArenaStats.Moves.Attack.Name
	if key == "Special" and a.SpecialCd <= 0 then
		local sp = ArenaStats.Specials[a.Type]
		power, acc, heal, moveName = sp.Power, sp.Accuracy, sp.Heal, sp.Name
		a.SpecialCd = ArenaStats.Moves.Special.Cooldown
		if a.Model then
			playAt("BattleSpecial", a.Model:GetPivot().Position)
		end
	end
	lunge(a, foe.Spot)
	if math.random() > acc then
		addLog(b, ("%s used %s... and missed!"):format(a.Name, moveName))
		return
	end
	local mult = ArenaStats.TypeMult(a.Type, d.Type)
	local crit = math.random() < ArenaStats.CRIT_CHANCE
	local dmg = a.Atk * power * mult * (0.9 + math.random() * 0.2)
	if crit then
		dmg *= ArenaStats.CRIT_MULT
	end
	if foe.Guarding then
		dmg *= ArenaStats.GUARD_REDUCTION
	end
	dmg = math.max(1, math.floor(dmg + 0.5))
	d.HP = math.max(0, d.HP - dmg)
	local line = ("%s used %s! -%d"):format(a.Name, moveName, dmg)
	if crit then
		line ..= " CRIT!"
	end
	if mult > 1 then
		line ..= " It's super viral!"
	elseif mult < 1 then
		line ..= " Not very viral..."
	end
	if foe.Guarding then
		line ..= " (guarded)"
	end
	addLog(b, line)
	task.delay(0.12, hitFx, d, dmg, crit, if mult > 1 then Color3.fromRGB(255, 200, 40) else Color3.fromRGB(255, 80, 80))
	updateBar(d)
	if heal > 0 then
		local h = math.floor(a.MaxHP * heal)
		a.HP = math.min(a.MaxHP, a.HP + h)
		updateBar(a)
		addLog(b, ("%s healed +%d"):format(a.Name, h))
	end
end

local function resolveTurn(b: Battle)
	if b.Resolving or b.Ended then
		return
	end
	b.Resolving = true
	pushBattle(b)
	for _, s in { b.A, b.B } do
		if not s.Choice then
			s.Choice = { Kind = "Move", Arg = "Attack" }
		end
	end
	-- 1) swaps go first
	for _, s in { b.A, b.B } do
		local c = s.Choice :: any
		if c.Kind == "Swap" then
			local i = c.Arg
			if type(i) == "number" and s.Team[i] and s.Team[i].HP > 0 and i ~= s.Active then
				despawnModel(active(s))
				s.Active = i
				spawnModel(b, s, active(s))
				addLog(b, ("%s sends in %s!"):format(s.Name, active(s).Name))
			else
				s.Choice = { Kind = "Move", Arg = "Attack" }
			end
		end
	end
	-- 2) guards
	for _, s in { b.A, b.B } do
		local c = s.Choice :: any
		s.Guarding = false
		if c.Kind == "Move" and c.Arg == "Guard" then
			local f = active(s)
			if f.LastGuard then
				s.Choice = { Kind = "Move", Arg = "Attack" }
			else
				s.Guarding = true
				local h = math.floor(f.MaxHP * ArenaStats.GUARD_HEAL)
				f.HP = math.min(f.MaxHP, f.HP + h)
				updateBar(f)
				addLog(b, ("%s used Collab Guard! (+%d)"):format(f.Name, h))
			end
		end
	end
	pushBattle(b)
	-- 3) attacks by speed
	local order = { b.A, b.B }
	local sa, sb = active(b.A).Spd, active(b.B).Spd
	if sb > sa or (sb == sa and math.random() < 0.5) then
		order = { b.B, b.A }
	end
	for _, me in order do
		if b.Ended then
			break
		end
		local foe = if me == b.A then b.B else b.A
		local c = me.Choice :: any
		local f = active(me)
		if c.Kind == "Move" and c.Arg ~= "Guard" and f.HP > 0 and active(foe).HP > 0 then
			task.wait(ACTION_PAUSE * 0.5)
			doAttack(b, me, foe, c.Arg)
			pushBattle(b)
			task.wait(ACTION_PAUSE * 0.5)
		end
	end
	-- 4) bookkeeping
	for _, s in { b.A, b.B } do
		local c = s.Choice :: any
		local f = active(s)
		f.LastGuard = c.Kind == "Move" and c.Arg == "Guard" and s.Guarding
		for _, g in s.Team do
			if g.SpecialCd > 0 then
				g.SpecialCd -= 1
			end
		end
		s.Choice = nil
		s.Guarding = false
	end
	-- 5) faints / replacements
	for _, s in { b.A, b.B } do
		local f = active(s)
		if f.HP <= 0 then
			addLog(b, f.Name .. " got ratioed! 💀")
			faintFx(f)
			for i, g in s.Team do
				if g.HP > 0 then
					s.Active = i
					task.delay(1.0, function()
						if not b.Ended and s.Active == i then
							spawnModel(b, s, g)
						end
					end)
					addLog(b, ("%s sends in %s!"):format(s.Name, g.Name))
					break
				end
			end
		end
	end
	local aAlive, bAlive = aliveCount(b.A), aliveCount(b.B)
	b.Turn += 1
	b.Resolving = false
	if aAlive == 0 or bAlive == 0 then
		endBattle(b, if aAlive > 0 then b.A elseif bAlive > 0 then b.B else nil, nil)
		return
	end
	if b.Turn > MAX_TURNS then
		local function pct(s: Side)
			local hp, max = 0, 0
			for _, f in s.Team do
				hp += f.HP
				max += f.MaxHP
			end
			return hp / math.max(1, max)
		end
		endBattle(b, if pct(b.A) >= pct(b.B) then b.A else b.B, "Time's up!")
		return
	end
	b.Deadline = os.clock() + TURN_TIME
	for _, s in { b.A, b.B } do
		if not s.Player then
			task.delay(BOT_TURN_DELAY, function()
				if not b.Ended and not b.Resolving and not s.Choice then
					botChoose(s, if s == b.A then b.B else b.A)
				end
			end)
		end
	end
	pushBattle(b)
end

local function rewardFor(p: Player, vsBot: boolean, won: boolean): number
	local _, ips = svc("InfluencerService", "GetIncomePerSecond", p)
	ips = if type(ips) == "number" and ips == ips then ips else 0
	if vsBot then
		if not won then
			return 0
		end
		local st = getState(p)
		if os.clock() - st.LastBotReward < BOT_REWARD_COOLDOWN then
			return 0
		end
		st.LastBotReward = os.clock()
		return math.max(150, math.floor(ips * 30))
	end
	local win = math.max(500, math.floor(ips * 90))
	return if won then win else math.floor(win * 0.15)
end

local function applyRankUp(p: Player?, oldRating: number, newRating: number)
	if not p or p.Parent ~= Players or leaving[p] then
		return
	end
	local _, oldOrder = tierFor(oldRating)
	local newTier, newOrder = tierFor(newRating)
	if newOrder > oldOrder then
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			CollectionService:AddTag(root, "SFX:RankUp")
		end
		notify(p, "🏆 ARENA RANK UP: " .. newTier .. "!", Color3.fromRGB(255, 214, 40))
	end
end

endBattle = function(b: Battle, winner: Side?, reason: string?)
	if b.Ended then
		return
	end
	b.Ended = true
	if reason then
		addLog(b, reason)
	end
	local loser = if winner == b.A then b.B elseif winner == b.B then b.A else nil
	if winner then
		addLog(b, "🏆 " .. winner.Name .. " wins!")
	end

	-- Compute ELO adjustments
	local ratingDeltas: { [Side]: number } = {}
	local newRatings: { [Side]: number } = {}

	if not b.VsBot and winner and loser then
		local rWinner = if winner.Player then (readPlayerStats(winner.Player)) else (winner.StartRating or ELO_DEFAULT)
		local rLoser = if loser.Player then (readPlayerStats(loser.Player)) else (loser.StartRating or ELO_DEFAULT)
		local expected = 1 / (1 + 10 ^ ((rLoser - rWinner) / 400))
		local delta = math.max(ELO_MIN_DELTA, math.floor(ELO_K * (1 - expected) + 0.5))
		local nextW = math.max(ELO_FLOOR, rWinner + delta)
		local nextL = math.max(ELO_FLOOR, rLoser - delta)
		ratingDeltas[winner] = nextW - rWinner
		ratingDeltas[loser] = nextL - rLoser
		newRatings[winner] = nextW
		newRatings[loser] = nextL
	end

	for _, s in { b.A, b.B } do
		local p = s.Player
		local won = s == winner
		local reward = if p and p.Parent == Players and not leaving[p] then rewardFor(p, b.VsBot, won) else 0
		if reward > 0 and p then
			svc("DataService", "AddCash", p, reward)
		end

		local ok, data = false, nil
		if p then
			ok, data = svc("DataService", "Get", p)
		end
		local newRating = newRatings[s]
		if ok and type(data) == "table" and p then
			data.Stats = data.Stats or {}
			local key = if won then "ArenaWins" else "ArenaLosses"
			data.Stats[key] = (data.Stats[key] or 0) + 1
			local oldRating = ratingFromData(data)
			if b.VsBot then
				if won and oldRating < BOT_ELO_CAP then
					newRating = oldRating + BOT_ELO_GAIN
					ratingDeltas[s] = BOT_ELO_GAIN
					data.Stats.ArenaRating = newRating
				else
					newRating = oldRating
					data.Stats.ArenaRating = oldRating
				end
			elseif newRating then
				data.Stats.ArenaRating = newRating
			else
				newRating = oldRating
			end
			if newRating ~= oldRating then
				applyRankUp(p, oldRating, newRating)
				upsertLocalLeaderboard(p.UserId, p.Name, newRating, data.Stats.ArenaWins or 0)
			else
				knownStats[p.UserId] = { Name = p.Name, Rating = newRating, Wins = data.Stats.ArenaWins or 0 }
			end
			if not leaving[p] then
				svc("DataService", "QueuePush", p)
			end
		end

		if not b.VsBot and s.UserId and newRatings[s] then
			saveOrderedRating(s.UserId, newRatings[s])
		end

		if p and p.Parent == Players and not leaving[p] then
			local st = getState(p)
			local finalRating = newRating or readPlayerStats(p)
			local finalTier = tierFor(finalRating)
			st.Phase = "Result"
			st.Result = {
				Won = won,
				Reward = reward,
				VsBot = b.VsBot,
				Foe = (if s == b.A then b.B else b.A).Name,
				RatingDelta = ratingDeltas[s] or 0,
				NewRating = finalRating,
				NewTier = finalTier,
			}
			if won then
				svc("LevelService", "AddXP", p, if b.VsBot then ARENA_XP_BOT else ARENA_XP_PVP, "Arena")
				local eloSuffix = if (ratingDeltas[s] or 0) > 0 then (" (+%d ELO)"):format(ratingDeltas[s]) else ""
				notify(p, ("🏆 Arena win! +$%s%s"):format(Config.FormatNumber(reward), eloSuffix), Color3.fromRGB(255, 214, 40))
			end
		end
	end
	pushBattle(b)
	ArenaService.BattleEnded:Fire(winner and winner.Player, loser and loser.Player, b.VsBot)
	task.delay(RESULT_SHOW, function()
		b.Folder:Destroy()
		local used = slotsUsed[b.Arena]
		if used then
			used[b.Slot] = nil
		end
		for _, s in { b.A, b.B } do
			local p = s.Player
			if p and p.Parent == Players and not leaving[p] then
				local st = getState(p)
				if st.Battle == b then
					st.Battle = nil
					st.Result = nil
					local char = p.Character
					local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
					local a = if root then arenaAt(root.Position) else nil
					st.Phase = if a then "Lobby" else "Out"
					st.Arena = a
					push(p)
				end
			end
		end
	end)
end

local function startBattle(p1: Player, p2: Player?)
	local s1 = getState(p1)
	local arena = s1.Arena or arenas[1]
	if not arena then
		return
	end
	local slot = takeSlot(arena)
	local spotA, spotB = slotSpots(arena, slot)
	local A = buildSide(p1, spotA)
	if not A then
		slotsUsed[arena][slot] = nil
		notify(p1, "You need at least one influencer to fight!", Color3.fromRGB(255, 90, 90))
		return
	end
	local B: Side?
	if p2 then
		B = buildSide(p2, spotB)
		if not B then
			slotsUsed[arena][slot] = nil
			notify(p2, "You need at least one influencer to fight!", Color3.fromRGB(255, 90, 90))
			return
		end
	else
		B = botSide(A, spotB)
	end
	local folder = Instance.new("Folder")
	folder.Name = "ArenaBattle"
	folder.Parent = workspace
	local b: Battle = {
		A = A,
		B = B :: Side,
		Turn = 1,
		Deadline = os.clock() + TURN_TIME,
		Log = {},
		Resolving = false,
		Ended = false,
		VsBot = p2 == nil,
		Arena = arena,
		Slot = slot,
		Folder = folder,
	}
	addLog(b, ("⚔️ %s vs %s!"):format(A.Name, b.B.Name))
	for _, p in { p1, p2 } do
		if p then
			removeFromQueue(p)
			local st = getState(p)
			st.Phase = "Battle"
			st.Battle = b
			st.Result = nil
		end
	end
	playAt("BattleStart", (spotA.Position + spotB.Position) / 2)
	spawnModel(b, A, active(A))
	spawnModel(b, b.B, active(b.B))
	if b.VsBot then
		task.delay(BOT_TURN_DELAY, function()
			if not b.Ended and not b.B.Choice then
				botChoose(b.B, b.A)
			end
		end)
	end
	pushBattle(b)
end

----------------------------------------------------------------------
-- remote handling
----------------------------------------------------------------------
local function onAction(p: Player, action: any, arg: any)
	if type(action) ~= "string" then
		return
	end
	local st = getState(p)
	if action == "SetTeam" then
		if type(arg) ~= "table" then
			return
		end
		local ok, data = svc("DataService", "Get", p)
		local owned = (ok and data and data.Influencers) or {}
		local team, seen = {}, {}
		for _, uid in arg do
			if type(uid) == "string" and owned[uid] and not seen[uid] and #team < ArenaStats.TEAM_SIZE then
				seen[uid] = true
				table.insert(team, uid)
			end
		end
		st.Team = team
		push(p)
	elseif action == "Queue" then
		if st.Phase ~= "Lobby" then
			return
		end
		if #teamRecords(p) == 0 then
			notify(p, "You need at least one influencer to fight!", Color3.fromRGB(255, 90, 90))
			return
		end
		-- match with someone already waiting
		for _, other in queue do
			if other ~= p and other.Parent and getState(other).Phase == "Queue" then
				startBattle(other, p)
				return
			end
		end
		st.Phase = "Queue"
		st.QueuedAt = os.clock()
		table.insert(queue, p)
		push(p)
	elseif action == "Bot" then
		if st.Phase ~= "Lobby" and st.Phase ~= "Queue" then
			return
		end
		removeFromQueue(p)
		startBattle(p, nil)
	elseif action == "Cancel" then
		if st.Phase == "Queue" then
			removeFromQueue(p)
			st.Phase = "Lobby"
			push(p)
		end
	elseif action == "Forfeit" then
		local b = st.Battle
		if b and st.Phase == "Battle" and not b.Ended then
			local mine = if b.A.Player == p then b.A else b.B
			endBattle(b, if mine == b.A then b.B else b.A, mine.Name .. " forfeited.")
		end
	elseif action == "Move" or action == "Swap" then
		local b = st.Battle
		if not b or st.Phase ~= "Battle" or b.Ended or b.Resolving then
			return
		end
		local mine = if b.A.Player == p then b.A else b.B
		if mine.Choice then
			return
		end
		if action == "Move" then
			if arg ~= "Attack" and arg ~= "Special" and arg ~= "Guard" then
				return
			end
			local f = active(mine)
			if arg == "Special" and f.SpecialCd > 0 then
				return
			end
			if arg == "Guard" and f.LastGuard then
				return
			end
			mine.Choice = { Kind = "Move", Arg = arg }
		else
			if type(arg) ~= "number" or not mine.Team[arg] or mine.Team[arg].HP <= 0 or arg == mine.Active then
				return
			end
			mine.Choice = { Kind = "Swap", Arg = arg }
		end
		push(p)
	elseif action == "Refresh" then
		push(p)
	end
end

----------------------------------------------------------------------
-- public
----------------------------------------------------------------------
function ArenaService.IsInBattle(...: any): boolean
	local p = strip(...)
	local st = states[p]
	return st ~= nil and (st.Phase == "Battle" or st.Phase == "Result")
end

----------------------------------------------------------------------
-- lifecycle
----------------------------------------------------------------------
local function handleLeave(p: Player, clearState: boolean)
	leaving[p] = true
	removeFromQueue(p)
	local st = states[p]
	local b = st and st.Battle
	if b and not b.Ended then
		local mine = if b.A.Player == p then b.A else b.B
		endBattle(b, if mine == b.A then b.B else b.A, mine.Name .. " left the game.")
		if clearState then
			mine.Player = nil
		end
	end
	if clearState then
		states[p] = nil
		task.delay(5, function()
			leaving[p] = nil
		end)
	end
end

function ArenaService:Init()
	StateEvent = Remotes.Event("ArenaState")
	Remotes.Event("ArenaAction").OnServerEvent:Connect(onAction)

	local okStore, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(RATING_STORE_NAME)
	end)
	if okStore and store then
		ratingStore = store
	else
		ratingStoreAvailable = false
		warn("[ArenaService] OrderedDataStore unavailable: " .. tostring(store))
	end

	Players.PlayerRemoving:Connect(function(p)
		handleLeave(p, true)
	end)
end

function ArenaService:Start()
	local ds = Registry.DataService
	if ds then
		if ds.Loaded and ds.Loaded.Connect then
			ds.Loaded:Connect(function(player: Player)
				readPlayerStats(player)
				if not ratingStoreAvailable or #leaderboardCache == 0 then
					leaderboardCache = buildFallbackLeaderboard()
				end
				push(player)
			end)
		end
		if ds.Removing and ds.Removing.Connect then
			ds.Removing:Connect(function(player: Player)
				handleLeave(player, false)
			end)
		end
	end

	for _, p in Players:GetPlayers() do
		readPlayerStats(p)
	end

	task.spawn(function()
		refreshLeaderboard()
		pushLobbyPlayers()
	end)

	-- wait a bit for the map to build its arena, then fall back
	local deadline = os.clock() + 20
	repeat
		discoverArenas()
		if #arenas > 0 then
			break
		end
		task.wait(1)
	until os.clock() > deadline
	if #arenas == 0 then
		addArena(buildFallbackArena(), nil, nil)
		warn("[ArenaService] no workspace.Map.Arena found; using fallback arena pad near the plaza")
	end
	CollectionService:GetInstanceAddedSignal(ZONE_TAG):Connect(function(z)
		if z:IsA("BasePart") then
			addArena(z, nil, nil)
		end
	end)

	-- zone + queue + turn timer + leaderboard refresh loop
	local lastBoardRefresh = os.clock()
	while true do
		task.wait(0.4)
		local now = os.clock()
		if now - lastBoardRefresh >= LEADERBOARD_REFRESH then
			lastBoardRefresh = now
			task.spawn(function()
				refreshLeaderboard()
				pushLobbyPlayers()
			end)
		end
		for _, p in Players:GetPlayers() do
			local st = getState(p)
			if st.Phase == "Out" or st.Phase == "Lobby" or st.Phase == "Queue" then
				local char = p.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local a = root and arenaAt(root.Position)
				if a and st.Phase == "Out" then
					st.Phase = "Lobby"
					st.Arena = a
					push(p)
				elseif not a and st.Phase ~= "Out" then
					removeFromQueue(p)
					st.Phase = "Out"
					st.Arena = nil
					push(p)
				elseif st.Phase == "Queue" and now - st.QueuedAt >= QUEUE_BOT_AFTER then
					removeFromQueue(p)
					notify(p, "No opponent found, a bot steps up!", Color3.fromRGB(150, 80, 255))
					startBattle(p, nil)
				end
			end
		end
		-- turn timers
		local seen = {}
		for _, st in states do
			local b = st.Battle
			if b and not seen[b] and not b.Ended and not b.Resolving then
				seen[b] = true
				local ready = b.A.Choice ~= nil and b.B.Choice ~= nil
				if ready or now >= b.Deadline then
					task.spawn(resolveTurn, b)
				end
			end
		end
	end
end

return ArenaService
