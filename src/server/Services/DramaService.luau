--!nonstrict
-- DramaService: now and then two influencers in the owner's base fight about something silly and the owner may settle it.
-- Numbers and texts: Shared/Dramas. Bubbles and card: UI/Drama.
--
-- Flow: player attribute DramaNextAt (os.time) = when the next one may start. From then on the client sends
-- DramaAction("Ready") in a calm moment in the player's own base. The server checks time, place, tutorial and big
-- events, picks two influencers standing close to each other and starts. The dice for the choice are only here.
-- Remotes: DramaAction (client -> server): "Ready" | "Pick", choice | "Skip"
--          DramaState (server -> client): { Phase = "Start", Drama, A, B, Until } | { Phase = "Result", Choice, Good, Reward, Tip? }
--          | { Phase = "Over" }  (A, B = { Uid, Id, Mutation }, Reward = "Buzz" | "Tip" | "Cloud")
-- API (. and :): GetIncomeMult(player) -> number     income tick and snapshot only, like the crown
--                ForceStart(player) -> boolean       dev console: right now, also in the middle of another drama
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Chatter = require(ReplicatedStorage.Shared.InfluencerChatter)
local Dramas = require(ReplicatedStorage.Shared.Dramas)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DramaService = {}

type Star = { Uid: string, Id: string, Mutation: string, Pos: Vector3 }
type Live = { Drama: number }

local live: { [Player]: Live } = {}
local nextAt: { [Player]: number } = {}
local ignored: { [Player]: number } = {}
local buzzUntil: { [Player]: number } = {}
local decks: { [Player]: { number } } = {} -- dramas not seen yet, so nothing repeats before all were shown
local rng = Random.new()

local function strip(...: any): ...any
	if (...) == DramaService then
		return select(2, ...)
	end
	return ...
end

local function call(service: string, fn: string, ...: any): any
	local svc = Registry[service]
	if type(svc) ~= "table" or type(svc[fn]) ~= "function" then
		return nil
	end
	local ok, res = pcall(svc[fn], ...)
	if not ok then
		warn(string.format("[DramaService] %s.%s failed: %s", service, fn, tostring(res)))
		return nil
	end
	return res
end

local function send(player: Player, state: any)
	Remotes.Event("DramaState"):FireClient(player, state)
end

local function schedule(player: Player, seconds: number)
	nextAt[player] = os.time() + math.floor(seconds)
	player:SetAttribute("DramaNextAt", nextAt[player])
end

local function rest(player: Player)
	local longer = math.min(1 + (ignored[player] or 0), Dramas.IgnoredMax)
	schedule(player, rng:NextInteger(Dramas.IntervalMin, Dramas.IntervalMax) * longer)
end

-- everybody is busy with something bigger
local function bigEvent(): boolean
	local now = os.time()
	if Workspace:GetAttribute("BossActive") or (Workspace:GetAttribute("CrownEndsAt") or 0) > now or (Workspace:GetAttribute("LiveEventEndAt") or 0) > now then
		return true
	end
	local newYear = Workspace:GetAttribute("NewYearAt")
	return type(newYear) == "number" and math.abs(newYear - now) < 300
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- the player's influencers that stand in their own base (not on a crew stage, not in the fusion machine)
local function stars(player: Player): { Star }
	local plot = call("PlotService", "GetPlot", player)
	local folder = plot and plot:FindFirstChild("Influencers")
	local records = {}
	for _, rec in call("InfluencerService", "GetPlaced", player) or {} do
		records[rec.Uid] = rec
	end
	local out: { Star } = {}
	for _, m in if folder then folder:GetChildren() else {} do
		local rec = records[m:GetAttribute("Uid")]
		if rec and not Chatter.Silent[rec.Id] then
			table.insert(out, { Uid = rec.Uid, Id = rec.Id, Mutation = rec.Mutation or "Normal", Pos = m:GetPivot().Position })
		end
	end
	return out
end

-- two different characters close to each other, the first one close to `from`
local function pickPair(player: Player, from: Vector3, anywhere: boolean?): (Star?, Star?)
	local all = stars(player)
	local pairsFound: { { Star } } = {}
	for _, a in all do
		if anywhere or (a.Pos - from).Magnitude <= Dramas.Near then
			for _, b in all do
				if b.Id ~= a.Id and (anywhere or (b.Pos - a.Pos).Magnitude <= Dramas.PairReach) then
					table.insert(pairsFound, { a, b })
				end
			end
		end
	end
	local pair = if #pairsFound > 0 then pairsFound[rng:NextInteger(1, #pairsFound)] else nil
	if pair then
		return pair[1], pair[2]
	end
	return nil, nil
end

local function nextDrama(player: Player): number
	local deck = decks[player]
	if not deck or #deck == 0 then
		deck = {}
		for i in Dramas.List do
			deck[i] = i
		end
		decks[player] = deck
	end
	return table.remove(deck, rng:NextInteger(1, #deck)) :: number
end

local function over(player: Player, state: any)
	live[player] = nil
	rest(player)
	send(player, state)
end

local function start(player: Player, a: Star, b: Star)
	local d: Live = { Drama = nextDrama(player) }
	live[player] = d
	local function who(s: Star)
		return { Uid = s.Uid, Id = s.Id, Mutation = s.Mutation }
	end
	send(player, { Phase = "Start", Drama = d.Drama, A = who(a), B = who(b), Until = os.time() + Dramas.Seconds })
	task.delay(Dramas.Seconds + 2, function() -- a little later than the clock on the card
		if live[player] == d then
			ignored[player] = (ignored[player] or 0) + 1
			over(player, { Phase = "Over" })
		end
	end)
end

local function ready(player: Player)
	local at = nextAt[player]
	if live[player] or not Dramas.Enabled or not at or os.time() < at then
		return
	end
	schedule(player, Dramas.Retry) -- whatever is wrong now: try again later
	local sponsorAt = player:GetAttribute("SponsorNextAt")
	if bigEvent() or (type(sponsorAt) == "number" and sponsorAt - os.time() < Dramas.SponsorGap) then
		return
	end
	local root = rootOf(player)
	if not root or call("RewardService", "GetTutorialStep", player) ~= nil or call("PlotService", "IsInPlot", player, root.Position) ~= true then
		return
	end
	local a, b = pickPair(player, root.Position)
	if a and b then
		start(player, a, b)
	end
end

local function pick(player: Player, d: Live, choice: any)
	local drama = Dramas.List[d.Drama]
	if type(choice) ~= "number" or not drama.Choices[choice] then
		return
	end
	ignored[player] = nil
	call("StatsService", "Add", player, "DramasSettled")
	local good = rng:NextNumber() < Dramas.GoodChance
	local reward, tip = "Cloud", nil
	if good and rng:NextNumber() < Dramas.TipChance then
		reward, tip = "Tip", Dramas.Tip(tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0)
	elseif good then
		reward = "Buzz"
		buzzUntil[player] = os.time() + Dramas.BuzzSeconds
	end
	over(player, { Phase = "Result", Drama = d.Drama, Choice = choice, Good = good, Reward = reward, Tip = tip })
	if tip then
		call("DataService", "AddCash", player, tip)
	end
end

local function onAction(player: Player, action: any, choice: any)
	local d = live[player]
	if action == "Ready" then
		ready(player)
	elseif d and action == "Pick" then
		pick(player, d, choice)
	elseif d and action == "Skip" then
		ignored[player] = (ignored[player] or 0) + 1
		over(player, { Phase = "Over" })
	end
end

function DramaService.GetIncomeMult(...: any): number
	local player = strip(...)
	return if (buzzUntil[player] or 0) > os.time() then Dramas.BuzzMult else 1
end

function DramaService.ForceStart(...: any): boolean
	local player = strip(...)
	local root = rootOf(player)
	if not root then
		return false
	end
	local a, b = pickPair(player, root.Position)
	if not a then
		a, b = pickPair(player, root.Position, true)
	end
	if not a or not b then
		return false
	end
	start(player, a, b)
	return true
end

function DramaService:Init()
	Remotes.Event("DramaAction").OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player: Player)
		live[player], nextAt[player], ignored[player], buzzUntil[player], decks[player] = nil, nil, nil, nil, nil
	end)
end

function DramaService:Start()
	if not Dramas.Enabled then
		return
	end
	local function joined(player: Player)
		if not nextAt[player] then
			schedule(player, Dramas.FirstAfter)
		end
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		joined(player)
	end
end

return DramaService
