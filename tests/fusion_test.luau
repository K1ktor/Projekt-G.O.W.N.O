-- Fusion machine: hybrid ids, names, income and price (Config.Fusion), the show (FusionScene) and the server flow with
-- the real Add/RemoveInfluencer. Run from the repo root: lune run tests/fusion_test
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local cache = {}
local function source(path: string, env: any): any
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end
local function load(name: string): any
	if cache[name] == nil then
		cache[name] = source("src/shared/" .. name .. ".luau", {
			Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame,
			script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) },
			require = load,
		})
	end
	return cache[name]
end
local Config = load("Config")
local Scene = load("FusionScene")
local BasePlan = load("BasePlan")

local failed = false
local function check(ok: any, msg: string)
	print((if ok then "ok   " else "FAIL ") .. msg)
	failed = failed or not ok
end
local function rec(id: string, mutation: string?, copies: number?, favorite: boolean?): any
	return { Uid = "u_" .. id, Id = id, Mutation = mutation or "Normal", Copies = copies or 1, Favorite = favorite }
end
local function income(r: any): number
	for _, m in Config.Mutations do
		if m.Name == r.Mutation then
			return Config.Influencers[r.Id].Income * m.Mult * Config.StarMult(r.Copies)
		end
	end
	error("no mutation " .. r.Mutation)
end

----------------------------------------------------------------------
-- every pair of characters
----------------------------------------------------------------------
local normal = {}
for _, inf in Config.InfluencerList do
	if not inf.Limited then
		table.insert(normal, inf)
	end
end
local BAD = { "nigg", "nigr", "fag", "rape", "cum", "tits", "cock", "dick", "slut", "cunt", "nazi", "fuck", "shit", "porn", "penis", "whore", "bitch", "retard", "pedo", "homo" }
local pairsTested, noId, dirty, wrongIncome, longest = 0, 0, {}, 0, ""
for i = 1, #normal do
	for j = i + 1, #normal do
		local a, b = normal[i], normal[j]
		pairsTested += 1
		local id = Config.FusionId(rec(a.Id), rec(b.Id))
		local h = id and Config.Influencers[id]
		if not h then
			noId += 1
			continue
		end
		if h.Income < (a.Income + b.Income) * Config.Fusion.Bonus or h.Income > (a.Income + b.Income) * Config.Fusion.Bonus + 1 then
			wrongIncome += 1
		end
		if #h.Name > #longest then
			longest = h.Name
		end
		local flat, fa, fb = h.Name:lower():gsub("%A", ""), a.Name:lower():gsub("%A", ""), b.Name:lower():gsub("%A", "")
		for _, w in BAD do
			if flat:find(w, 1, true) and not fa:find(w, 1, true) and not fb:find(w, 1, true) then
				table.insert(dirty, h.Name)
			end
		end
		if h.Name == a.Name or h.Name == b.Name then
			table.insert(dirty, h.Name .. " (a parent's name)")
		end
	end
end
check(pairsTested > 19_000 and noId == 0, string.format("%d pairs all give a hybrid", pairsTested))
check(#dirty == 0, "no ugly names " .. table.concat(dirty, ", "))
check(wrongIncome == 0, "every hybrid earns both parents x " .. Config.Fusion.Bonus)
print("     longest name: " .. longest)

----------------------------------------------------------------------
-- ids and guards
----------------------------------------------------------------------
local A, B = normal[5].Id, normal[120].Id
local gold = rec(A, "Gold", 5)
local id = Config.FusionId(gold, rec(B))
check(id == Config.FusionId(rec(B), gold), "the order doesn't matter")
check(Config.Influencers[id].Income == math.ceil((income(gold) + income(rec(B))) * Config.Fusion.Bonus), "mutation and stars count")
check(Config.Influencers[id].Glow == "Gold", "the look keeps the better mutation")
check(Config.FusionCost(id) == Config.Influencers[id].Income * Config.Fusion.CostSeconds, "price")
local best = 0
for _, inf in normal do
	best = math.max(best, #inf.Id)
end
check(best * 2 + 12 < 80, "ids stay short")
check(Config.FusionId(rec(A), rec(A, "Gold")) == nil, "same character twice is refused")
check(Config.FusionId(rec(A, nil, 1, true), rec(B)) == nil, "favorites are refused")
check(Config.FusionId(rec("captain_clout"), rec(B)) == nil, "Battle Pass influencers are refused")
check(Config.FusionId(rec(id), rec(B)) == nil, "hybrids are refused")
for _, bad in { "fuse:", "fuse:a.11+b.11", "fuse:" .. A .. ".11", "fuse:" .. A .. ".11+" .. A .. ".21", "fuse:" .. A .. ".91+" .. B .. ".11", "fuse:" .. A .. ".10+" .. B .. ".11", "fuse:" .. A .. ".19+" .. B .. ".11", "fuse:captain_clout.11+" .. B .. ".11", id .. "+" .. id } do
	check(Config.Influencers[bad] == nil, "broken id gives nothing: " .. bad)
end
check(#Config.InfluencerList == #normal, "hybrids don't join the list")

----------------------------------------------------------------------
-- the show
----------------------------------------------------------------------
for _, side in { -1, 1 } do
	local start, last = Scene.Parent(0, side), Scene.Parent(Scene.MIX, side)
	check(start.Scale == 1 and start.Position == roblox.Vector3.new(side * Scene.TUBE_X, Scene.FLOOR, 0), "parent starts in its tube")
	check(last.Scale < 0.2 and math.abs(last.Position.X) < 0.01, "parent ends small in the chamber")
	check(Scene.Parent(Scene.BOOM, side) == nil, "parent is gone before the boom")
end
check(Scene.Child(Scene.BOOM - 0.01) == nil and math.abs(Scene.Child(Scene.CARD).Scale - 1) < 1e-6, "hybrid grows after the boom")
check(math.abs(Scene.Lever(Scene.DONE)) < 0.01 and math.abs(Scene.Lever(1) - 100) < 0.01, "lever goes down and back")
check(BasePlan.ById[Config.Fusion.Upgrade] ~= nil and BasePlan.Describe("fusion", 1) ~= "", "the base sells the machine")
print("     price of the machine: $" .. Config.FormatNumber(BasePlan.Price("fusion", 1)))

----------------------------------------------------------------------
-- server flow
----------------------------------------------------------------------
local function noop() end
local data: any = nil
local uids = 0
local src = fs.readFile("src/server/Services/InfluencerService.luau")
local function cut(from: string, to: string): string
	local a = assert(string.find(src, from, 1, true), from)
	return string.sub(src, a, assert(string.find(src, to, a, true), to) - 1)
end
local mults = {}
for _, m in Config.Mutations do
	mults[m.Name] = m
end
local ISV = luau.load("local InfluencerService = {}\ntype Record = any\n" .. cut("-- Rekord tego samego influencera", "-- Gotowy rekord") .. cut("function InfluencerService.RemoveInfluencer", "-- Zabiera kopie z wielu") .. "\nreturn InfluencerService", {
	debugName = "InfluencerService",
	injectGlobals = true,
	environment = {
		Config = Config, Vacations = load("Vacations"), MUTATIONS = mults, plotModels = {}, cancelTweens = noop, afterChange = noop, discover = noop, notify = noop,
		mutationOf = function(n) return mults[n] end,
		strip = function(...) return ... end,
		getData = function() return data end,
		svcCall = function(_, fn)
			uids += 1
			return fn == "NewUid", "new" .. uids
		end,
	},
})()
local away: any = {}
function ISV.SetFusion(_, on, list)
	away = list
	ISV.Enabled = on
end

local clock, trading, delayed, sent = 100, false, {}, {}
local onPrompt, onAction
local machine: any = { Attr = { OwnerUserId = 1, MachineCF = roblox.CFrame.new() } }
function machine:GetAttribute(k) return self.Attr[k] end
function machine:FindFirstChild() return nil end
function machine:FindFirstAncestorWhichIsA() return nil end
local owned = { FindFirstChild = function(_, n) return if n == "Base_fusion_1" then machine.Built else nil end }
machine.Built = machine
local plot = { FindFirstChild = function() return { FindFirstChild = function() return owned end } end }
local root = { Position = roblox.Vector3.new(3, 3, 5) }
local char: any = { Knocked = false }
function char:FindFirstChildOfClass() return { Health = 100 } end
function char:GetAttribute(k) return self[k] end
function char:FindFirstChild(n) return if n == "Head" then {} else root end
local players: any = { PlayerRemoving = { Connect = noop } }
local plr: any = { Name = "T", UserId = 1, Character = char, Attr = {} }
function plr:GetAttribute(k) return self.Attr[k] end
function plr:SetAttribute(k, v) self.Attr[k] = v end
function players:GetPlayers() return { plr } end
local dataService = {
	Get = function() return data end,
	SaveNow = noop,
	SpendCash = function(_, n)
		if data.Cash < n then
			return false
		end
		data.Cash -= n
		return true
	end,
	AddCash = function(_, n) data.Cash += n end,
}
local modules: any = {
	Registry = {
		InfluencerService = ISV, DataService = dataService,
		TradeService = { IsTrading = function() return trading end },
		PlotService = { GetPlot = function() return plot end, IsInPlot = function() return true end },
		StealService = { BuildCarryModel = function() return { Parent = true, Destroy = noop } end },
	},
	Config = Config, FusionScene = Scene, Vacations = load("Vacations"),
	Remotes = { Event = function(n)
		return {
			OnServerEvent = { Connect = function(_, fn) onAction = fn end },
			FireClient = function(_, _, ...) sent[n] = { ... } end,
			FireAllClients = function(_, info) sent[n] = info end,
		}
	end },
}
local STOP = "one round"
local names = setmetatable({}, { __index = function(_, k) return k end })
local svc = source("src/server/Services/FusionService.luau", {
	game = { GetService = function(_, n)
		return if n == "Players" then players
			elseif n == "ProximityPromptService" then { PromptTriggered = { Connect = function(_, fn) onPrompt = fn end } }
			elseif n == "Workspace" then { GetServerTimeNow = function() return clock end }
			else { Shared = names }
	end },
	script = { Parent = { Parent = names } },
	require = function(n) return modules[n] end,
	Color3 = roblox.Color3, CFrame = roblox.CFrame, Vector3 = roblox.Vector3,
	os = { clock = function() return clock end, time = os.time },
	warn = function(...)
		print("WARN", ...)
		failed = true
	end,
	task = {
		spawn = function(f, ...) f(...) end,
		delay = function(_, f) table.insert(delayed, f) end,
		wait = function() error(STOP) end,
	},
})
svc:Init()
local function round() -- one tick for everybody
	clock += 0.5
	local ok, err = pcall(svc.Start, svc)
	assert(not ok and string.find(tostring(err), STOP), err)
end
local function press(name: string, uid: string?)
	local model = { GetAttribute = function(_, k) return if k == "Uid" then uid elseif k == "OwnerUserId" then 1 else nil end }
	onPrompt({ Name = name, FindFirstAncestorWhichIsA = function() return if uid then model else machine end }, plr)
	clock += 1
end
local function reset(cash: number)
	data = { Cash = cash, Influencers = { a = rec(A, "Gold", 5), b = rec(B), c = rec(normal[50].Id, nil, 1, true), d = rec(B, "Diamond") } }
	for uid, r in data.Influencers do
		r.Uid = uid
	end
	round()
end
local function count(): number
	local n = 0
	for _ in data.Influencers do
		n += 1
	end
	return n
end
local function awayCount(): number
	local n = 0
	for _ in away do
		n += 1
	end
	return n
end

reset(1e15)
check(ISV.Enabled == true, "the machine was found")
press("TakePrompt", "c")
check(awayCount() == 0, "a favorite stays on the stand")
press("TakePrompt", "a")
check(away.a and plr.Attr.CarryingOwn and data.Influencers.a, "carried: off the stand, still in the save")
press("TakePrompt", "b")
check(not away.b, "one at a time")
press("FusePromptA")
check(away.a and not plr.Attr.CarryingOwn, "in tube A")
press("LeverPrompt")
check(count() == 4 and data.Cash == 1e15, "one influencer: the lever does nothing")
press("FusePromptB")
check(sent.FusionAction and sent.FusionAction[1] == "Pick" and sent.FusionAction[2] == "B" and sent.FusionAction[3] == "a", "empty hands open the list")
onAction(plr, "Put", "B", "a")
clock += 1
onAction(plr, "Put", "B", "c")
clock += 1
onAction(plr, "Put", "C", "b")
onAction(plr, "Put", "B", {})
check(awayCount() == 1, "the list refuses the same uid, favorites and nonsense")
root.Position = roblox.Vector3.new(500, 0, 0)
onAction(plr, "Put", "B", "b")
check(not away.b, "not from the other end of the map")
root.Position = roblox.Vector3.new(3, 3, 5)
clock += 1
onAction(plr, "Put", "B", "b")
check(away.b, "in tube B from the list")

trading = true
press("LeverPrompt")
check(count() == 4, "not during a trade")
trading = false
data.Cash = 5
press("LeverPrompt")
check(count() == 4 and data.Cash == 5, "not without the money")
data.Cash = 1e15
local want = Config.FusionId(data.Influencers.a, data.Influencers.b)
press("LeverPrompt")
press("LeverPrompt")
local hybrid
for _, r in data.Influencers do
	if Config.IsFusion(r.Id) then
		hybrid = r
	end
end
check(count() == 3 and hybrid and hybrid.Id == want and not data.Influencers.a and not data.Influencers.b, "two in, one out, exactly once")
check(data.Cash == 1e15 - Config.FusionCost(want) and data.Stats.Fusions == 1, "paid once")
check(sent.FusionShow and sent.FusionShow.Result.Id == want and sent.FusionShow.Result.IsNew, "everybody sees the show")
check(hybrid and away[hybrid.Uid] and awayCount() == 1, "the hybrid waits for the end of the show")
check(#delayed == 1, "one end")
delayed[1]()
check(awayCount() == 0, "the hybrid goes to its stand")
press("TakePrompt", hybrid.Uid)
check(awayCount() == 0, "a hybrid can't go in again")

reset(1e15)
press("TakePrompt", "a")
press("FusePromptA")
press("FusePromptA")
check(awayCount() == 0, "a full tube gives the influencer back")
onAction(plr, "Put", "A", "a")
clock += Config.Fusion.ReturnSeconds + 1
round()
check(awayCount() == 0 and count() == 4, "forgotten influencers return")
press("TakePrompt", "a")
char.Knocked = true
round()
check(awayCount() == 0 and count() == 4, "knocked out: back on the stand")
char.Knocked = false
clock += 1
onAction(plr, "Put", "A", "a")
data.Influencers.a = nil
round()
check(awayCount() == 0, "sold or stolen while in the tube: the tube is empty")
onAction(plr, "Put", "A", "b")
clock += 1
onAction(plr, "Put", "B", "d")
check(away.b and not away.d, "same character in both tubes is refused")
machine.Built = nil
round()
check(awayCount() == 0 and ISV.Enabled == false and count() == 3, "no machine (rebirth): everybody is back")

process.exit(if failed then 1 else 0)
