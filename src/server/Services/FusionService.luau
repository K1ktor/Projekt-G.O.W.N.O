-- FusionService: the fusion machine, a base upgrade ("fusion" in BasePlan, built by BaseBuilder L.fusion).
-- Two influencers go in, the lever is pulled, one hybrid comes out (rules, price and income: Config.Fusion).
--
-- Ways in: carry somebody from their stand (TakePrompt, added by InfluencerService when the machine is built) and use a
-- tube, or use an empty tube with empty hands and pick from the list (UI/Fusion).
-- The records never leave data.Influencers before the lever: hands and tubes only remember a uid. Losing the connection,
-- the base or the influencer (stolen, sold, traded) therefore can't lose or copy anybody. Whoever is out earns nothing
-- and returns to the stand after Config.Fusion.ReturnSeconds, so the machine is no safe against thieves.
--   Remote FusionAction: client -> server ("Put", side: "A"|"B", uid)
--                        server -> client ("Pick", side, uid in the other tube?) = open the list
--   Remote FusionShow:   server -> all ({ UserId, Machine, At (server time), A, B, Result = { Id, Mutation, ... } })
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local FusionScene = require(ReplicatedStorage.Shared.FusionScene)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Vacations = require(ReplicatedStorage.Shared.Vacations)

local FusionService = {}

local TICK = 0.5
local REACH = 24 -- studs from the machine for picking from the list
local ORANGE = Color3.fromRGB(255, 170, 40)

type Held = { Uid: string, Since: number, Model: Model? }
type State = {
	Hand: Held?,
	Tubes: { [string]: Held },
	Busy: boolean, -- the show is running
	Child: string?, -- uid of the hybrid during the show
	Last: number,
	Machine: Model?,
}
local states: { [Player]: State } = {}

local function call(service: string, fn: string, ...: any): any
	local svc = Registry[service]
	if not svc or type(svc[fn]) ~= "function" then
		return nil
	end
	local ok, a, b = pcall(svc[fn], ...)
	if not ok then
		warn(string.format("[FusionService] %s.%s failed: %s", service, fn, tostring(a)))
		return nil
	end
	return a, b
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, text, color or ORANGE, 4)
end

local function getData(player: Player): any
	local data = call("DataService", "Get", player)
	return if type(data) == "table" and type(data.Influencers) == "table" then data else nil
end

local function machineOf(player: Player): Model?
	local plot = call("PlotService", "GetPlot", player)
	local tycoon = plot and plot:FindFirstChild("Tycoon")
	local owned = tycoon and tycoon:FindFirstChild("Owned")
	return owned and owned:FindFirstChild("Base_" .. Config.Fusion.Upgrade .. "_1")
end

local function rootOf(player: Player): (BasePart?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 or char:GetAttribute("Knocked") then
		return nil, nil
	end
	return char:FindFirstChild("HumanoidRootPart") :: BasePart?, char:FindFirstChild("Head") :: BasePart?
end

local function drop(held: Held?)
	if held and held.Model then
		held.Model:Destroy()
	end
end

-- tells InfluencerService who is off their stand
local function publish(player: Player, st: State)
	local away: { [string]: boolean } = {}
	if st.Hand then
		away[st.Hand.Uid] = true
	end
	for _, held in st.Tubes do
		away[held.Uid] = true
	end
	if st.Child then
		away[st.Child] = true
	end
	call("InfluencerService", "SetFusion", player, st.Machine ~= nil, away)
end

----------------------------------------------------------------------
-- The machine in the world
----------------------------------------------------------------------
local function setText(machine: Model, text: string)
	local screen = machine:FindFirstChild("FuseScreen")
	for _, d in if screen then screen:GetDescendants() else {} do
		if d:IsA("TextLabel") then
			d.Text = text
		end
	end
end

local function tubeModel(machine: Model, side: string, rec: any): Model?
	local frame = machine:GetAttribute("MachineCF")
	local model = call("InfluencerService", "BuildInfluencerModel", rec.Id, rec.Mutation, { Copies = rec.Copies })
	if typeof(frame) ~= "CFrame" or typeof(model) ~= "Instance" then
		return nil
	end
	local x = if side == "A" then -FusionScene.TUBE_X else FusionScene.TUBE_X
	model.Name = "Fuse" .. side
	model:PivotTo(frame * CFrame.new(x, FusionScene.FLOOR, 0) * CFrame.Angles(0, math.pi, 0))
	model.Parent = machine
	return model
end

-- prompts, screen and figures follow the state
local function refresh(player: Player, st: State)
	local machine, data = st.Machine, getData(player)
	if not machine or not data then
		return
	end
	local records = {}
	for _, side in { "A", "B" } do
		local held = st.Tubes[side]
		local rec = held and data.Influencers[held.Uid]
		records[side] = rec
		if held and rec and (not held.Model or held.Model.Parent ~= machine) and not st.Busy then
			held.Model = tubeModel(machine, side, rec)
		end
		local prompt = machine:FindFirstChild("FusePrompt" .. side, true) :: ProximityPrompt?
		if prompt then
			prompt.Enabled = not st.Busy
			prompt.ActionText = if rec then "Take out" else "Put influencer in"
			prompt.ObjectText = if rec then Config.Influencers[rec.Id].Name else "Fusion Machine"
		end
	end
	local lever = machine:FindFirstChild("LeverPrompt", true) :: ProximityPrompt?
	local id = if records.A and records.B then Config.FusionId(records.A, records.B) else nil
	if lever then
		lever.Enabled = id ~= nil and not st.Busy
		lever.ObjectText = if id then "Costs $" .. Config.FormatNumber(Config.FusionCost(id)) else ""
	end
	if st.Busy then
		setText(machine, "FUSING...")
	elseif id then
		-- who comes out stays a surprise
		setText(machine, string.format("??? earns $%s/s\nPull the lever: $%s", Config.FormatNumber(Config.Influencers[id].Income), Config.FormatNumber(Config.FusionCost(id))))
	elseif records.A or records.B then
		setText(machine, string.format("%s\n+ ???", Config.Influencers[(records.A or records.B).Id].Name))
	else
		setText(machine, "FUSION MACHINE\nPut in 2 influencers")
	end
end

local function changed(player: Player, st: State)
	publish(player, st)
	refresh(player, st)
end

----------------------------------------------------------------------
-- Hands and tubes
----------------------------------------------------------------------
local function isOut(st: State, uid: string): boolean
	if st.Hand and st.Hand.Uid == uid or st.Child == uid then
		return true
	end
	for _, held in st.Tubes do
		if held.Uid == uid then
			return true
		end
	end
	return false
end

-- the record, when it may go into the machine right now
local function usable(player: Player, uid: any): any
	local data = getData(player)
	local rec = data and type(uid) == "string" and data.Influencers[uid]
	if not rec then
		notify(player, "That influencer is no longer available.")
		return nil
	end
	if Vacations.IsAway(data, uid, os.time()) then
		notify(player, "They are on vacation! Wait until they are back.")
		return nil
	end
	local ok, why = Config.CanFuse(rec)
	if not ok then
		notify(player, why :: string)
		return nil
	end
	if call("TradeService", "IsTrading", player) == true then
		notify(player, "Finish your trade first.")
		return nil
	end
	return rec
end

local function put(player: Player, st: State, side: string, uid: string)
	local data = getData(player)
	local rec = data and data.Influencers[uid]
	local other = st.Tubes[if side == "A" then "B" else "A"]
	local otherRec = other and data and data.Influencers[other.Uid]
	if not rec then
		return
	end
	if otherRec and otherRec.Id == rec.Id then
		notify(player, "Pick two different influencers.")
		return
	end
	drop(st.Hand)
	st.Hand = nil
	player:SetAttribute("CarryingOwn", nil)
	drop(st.Tubes[side])
	st.Tubes[side] = { Uid = uid, Since = os.clock() }
	if other then
		other.Since = os.clock()
	end
	changed(player, st)
end

local function take(player: Player, st: State, uid: any)
	if st.Busy or st.Hand or type(uid) ~= "string" or isOut(st, uid) then
		return
	end
	if player:GetAttribute("CarryingInfluencer") ~= nil or player:GetAttribute("CarryingSwellCrate") ~= nil or (tonumber(player:GetAttribute("CrateCarryCount")) or 0) > 0 then
		notify(player, "Your hands are full!")
		return
	end
	local rec = usable(player, uid)
	local _, head = rootOf(player)
	if not rec or not head then
		return
	end
	local model = call("StealService", "BuildCarryModel", rec, head, player.Character)
	st.Hand = { Uid = uid, Since = os.clock(), Model = model }
	player:SetAttribute("CarryingOwn", true)
	changed(player, st)
end

----------------------------------------------------------------------
-- The lever
----------------------------------------------------------------------
local function pull(player: Player, st: State)
	local a, b = st.Tubes.A, st.Tubes.B
	local machine = st.Machine
	if st.Busy or not a or not b or not machine or a.Uid == b.Uid then
		return
	end
	local recA = usable(player, a.Uid)
	local recB = recA and usable(player, b.Uid)
	local data = getData(player)
	if not recA or not recB or not data then
		return
	end
	local id, why = Config.FusionId(recA, recB)
	if not id then
		notify(player, why :: string)
		return
	end
	local cost = Config.FusionCost(id)
	if call("DataService", "SpendCash", player, cost) ~= true then
		notify(player, string.format("You need $%s to fuse these two.", Config.FormatNumber(cost)))
		return
	end
	-- from here to AddInfluencer nothing yields: both leave and the hybrid arrives in one step
	call("InfluencerService", "RemoveInfluencer", player, a.Uid)
	call("InfluencerService", "RemoveInfluencer", player, b.Uid)
	local record, info = call("InfluencerService", "AddInfluencer", player, id, "Normal", { Quiet = true })
	if type(record) ~= "table" then
		-- can't happen (id and data were checked above); give everything back
		warn("[FusionService] hybrid " .. id .. " failed for " .. player.Name)
		data.Influencers[recA.Uid], data.Influencers[recB.Uid] = recA, recB
		call("DataService", "AddCash", player, cost)
		changed(player, st)
		return
	end
	data.Stats = data.Stats or {}
	data.Stats.Fusions = (tonumber(data.Stats.Fusions) or 0) + 1
	drop(a)
	drop(b)
	st.Tubes = {}
	st.Busy = true
	st.Child = record.Uid
	changed(player, st)
	task.spawn(call, "DataService", "SaveNow", player)
	Remotes.Event("FusionShow"):FireAllClients({
		UserId = player.UserId,
		Machine = machine,
		At = Workspace:GetServerTimeNow(),
		A = { Id = recA.Id, Mutation = recA.Mutation },
		B = { Id = recB.Id, Mutation = recB.Mutation },
		Result = {
			Id = id,
			Mutation = "Normal",
			Rarity = Config.Influencers[id].Rarity,
			Copies = Config.SanitizeCopies(record.Copies),
			IsNew = not (type(info) == "table" and info.Duplicate == true),
			Cash = if type(info) == "table" then tonumber(info.OverflowCash) or 0 else 0,
		},
	})
	task.delay(FusionScene.DONE, function()
		if states[player] == st then
			st.Busy = false
			st.Child = nil
			changed(player, st)
			call("NewsService", "Report", "fusion", player, { i = Config.Influencers[id].Name, id = id })
		end
	end)
end

----------------------------------------------------------------------
-- Prompts, remote, tick
----------------------------------------------------------------------
local function ownerOf(prompt: Instance): number?
	local model = prompt:FindFirstAncestorWhichIsA("Model")
	while model and model:GetAttribute("OwnerUserId") == nil do
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	return if model then tonumber(model:GetAttribute("OwnerUserId")) else nil
end

local function onPrompt(prompt: ProximityPrompt, player: Player)
	local name = prompt.Name
	if name ~= "TakePrompt" and name ~= "FusePromptA" and name ~= "FusePromptB" and name ~= "LeverPrompt" then
		return
	end
	local st = states[player]
	if not st or st.Busy or ownerOf(prompt) ~= player.UserId or not rootOf(player) then
		return
	end
	if name == "TakePrompt" then
		local model = prompt:FindFirstAncestorWhichIsA("Model")
		take(player, st, model and model:GetAttribute("Uid"))
	elseif name == "LeverPrompt" then
		pull(player, st)
	else
		local side = string.sub(name, -1)
		if st.Tubes[side] then
			drop(st.Tubes[side])
			st.Tubes[side] = nil
			changed(player, st)
		elseif st.Hand then
			put(player, st, side, st.Hand.Uid)
		else
			local other = st.Tubes[if side == "A" then "B" else "A"]
			Remotes.Event("FusionAction"):FireClient(player, "Pick", side, other and other.Uid)
		end
	end
end

local function onAction(player: Player, action: any, side: any, uid: any)
	local st = states[player]
	if not st or action ~= "Put" or (side ~= "A" and side ~= "B") or type(uid) ~= "string" or #uid > 80 then
		return
	end
	if os.clock() - st.Last < 0.2 then
		return
	end
	st.Last = os.clock()
	local root = rootOf(player)
	local frame = st.Machine and st.Machine:GetAttribute("MachineCF")
	if st.Busy or st.Tubes[side] or not root or typeof(frame) ~= "CFrame" or (root.Position - frame.Position).Magnitude > REACH then
		return
	end
	if isOut(st, uid) or not usable(player, uid) then
		return
	end
	put(player, st, side, uid)
end

local function tick(player: Player, st: State)
	local data = getData(player)
	if not data then
		return
	end
	local machine = machineOf(player)
	local dirty = machine ~= st.Machine
	st.Machine = machine
	-- somebody who is gone, was starred meanwhile or waited too long goes back
	local function stays(held: Held): boolean
		return machine ~= nil and Config.CanFuse(data.Influencers[held.Uid]) and os.clock() - held.Since < Config.Fusion.ReturnSeconds
	end
	for side, held in st.Tubes do
		if not stays(held) then
			drop(held)
			st.Tubes[side] = nil
			dirty = true
		end
	end
	local hand = st.Hand
	if hand then
		local root = rootOf(player)
		if not stays(hand) or not root or player:GetAttribute("CarryingInfluencer") ~= nil or not (hand.Model and hand.Model.Parent) or call("PlotService", "IsInPlot", player, root.Position) ~= true then
			drop(hand)
			st.Hand = nil
			player:SetAttribute("CarryingOwn", nil)
			dirty = true
		end
	end
	if dirty then
		changed(player, st)
	elseif machine and next(st.Tubes) then
		refresh(player, st) -- stars can grow while they wait
	end
end

function FusionService:Init()
	Remotes.Event("FusionAction").OnServerEvent:Connect(onAction)
	ProximityPromptService.PromptTriggered:Connect(onPrompt)
	Players.PlayerRemoving:Connect(function(player: Player)
		local st = states[player]
		states[player] = nil
		if st then
			drop(st.Hand)
			for _, held in st.Tubes do
				drop(held)
			end
		end
	end)
end

function FusionService:Start()
	while true do
		for _, player in Players:GetPlayers() do
			states[player] = states[player] or { Tubes = {}, Busy = false, Last = 0 }
			local ok, err = pcall(tick, player, states[player])
			if not ok then
				warn("[FusionService] tick failed: " .. tostring(err))
			end
		end
		task.wait(TICK)
	end
end

return FusionService
