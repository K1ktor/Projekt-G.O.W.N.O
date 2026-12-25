--!nonstrict
-- SponsorService: phone calls from brands with haggling. Numbers and texts: Shared/Sponsors, UI: UI/SponsorPhone.
--
-- Flow: player attribute SponsorNextAt (os.time) = when the next call may come. From then on the client asks for it
-- with SponsorAction("Ready") as soon as the player has a calm moment (no open window, crate scene, run, theft...),
-- the server checks the time and rings. Offers and the dice live only here.
-- Remotes: SponsorAction (client -> server): "Ready" | "Answer" | "Decline" | "Take" | "More", step
--          SponsorCall (server -> client): { Phase = "Ring"|"Talk"|"Deal"|"HungUp"|"End", ... } (see send)
-- API: SponsorService.ForceCall(player) -> boolean   -- dev console: rings right now, also in the middle of another call
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sponsors = require(ReplicatedStorage.Shared.Sponsors)

local SponsorService = {}

local MORE_GAP = 0.4 -- s between two MORE! (double taps)

type Call = { Phase: string, InfluencerId: string, Mutation: string, Brand: number, First: number, Step: number, Until: number, MoreAt: number }

local calls: { [Player]: Call } = {}
local nextAt: { [Player]: number } = {}
local lastBrand: { [Player]: number } = {}
local rng = Random.new()

local function call(service: string, fn: string, ...: any): any
	local svc = Registry[service]
	if type(svc) ~= "table" or type(svc[fn]) ~= "function" then
		return nil
	end
	local ok, res = pcall(svc[fn], ...)
	if not ok then
		warn(string.format("[SponsorService] %s.%s failed: %s", service, fn, tostring(res)))
		return nil
	end
	return res
end

local function schedule(player: Player, seconds: number)
	nextAt[player] = os.time() + math.floor(seconds)
	player:SetAttribute("SponsorNextAt", nextAt[player])
end

local function send(player: Player, phase: string, c: Call)
	local nextStep = Sponsors.Steps[c.Step + 1]
	Remotes.Event("SponsorCall"):FireClient(player, {
		Phase = phase,
		InfluencerId = c.InfluencerId,
		Mutation = c.Mutation,
		Brand = c.Brand,
		Step = c.Step,
		Offer = Sponsors.Offer(c.First, c.Step),
		Next = if nextStep then Sponsors.Offer(c.First, c.Step + 1) else nil,
		Risk = if nextStep then nextStep.Risk else nil,
		Until = c.Until,
	})
end

local function finish(player: Player, c: Call, phase: string)
	calls[player] = nil
	schedule(player, rng:NextInteger(Sponsors.IntervalMin, Sponsors.IntervalMax))
	send(player, phase, c)
end

local function take(player: Player, c: Call)
	local amount = Sponsors.Offer(c.First, c.Step)
	finish(player, c, "Deal")
	call("DataService", "AddCash", player, amount)
end

-- runs `fn` when the current phase of this call times out
local function expire(player: Player, c: Call, seconds: number, fn: () -> ())
	c.Until = os.time() + seconds
	local phase = c.Phase
	task.delay(seconds, function()
		if calls[player] == c and c.Phase == phase then
			fn()
		end
	end)
end

local function ring(player: Player): boolean
	if calls[player] or not Sponsors.Enabled then
		return false
	end
	local placed = call("InfluencerService", "GetPlaced", player)
	if type(placed) ~= "table" or #placed == 0 or call("RewardService", "GetTutorialStep", player) ~= nil then
		return false
	end
	local rec = placed[rng:NextInteger(1, #placed)]
	local other = placed[rng:NextInteger(1, #placed)]
	local function order(r: any): number
		local inf = Config.Influencers[r.Id]
		local rarity = inf and Config.Rarities[inf.Rarity]
		return if rarity then rarity.Order else 0
	end
	if order(other) > order(rec) then -- the better one of two: brands like stars
		rec = other
	end
	local inf = Config.Influencers[rec.Id]
	if not inf then
		return false
	end
	local brand = rng:NextInteger(1, #Sponsors.Brands)
	if brand == lastBrand[player] then
		brand = brand % #Sponsors.Brands + 1
	end
	lastBrand[player] = brand
	local income = tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local c: Call = {
		Phase = "Ring",
		InfluencerId = rec.Id,
		Mutation = rec.Mutation or "Normal",
		Brand = brand,
		First = Sponsors.First(income, inf.Rarity),
		Step = 1,
		Until = 0,
		MoreAt = 0,
	}
	calls[player] = c
	expire(player, c, Sponsors.RingSeconds, function()
		finish(player, c, "End")
	end)
	send(player, "Ring", c)
	return true
end

local function onAction(player: Player, action: any, step: any)
	local c = calls[player]
	if action == "Ready" then
		local at = nextAt[player]
		if not c and at and os.time() >= at then
			schedule(player, 15) -- nobody to call about yet: try again later
			ring(player)
		end
		return
	end
	if not c then
		return
	end
	if c.Phase == "Ring" then
		if action == "Answer" then
			c.Phase = "Talk"
			expire(player, c, Sponsors.TalkSeconds, function()
				take(player, c)
			end)
			send(player, "Talk", c)
		elseif action == "Decline" then
			finish(player, c, "End")
		end
	elseif action == "Take" then
		take(player, c)
	elseif action == "More" and step == c.Step and Sponsors.Steps[c.Step + 1] and os.clock() - c.MoreAt >= MORE_GAP then
		c.MoreAt = os.clock()
		if rng:NextNumber() < Sponsors.Steps[c.Step + 1].Risk then
			finish(player, c, "HungUp")
		else
			c.Step += 1
			send(player, "Talk", c)
		end
	end
end

function SponsorService.ForceCall(...: any): boolean
	local args = { ... }
	local player = if args[1] == SponsorService then args[2] else args[1]
	local old = calls[player]
	calls[player] = nil
	if ring(player) then
		return true
	end
	calls[player] = old
	return false
end

function SponsorService:Init()
	Remotes.Event("SponsorAction").OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player: Player)
		calls[player], nextAt[player], lastBrand[player] = nil, nil, nil
	end)
end

function SponsorService:Start()
	if not Sponsors.Enabled then
		return
	end
	local function joined(player: Player)
		if not nextAt[player] then
			schedule(player, Sponsors.FirstAfter)
		end
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		joined(player)
	end
end

return SponsorService
