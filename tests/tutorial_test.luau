-- Tutorial: the real RewardService + Config on a fake player. Run from the repo root: `lune run tests/tutorial_test`
-- Every step can be done when it is asked for, the money is enough, old saves keep their place, the first crate has no timer.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Fakes
----------------------------------------------------------------------
local names: any = setmetatable({}, { __index = function(_, k) return k end })
local cache = {}
local function shared(name: string): any
	if cache[name] == nil then
		local path = "src/shared/" .. name .. ".luau"
		cache[name] = luau.load(fs.readFile(path), { debugName = path, injectGlobals = true, environment = {
			Color3 = roblox.Color3, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, Enum = roblox.Enum, CFrame = roblox.CFrame,
			script = { Parent = names }, require = shared,
		} })()
	end
	return cache[name]
end
local Config = shared("Config")
local BasePlan, Tutorial = Config.BasePlan, Config.Rewards.Tutorial

local function signal(): any
	local fns = {}
	return { Connect = function(_, fn) table.insert(fns, fn) end, Fire = function(_, ...) for _, fn in fns do fn(...) end end }
end
local PlayersMock: any = { PlayerRemoving = signal() }
local player: any = { UserId = 1, Name = "Kid", Parent = PlayersMock, attrs = {} }
function player:IsA(c) return c == "Player" end
function player:GetAttribute(k) return self.attrs[k] end
function PlayersMock:GetPlayers() return { player } end

local plot: any = { FindFirstChild = function() return nil end, IsA = function() return false end }
local instances = { [player] = true, [plot] = true }
local data: any
local toasts = {}
player.Character = {
	FindFirstChild = function() return nil end,
	FindFirstChildOfClass = function() return {} end,
}

local remotes = {}
local Registry: any = {
	DataService = { Get = function() return data end, QueuePush = function() end, AddCash = function(_, n) data.Cash += n end },
	PlotService = { GetPlot = function() return plot end },
	MissionService = { AddPending = function(_, text, reward, source)
		table.insert(data.Missions.Pending, { Text = text, Reward = reward, Source = source })
		return true
	end },
}

local step: thread? = nil -- the service loop: resume = one tick
local source = "src/server/Services/RewardService.luau"
local function typeOf(v: any): string
	return if instances[v] then "Instance" else typeof(v)
end
local RewardService = luau.load(fs.readFile(source), { debugName = source, injectGlobals = true, environment = {
	Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame, typeof = typeOf,
	workspace = { FindFirstChild = function() return nil end },
	game = { GetService = function(_, s) return if s == "Players" then PlayersMock elseif s == "ReplicatedStorage" then { Shared = names } else {} end },
	script = { Parent = { Parent = names } },
	task = { wait = function() coroutine.yield() end, delay = function() end, defer = function(fn, ...) fn(...) end },
	require = function(name)
		if name == "Registry" then
			return Registry
		elseif name == "Remotes" then
			return { Event = function(n)
				remotes[n] = remotes[n] or { OnServerEvent = signal(), FireClient = function(_, _, text) table.insert(toasts, text) end }
				return remotes[n]
			end }
		end
		return shared(name)
	end,
} })()

local function tick()
	local ok, err = coroutine.resume(step :: thread)
	check(ok, "error in the loop: " .. tostring(err))
end
local function newData(): any
	return { Cash = Config.Game.StartCash, TotalEarned = 0, Pending = 0, Buildings = {}, Base = {}, BaseCrates = {}, CrateStash = {}, Influencers = {}, Stats = {}, Missions = { Pending = {} } }
end
local function view(): any
	return RewardService.SnapshotFields(player).Tutorial
end
local function at(id: string?, why: string)
	tick()
	local v = view()
	check((v and v.Id) == id, string.format("%s: expected %s, got %s", why, tostring(id), tostring(v and v.Id)))
end

----------------------------------------------------------------------
-- A new player, start to end, without any income
----------------------------------------------------------------------
data = newData()
RewardService:Init()
step = coroutine.create(function()
	RewardService:Start()
end)
tick()
remotes.RewardsUIReady.OnServerEvent:Fire(player)

local function build(id: string)
	local offered, s = BasePlan.IsOffered(data, id)
	check(offered and s.Level == 1, "no circle for " .. id .. " when the tutorial asks for it")
	local price = BasePlan.Price(id, 1)
	check(data.Cash >= price, string.format("%s costs %d, the player has %d", id, price, data.Cash))
	data.Cash -= price
	data.Base[id], data.Buildings[id] = 1, true
end
local function claim()
	for _, p in data.Missions.Pending do
		data.Cash += p.Reward.Amount or 0
	end
	data.Missions.Pending = {}
end

at("pickup_crate", "start")
player.attrs.CrateCarryCount = 1
at("deliver_crate", "crate in hands")
player.attrs.CrateCarryCount = 0
at("pickup_crate", "crate lost on the way")
check(view().Index == 2, "a lost crate does not take the step back")
player.attrs.CrateCarryCount = 1
at("deliver_crate", "another crate")
player.attrs.CrateCarryCount = 0
data.BaseCrates["1"] = { CrateId = "gold" }
at("open_base_crate", "delivered")
data.BaseCrates = {}
data.Influencers.a = { Id = "x" }
at("collect_cash", "opened")
data.Pending = 20
at("collect_cash", "cash on the pad")
data.Pending = 0
at("claim_rewards", "collected")
at("claim_rewards", "waits until the rewards are taken")
table.insert(data.Missions.Pending, { Source = "Level", Reward = { Amount = 0 } })
claim()
at("buy_studio", "claimed")
build("studio_basic")
at(nil, "the first building ends it")
check(data.RewardState.TutorialStep == #Tutorial + 1, "finished")
local buildings = 0
for _, def in Tutorial do
	buildings += if string.sub(def.Id, 1, 4) == "buy_" then 1 else 0
end
check(buildings == 1, "one building in the tutorial, not " .. buildings)
for _, t in toasts do
	check(not string.find(t, "Goal", 1, true) and not string.find(t, "complete", 1, true) and not string.find(t, "Missions", 1, true), "toast that repeats the bar: " .. t)
end

----------------------------------------------------------------------
-- Old saves
----------------------------------------------------------------------
-- [version] = the step shown for every old number, false = the tutorial is over (nil version = the list before 2026-12-25)
local OLD: { { Version: number?, Steps: { any } } } = {
	{ Steps = { "pickup_crate", "deliver_crate", "open_base_crate", "collect_cash", "claim_rewards", false, false, false, false } },
	{ Version = 2, Steps = { "pickup_crate", "deliver_crate", "open_base_crate", "collect_cash", "claim_rewards", "buy_studio", false, false, false, false } },
}
for _, old in OLD do
	for i, want in old.Steps do
		local name = string.format("old save v%d at step %d", old.Version or 1, i)
		data = newData()
		data.RewardState = { TutorialStep = i, TutorialVersion = old.Version, HideObjective = want == false or nil, Streak = 4, DailyDay = 5 }
		player.attrs.CrateCarryCount = 1 -- so step 2 is shown as itself
		local v = view()
		check((v and v.Id or false) == want, name .. " -> " .. tostring(v and v.Id))
		check(data.RewardState.Streak == 4 and data.RewardState.DailyDay == 5, "the rest of the save stays")
		local step1 = data.RewardState.TutorialStep
		view()
		check(data.RewardState.TutorialStep == step1, name .. " moved only once")
	end
end

----------------------------------------------------------------------
-- First crate without a timer (CrateService.calcOpenTime)
----------------------------------------------------------------------
local crateSource = fs.readFile("src/server/Services/CrateService.luau")
local from = string.find(crateSource, "local function calcOpenTime", 1, true) :: number
local to = select(2, string.find(crateSource, "\nend\n", from, true)) :: number
local calc = luau.load(string.sub(crateSource, from, to) .. "\nreturn calcOpenTime", { debugName = "calcOpenTime", injectGlobals = true, environment = {
	Config = Config, svc = function(name) return Registry[name] end, tryCall = function() return false end,
} })()
data = newData()
check(calc(player, "gold") == 0, "first crate opens right away")
data.Stats = { CratesDelivered = 1 }
check(calc(player, "gold") == Config.Crates.gold.OpenTime, "the second crate has its timer")
data.Stats = { CratesOpened = 1 }
check(calc(player, "silver") == Config.Crates.silver.OpenTime, "a player who opened something has timers")

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("tutorial_test: OK")
