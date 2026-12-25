-- Influencer dramas. Run from the repo root with Lune: `lune run tests/drama_test`
-- Checks every text (length, plain letters, no repeats) and runs the real DramaService on a fake clock.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Texts
----------------------------------------------------------------------
local Dramas = luau.load(fs.readFile("src/shared/Dramas.luau"), { debugName = "Dramas" })()
local seen = {}
local function text(s: string, max: number, where: string)
	check(#s > 0 and #s <= max, string.format("%s: %d letters, max %d: %s", where, #s, max, s))
	check(not string.find(s, "[^\32-\126]"), where .. ": plain letters only: " .. s)
	check(not seen[s], where .. ": used twice: " .. s)
	seen[s] = true
end
local ids = {}
for _, d in Dramas.List do
	check(not ids[d.Id], "two dramas called " .. d.Id)
	ids[d.Id] = true
	text(d.Title, 26, d.Id)
	text(d.Ask, Dramas.TEXT, d.Id)
	check(#d.Fight == 4 and #d.Choices == 3, d.Id .. " needs 4 lines and 3 choices")
	for _, line in d.Fight do
		text(line, Dramas.LINE, d.Id)
	end
	for _, c in d.Choices do
		text(c.Text, Dramas.BUTTON, d.Id)
		text(c.Good, Dramas.TEXT, d.Id)
		text(c.Bad, Dramas.TEXT, d.Id)
	end
end
for name, pool in { Happy = Dramas.Happy, Sulk = Dramas.Sulk, Forgot = Dramas.Forgot } do
	for _, two in pool do
		check(#two == 2, name .. ": one line each")
		for _, line in two do
			text(line, Dramas.LINE, name)
		end
	end
end
-- a choice pays less than a third of the income of the break before it
local gain = math.max(Dramas.TipSeconds, (Dramas.BuzzMult - 1) * Dramas.BuzzSeconds)
check(gain <= Dramas.IntervalMin / 3, "dramas pay too much")
check(Dramas.IntervalMin >= 600, "dramas come too often")

----------------------------------------------------------------------
-- Service
----------------------------------------------------------------------
local now = 1_800_000_000
local sleeping: { any } = {}
local fakeTask = { delay = function(s, fn)
	table.insert(sleeping, { At = now + s, Fn = fn })
end }
local function pass(seconds: number)
	now += seconds
	for i = #sleeping, 1, -1 do
		if sleeping[i].At <= now then
			table.remove(sleeping, i).Fn()
		end
	end
end
local function attributed(t: any): any
	local a = {}
	t.GetAttribute = function(_, k)
		return a[k]
	end
	t.SetAttribute = function(_, k, v)
		a[k] = v
	end
	t.IsA = function()
		return true
	end
	t.FindFirstChild = function(_, k)
		return t[k]
	end
	return t
end
local leaving, onAction
local sent: { any } = {}
local root = attributed({ Position = Vector3.new(0, 3, 0) })
local kid = attributed({ Name = "Kid", UserId = 1, Character = attributed({ HumanoidRootPart = root }) })
local folder = attributed({ List = {} })
folder.GetChildren = function()
	return folder.List
end
local placed = {}
local function put(uid: string, id: string, x: number)
	table.insert(placed, { Uid = uid, Id = id })
	local m = attributed({})
	m:SetAttribute("Uid", uid)
	m.GetPivot = function()
		return { Position = Vector3.new(x, 0, 0) }
	end
	table.insert(folder.List, m)
end
local Workspace = attributed({})
local tutorial: string?, home, cash = nil, true, 0
local dice, whole = 0, 1
local Registry: any = {
	PlotService = { GetPlot = function()
		return attributed({ Influencers = folder })
	end, IsInPlot = function()
		return home
	end },
	InfluencerService = { GetPlaced = function()
		return placed
	end, GetIncomePerSecond = function()
		return 1000
	end },
	RewardService = { GetTutorialStep = function()
		return tutorial
	end },
	DataService = { AddCash = function(_, n)
		cash += n
	end },
}
local services = {
	Players = { GetPlayers = function()
		return { kid }
	end, PlayerAdded = { Connect = function() end }, PlayerRemoving = { Connect = function(_, fn)
		leaving = fn
	end } },
	Workspace = Workspace,
	ReplicatedStorage = { Shared = { InfluencerChatter = "Chatter", Dramas = "Dramas", Remotes = "Remotes" } },
}
local modules = {
	Registry = Registry,
	Chatter = { Silent = { mime = true } },
	Dramas = Dramas,
	Remotes = { Event = function()
		return { OnServerEvent = { Connect = function(_, fn)
			onAction = fn
		end }, FireClient = function(_, _, state)
			table.insert(sent, state)
		end }
	end },
}
local env = setmetatable({
	game = { GetService = function(_, n)
		return services[n]
	end },
	script = { Parent = { Parent = { Registry = "Registry" } } },
	require = function(n)
		return modules[n]
	end,
	Random = { new = function()
		return { NextNumber = function()
			return dice
		end, NextInteger = function(_, a, b)
			return math.clamp(whole, a, b)
		end }
	end },
	os = { time = function()
		return now
	end },
	task = fakeTask,
	warn = function(m)
		check(false, "warning: " .. m)
	end,
}, { __index = function(_, k)
	error("unknown global " .. k)
end })
local service = luau.load(fs.readFile("src/server/Services/DramaService.luau"), { debugName = "DramaService", environment = env, injectGlobals = true })()
service:Init()
service:Start()

local function last(): any
	return sent[#sent]
end
local function ready(): boolean
	local before = #sent
	pass(Dramas.Retry + 1)
	onAction(kid, "Ready")
	return #sent > before and last().Phase == "Start"
end

put("a", "mrfeast", 0)
put("b", "mrfeast", 5)
onAction(kid, "Ready")
check(#sent == 0, "nothing right after joining")
pass(Dramas.FirstAfter)
check(not ready(), "two copies of one character don't fight")
put("c", "mime", 5)
check(not ready(), "a mime can't shout")
put("d", "leo_messy", 100)
check(not ready(), "too far from each other")
put("e", "boxer", 20)
home = false
check(not ready(), "not outside the base")
home, tutorial = true, "x"
check(not ready(), "not in the tutorial")
tutorial = nil
for name, value in { BossActive = true, CrownEndsAt = now + 9e6, LiveEventEndAt = now + 9e6, NewYearAt = now + 100 } :: { [string]: any } do
	Workspace:SetAttribute(name, value)
	check(not ready(), "quiet during " .. name)
	Workspace:SetAttribute(name, nil)
end
kid:SetAttribute("SponsorNextAt", now)
check(not ready(), "a sponsor goes first")
kid:SetAttribute("SponsorNextAt", now + 9e6)
check(ready(), "starts in a calm moment")
local s = last()
check(s.A.Id ~= s.B.Id and s.Until == now + Dramas.Seconds, "two different characters and a deadline")
check(not ready(), "one at a time")

-- choices
onAction(kid, "Pick", 7)
onAction(kid, "Pick", "1")
onAction(kid, "Pick", 0 / 0)
check(last().Phase == "Start", "made-up choices are ignored")
dice = 0.5 -- good, not a tip
onAction(kid, "Pick", 2)
onAction(kid, "Pick", 2)
check(last().Reward == "Buzz" and last().Good and service.GetIncomeMult(kid) == Dramas.BuzzMult and service:GetIncomeMult(kid) == Dramas.BuzzMult, "buzz raises the income")
check(cash == 0, "buzz is no cash")
pass(Dramas.BuzzSeconds + 1)
check(service.GetIncomeMult(kid) == 1, "buzz ends")
check(kid:GetAttribute("DramaNextAt") - now > Dramas.IntervalMin - Dramas.BuzzSeconds - 5 - Dramas.Retry, "a long break afterwards")
dice = 0
check(service.ForceStart(kid), "dev console starts at once")
onAction(kid, "Pick", 1)
onAction(kid, "Pick", 1)
check(last().Reward == "Tip" and cash == Dramas.Tip(1000), "one tip, paid once")
dice, cash = 0.99, 0
service.ForceStart(kid)
onAction(kid, "Pick", 1)
check(last().Reward == "Cloud" and cash == 0 and service.GetIncomeMult(kid) == 1 and #placed == 5, "a bad end costs nothing")

-- ignoring
local function wait(): number
	return kid:GetAttribute("DramaNextAt") - now
end
local short = wait()
service.ForceStart(kid)
pass(Dramas.Seconds + 3)
check(last().Phase == "Over" and wait() == short * 2, "no answer: they make up, the next one is later")
for _ = 1, 4 do
	service.ForceStart(kid)
	onAction(kid, "Skip")
end
check(wait() == short * Dramas.IgnoredMax, "the break has a limit")
service.ForceStart(kid)
onAction(kid, "Pick", 1)
check(wait() == short, "an answer brings the normal break back")

-- every drama is shown once before one comes again
leaving(kid)
local shown = {}
for i = 1, #Dramas.List do
	service.ForceStart(kid)
	check(not shown[last().Drama], "a drama came back too early")
	shown[last().Drama] = true
end
service.ForceStart(kid)
local count = #sent
leaving(kid)
pass(100)
check(#sent == count, "nothing is sent to somebody who left")

-- the bonus is in the income tick and in the number on the screen
for _, path in { "InfluencerService", "DataService" } do
	check(string.find(fs.readFile("src/server/Services/" .. path .. ".luau"), '"DramaService", "GetIncomeMult"', 1, true), path .. " does not know the bonus")
end

if failed > 0 then
	print(failed .. " failed")
	process.exit(1)
end
print(string.format("OK: %d dramas", #Dramas.List))
