-- Server luck bar, MEGA LUCK and the Secret server stop. Run from the repo root with Lune:
-- `lune run tests/server_moments_test`. Runs the real CrateEventService + LuckService on a fake clock.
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
local function source(path: string, env: any): any
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end

----------------------------------------------------------------------
-- Fake game: clock + scheduler, workspace attributes, players, remotes
----------------------------------------------------------------------
local now = 1000
local waiting: { { At: number, Co: any } } = {}
local function resume(co: any, ...: any)
	local ok, err = coroutine.resume(co, ...)
	assert(ok, err)
end
local fakeTask = {
	spawn = function(f, ...)
		resume(coroutine.create(f), ...)
	end,
	wait = function(t)
		table.insert(waiting, { At = now + (t or 0), Co = coroutine.running() })
		coroutine.yield()
	end,
	delay = function(t, f, ...)
		local args = { ... }
		table.insert(waiting, { At = now + t, Co = coroutine.create(function()
			f(table.unpack(args))
		end) })
	end,
}
local function advance(t: number)
	local goal = now + t
	while true do
		table.sort(waiting, function(a, b)
			return a.At < b.At
		end)
		if not waiting[1] or waiting[1].At > goal then
			break
		end
		local w = table.remove(waiting, 1)
		now = math.max(now, w.At)
		resume(w.Co)
	end
	now = goal
end

local attrs: any = {}
local workspaceFake = {
	SetAttribute = function(_, k, v)
		attrs[k] = v
	end,
	GetAttribute = function(_, k)
		return attrs[k]
	end,
}
local list = {}
local function noop() end
local playersFake = {
	GetPlayers = function()
		return list
	end,
	PlayerRemoving = { Connect = noop },
	PlayerAdded = { Connect = noop },
}
local sent: { any } = {}
local names = setmetatable({}, {
	__index = function(_, k)
		return k
	end,
})
local modules: any = { Registry = {} }
modules.Remotes = {
	Event = function(name)
		return {
			FireAllClients = function(_, ...)
				table.insert(sent, { name, ... })
			end,
		}
	end,
}
local env = {
	game = {
		GetService = function(_, n)
			return if n == "Players" then playersFake elseif n == "Workspace" then workspaceFake else { Shared = names }
		end,
	},
	script = { Parent = setmetatable({ Parent = names }, { __index = names }) },
	require = function(n)
		return modules[n]
	end,
	Color3 = roblox.Color3,
	Vector3 = roblox.Vector3,
	Enum = roblox.Enum,
	CFrame = roblox.CFrame,
	task = fakeTask,
	typeof = function(v)
		return if type(v) == "table" and v.IsPlayer then "Instance" else typeof(v)
	end,
	os = {
		clock = function()
			return now
		end,
		time = function()
			return math.floor(now)
		end,
	},
}
modules.BasePlan = source("src/shared/BasePlan.luau", env)
modules.Config = source("src/shared/Config.luau", env)
local Config = modules.Config
local BAR, MOMENT = Config.ServerBar, Config.SecretMoment

local function newPlayer(name: string): any
	local p = { Name = name, UserId = #list + 1, Parent = playersFake, IsPlayer = true, IsA = function() return true end }
	local a = {}
	p.GetAttribute = function(_, k)
		return a[k]
	end
	p.SetAttribute = function(_, k, v)
		a[k] = v
	end
	table.insert(list, p)
	return p
end

local luck = source("src/server/Services/LuckService.luau", env)
local events = source("src/server/Services/CrateEventService.luau", env)
modules.Registry.LuckService = luck
modules.Registry.CrateEventService = events
modules.Registry.DataService = { Get = function() return {} end }
luck:Init()
events:Init()
local function moments(kind: string): number
	local n = 0
	for _, s in sent do
		if s[1] == "ServerMoment" and s[2].Kind == kind then
			n += 1
		end
	end
	return n
end

----------------------------------------------------------------------
-- Bar
----------------------------------------------------------------------
local ann = newPlayer("Ann")
for _ = 1, 200 do
	events.CrateOpened(ann)
end
check(math.abs(attrs.ServerBar - BAR.Burst / BAR.CratesPerPlayer) < 1e-6, "spam must count only the burst")
for _ = 1, BAR.CratesPerPlayer - BAR.Burst - 1 do
	advance(BAR.RefillSeconds)
	events.CrateOpened(ann)
end
check(luck.GetLuck(ann) == 1 and moments("MegaLuck") == 0, "bar one crate short must not fire")
advance(BAR.RefillSeconds)
events.CrateOpened(ann)
check(luck.GetLuck(ann) == BAR.LuckMult, "full bar gives mega luck")
check(ann:GetAttribute("Luck") == BAR.LuckMult, "client attribute follows at once")
check(moments("MegaLuck") == 1 and attrs.MegaLuckBy == "" and attrs.ServerBar == 0, "full bar: one banner, nobody credited, bar reset")
advance(10)
events.CrateOpened(ann)
check(attrs.ServerBar == 0, "bar stands still during mega luck")
advance(BAR.Seconds)
check(luck.GetLuck(ann) == 1, "mega luck ends")

-- more players = proportionally more crates
local bob = newPlayer("Bob")
events.CrateOpened(bob)
check(math.abs(attrs.ServerBar - 1 / (2 * BAR.CratesPerPlayer)) < 1e-6, "bar scales with players")

-- paid
events.FillBar(bob)
local last = sent[#sent][2]
check(last.Kind == "MegaLuck" and last.Name == "Bob" and attrs.MegaLuckBy == "Bob", "everyone sees who paid")
check(luck.GetLuck(ann) == BAR.LuckMult, "paid luck is for everyone")
local before = luck.GetMegaUntil()
events:FillBar(ann)
check(luck.GetMegaUntil() == before + BAR.Seconds, "buying again extends, nothing is lost")
luck.StartLuckEvent(60)
modules.Registry.MonetizationService = { HasPass = function() return true end }
check(luck.GetLuck(ann) == Config.Luck.Max, "total luck stays capped")
advance(1000)

----------------------------------------------------------------------
-- Secrets: one at a time, overflow goes to the normal banner
----------------------------------------------------------------------
local secret
for _, inf in Config.InfluencerList do
	if inf.Rarity == "Secret" then
		secret = inf
		break
	end
end
table.clear(sent)
local shown = 0
for _ = 1, MOMENT.MaxQueue + 3 do
	if events.SecretPulled(ann, secret.Id, "Gold", secret.Crate) then
		shown += 1
	end
end
check(shown == MOMENT.MaxQueue + 1, "one playing + MaxQueue waiting")
check(moments("Secret") == 1, "only one moment at a time")
advance(MOMENT.Seconds + MOMENT.Gap - 0.1)
check(moments("Secret") == 1, "next one waits for the first to end")
advance(0.2)
check(moments("Secret") == 2, "then the next plays")
advance(1000)
check(moments("Secret") == shown, "every accepted moment is shown")
check(events.SecretPulled(ann, "nope", nil, "gold") == false, "unknown influencer is refused")

----------------------------------------------------------------------
-- No spoilers: CrateService keeps other queued reveals secret (real code cut out of the file)
----------------------------------------------------------------------
local cs = fs.readFile("src/server/Services/CrateService.luau")
local from = assert(string.find(cs, "local function sendAnnounce", 1, true))
local to = assert(string.find(cs, "local function roll(", from, true)) - 1
local pendingAnnounce: any = {}
local headlines = 0
modules.Registry.NewsService = { Drop = function() headlines += 1 end }
local cut = luau.load(string.sub(cs, from, to) .. "\nreturn { flush = flushAnnounces, pull = announcePull }", {
	debugName = "announces",
	injectGlobals = true,
	environment = {
		pendingAnnounce = pendingAnnounce,
		Config = Config,
		Remotes = modules.Remotes,
		tryCall = function(svcName, fn, ...)
			return pcall(modules.Registry[svcName][fn], ...)
		end,
	},
})()
local log = {}
local function entry(uid: string): any
	return { Uid = uid, Sent = false, Send = function() table.insert(log, uid) end }
end
pendingAnnounce[ann] = { entry("a"), entry("b") }
cut.flush(ann, "a")
check(#log == 1 and log[1] == "a" and #pendingAnnounce[ann] == 1, "OPEN AGAIN reveals only its own crate")
cut.flush(ann)
cut.flush(ann)
check(#log == 2 and pendingAnnounce[ann] == nil, "scene end reveals the rest once")
table.clear(sent)
cut.pull(ann, secret.Id, "Normal", secret.Crate, "text", nil)
check(#sent == 1 and sent[1][1] == "ServerMoment", "Secret stops the server instead of a banner")
local legendary
for _, inf in Config.InfluencerList do
	if inf.Rarity == "Legendary" then
		legendary = inf
	end
end
table.clear(sent)
cut.pull(ann, legendary.Id, "Normal", legendary.Crate, "text", nil)
check(#sent == 1 and sent[1][1] == "Announce", "Legendary keeps the banner")
check(headlines == 2, "both pulls are reported to the news screens")

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed > 0 then 1 else 0)
