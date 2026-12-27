-- CrownService: Crown Clash, the server event in the arena opposite the Crate Market.
-- Every Config.CrownClash.Interval seconds a golden crown appears in the middle for Duration seconds.
-- Whoever wears it earns Mult x income; anyone who touches the wearer takes it over.
-- It only works inside the arena: leaving it, dying, sitting in a vehicle or a Domain Clash sends the
-- crown back to the middle. While the event runs everybody in the arena runs at the same speed (the
-- wearer a bit slower), so speed upgrades don't make a wearer impossible to catch.
--
-- The multiplier is applied where money is paid out (InfluencerService income tick) and in the snapshot
-- shown on the HUD, NOT in GetIncomePerSecond: rewards, cash packs and tower prizes are priced from that.
--
-- API (. and :): GetIncomeMult(player) -> number, GetHolder() -> Player?, ForceStart(restart?)
-- Workspace attributes (os.time() based): CrownEndsAt (0 = not running), CrownNextAt.
-- Player attribute: HasCrown (true / nil).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldText = require(ReplicatedStorage.Shared.WorldText)
local CrownArena = require(script.Parent.Parent.IslandDecor.CrownArena)

local CrownService = {}

local C = Config.CrownClash
local STEP = 0.1
local GOLD = Color3.fromRGB(255, 200, 61)
local PINK = Color3.fromRGB(255, 90, 168)

local center: Vector3
local radius = 0
local spot: BasePart
local beacon: BasePart
local statusLabel: TextLabel

local live = false
local forced = false
local holder: Player? = nil
local immuneUntil = 0 -- the wearer can't be touched before this
local crownFreeAt = 0 -- the crown on the stand can't be taken before this
local crown: Model? = nil
local heldFor: { [Player]: number } = {}
local paced: { [Player]: Humanoid } = {} -- players whose walk speed the arena controls

local function call(svcName: string, fnName: string, ...: any): any
	local svc = Registry[svcName]
	local fn = svc and svc[fnName]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, res = pcall(fn, svc, ...)
	return if ok then res else nil
end

local function announce(text: string, color: Color3?)
	Remotes.Event("Announce"):FireAllClients(text, color or GOLD)
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, text, color or GOLD, 4)
end

----------------------------------------------------------------------
-- Players in the arena
----------------------------------------------------------------------
-- root part when the player is alive, on foot and inside the arena
local function fighter(player: Player): (BasePart?, Humanoid?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or hum.SeatPart or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	if player:GetAttribute("InDomainClash") then
		return nil, nil
	end
	local d = root.Position - center
	if d.Y < -6 or d.Y > 45 or Vector3.new(d.X, 0, d.Z).Magnitude > radius + 1 then
		return nil, nil
	end
	return root, hum
end

local function carrying(player: Player): boolean
	return call("StealService", "IsCarrying", player) == true
end

local function unpace(player: Player)
	local hum = paced[player]
	paced[player] = nil
	if hum and hum.Parent and not carrying(player) then
		local ok, walkBonus = pcall(function()
			return (Registry.PlotService.GetSpeedBonus(player))
		end)
		hum.WalkSpeed = Config.Game.NormalWalkSpeed + (if ok and type(walkBonus) == "number" then walkBonus else 0)
	end
end

----------------------------------------------------------------------
-- The crown
----------------------------------------------------------------------
local function clearCrown()
	if crown then
		crown:Destroy()
		crown = nil
	end
end

-- (clients spin it: CrownSpin.client)
local function crownOnStand()
	clearCrown()
	local m = CrownArena.Crown(2)
	m:PivotTo(spot.CFrame)
	m.Parent = spot
	crown = m
end

local function crownOnHead(char: Model)
	clearCrown()
	local head = char:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local m = CrownArena.Crown(1)
	local band = m.PrimaryPart :: BasePart
	m:PivotTo(head.CFrame * CFrame.new(0, head.Size.Y / 2 + 0.35, 0))
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") then
			p.Anchored = false
		end
	end
	local w = Instance.new("WeldConstraint")
	w.Part0 = head
	w.Part1 = band
	w.Parent = band
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = GOLD
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = char
	hl.Parent = m
	m.Parent = char
	crown = m
end

local function setHolder(player: Player?)
	local old = holder
	holder = player
	if old then
		old:SetAttribute("HasCrown", nil)
		call("DataService", "QueuePush", old)
	end
	if player then
		player:SetAttribute("HasCrown", true)
		call("DataService", "QueuePush", player)
	end
end

local function give(player: Player, root: BasePart, now: number)
	local old = holder
	setHolder(player)
	call("StatsService", "Add", player, "CrownGrabs")
	immuneUntil = now + C.StealImmunity
	crownOnHead(player.Character :: Model)
	Sounds.PlayAt(if old then "StealGrab" else "LootPickup", root.Position)
	notify(player, string.format("👑 You have the crown! x%d cash. RUN!", C.Mult))
	if old then
		notify(old, "👑 " .. player.DisplayName .. " took your crown! Touch them to get it back.", PINK)
	end
end

local function returnCrown(now: number)
	local old = holder
	setHolder(nil)
	crownFreeAt = now + C.ReturnDelay
	crownOnStand()
	if old and old.Parent == Players then
		notify(old, "👑 You lost the crown! It only works inside the arena, on foot.", PINK)
	end
end

----------------------------------------------------------------------
-- Event
----------------------------------------------------------------------
local function step(now: number, dt: number)
	local roots: { [Player]: BasePart } = {}
	for _, p in Players:GetPlayers() do
		local root, hum = fighter(p)
		local busy = root ~= nil and carrying(p) -- hands full of loot: keeps the thief's own speed, no crown
		if root and hum and not busy then
			call("MountService", "Dismount", p) -- everybody runs on their own feet here
			roots[p] = root
			if paced[p] ~= hum then
				paced[p] = hum
			end
			local speed = if p == holder then C.HolderSpeed else C.RunSpeed
			if hum.WalkSpeed ~= speed then
				hum.WalkSpeed = speed
			end
		elseif paced[p] then
			unpace(p)
		end
	end

	local king = holder
	local from: Vector3
	if king then
		local root = roots[king]
		if not root then
			returnCrown(now)
			return
		end
		heldFor[king] = (heldFor[king] or 0) + dt
		if now < immuneUntil then
			return
		end
		from = root.Position
	else
		if now < crownFreeAt then
			return
		end
		from = spot.Position
	end

	-- the closest player who touches the wearer (or reaches the stand)
	local best: Player? = nil
	local bestDist = if king then C.TouchRadius else C.StandRadius
	for p, root in roots do
		if p ~= king and not (p.Character :: Model):GetAttribute("Knocked") then
			local d = root.Position - from
			local flat = Vector3.new(d.X, 0, d.Z).Magnitude
			if math.abs(d.Y) < 7 and flat <= bestDist then
				best, bestDist = p, flat
			end
		end
	end
	if best then
		give(best, roots[best], now)
	end
end

local function setStatus(text: string)
	if statusLabel.Text ~= text then
		statusLabel.Text = text
	end
end

local function clock(sec: number): string
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

local function runEvent()
	local endsAt = os.time() + C.Duration
	live = true
	heldFor = {}
	crownFreeAt = 0
	Workspace:SetAttribute("CrownEndsAt", endsAt)
	beacon.Transparency = 0.6
	crownOnStand()
	announce(string.format("👑 CROWN CLASH! Grab the crown in the arena opposite the Crate Market: x%d cash while you wear it!", C.Mult))
	Sounds.PlayAt("TitleUnlock", spot.Position)

	local last = os.clock()
	while os.time() < endsAt and not forced do
		local now = os.clock()
		local ok, err = pcall(step, now, now - last)
		last = now
		if not ok then
			warn("[CrownService] " .. tostring(err))
		end
		setStatus(string.format("👑 %s\n%s", if holder then string.upper(holder.DisplayName) .. " IS KING, TOUCH TO STEAL!" else ("GRAB THE CROWN: x%d CASH!"):format(C.Mult), clock(endsAt - os.time())))
		task.wait(STEP)
	end

	live = false
	setHolder(nil)
	clearCrown()
	beacon.Transparency = 1
	Workspace:SetAttribute("CrownEndsAt", 0)
	for p in table.clone(paced) do
		unpace(p)
	end
	local best: Player? = nil
	for p, t in heldFor do
		if p.Parent == Players and (not best or t > heldFor[best]) then
			best = p
		end
	end
	if best then
		announce(string.format("👑 Crown Clash over! %s wore the crown the longest: %d seconds.", best.DisplayName, math.floor(heldFor[best] + 0.5)))
	end
	heldFor = {}
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
function CrownService.GetHolder(...: any): Player?
	return holder
end

function CrownService.GetIncomeMult(...: any): number
	local a, b = ...
	local player = if a == CrownService then b else a
	return if live and holder ~= nil and player == holder then C.Mult else 1
end

-- starts within half a second; a clash that is already on goes on, unless restart (dev console)
function CrownService.ForceStart(a: any, b: any)
	local restart = if a == CrownService then b else a
	if not live or restart == true then
		forced = true
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function CrownService:Init()
	Workspace:SetAttribute("CrownEndsAt", 0)
	Players.PlayerRemoving:Connect(function(player)
		paced[player] = nil
		heldFor[player] = nil
		if holder == player then
			setHolder(nil)
			crownFreeAt = os.clock() + C.ReturnDelay
			if live then
				crownOnStand()
			end
		end
	end)
end

function CrownService:Start()
	local map = Workspace:WaitForChild("Map", 30)
	local arena = map and map:FindFirstChild("CrownArena", true)
	if not arena then
		warn("[CrownService] CrownArena missing on the map")
		return
	end
	center = arena:GetAttribute("Center")
	radius = arena:GetAttribute("Radius")
	spot = arena:FindFirstChild("CrownSpot") :: BasePart
	beacon = arena:FindFirstChild("Beacon") :: BasePart

	local bb = Instance.new("BillboardGui")
	bb.Name = "CrownStatus"
	bb.Size = UDim2.fromScale(26, 8)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 11, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 170
	WorldText.Label(bb, WorldText.Priority.Event)
	bb.Adornee = spot
	statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.fromScale(1, 1)
	statusLabel.BackgroundTransparency = 1
	statusLabel.TextScaled = true
	statusLabel.Font = Enum.Font.FredokaOne
	statusLabel.TextColor3 = GOLD
	statusLabel.Text = ""
	statusLabel.Parent = bb
	local st = Instance.new("UIStroke")
	st.Thickness = 3
	st.Color = Color3.fromRGB(60, 30, 0)
	st.Parent = statusLabel
	bb.Parent = spot

	local nextAt = os.time() + C.FirstDelay
	while true do
		Workspace:SetAttribute("CrownNextAt", nextAt)
		local warned = false
		-- never at the same time as the server boss (BossService)
		while os.time() < nextAt and not forced do
			if Workspace:GetAttribute("BossActive") and nextAt - os.time() <= C.Warning then
				nextAt = os.time() + C.Warning + 1 -- after the fight there is still time to warn and to walk over
				Workspace:SetAttribute("CrownNextAt", nextAt)
				warned = false
			end
			local left = nextAt - os.time()
			if left <= C.Warning and not warned then
				warned = true
				Remotes.Event("Notify"):FireAllClients(string.format("👑 Crown Clash starts in %d seconds, opposite the Crate Market!", left), GOLD, 5, true)
			end
			setStatus("👑 NEXT CROWN CLASH\n" .. clock(left))
			task.wait(0.5)
		end
		nextAt = os.time() + C.Interval
		forced = false
		if #Players:GetPlayers() > 0 then
			runEvent()
		end
	end
end

return CrownService
