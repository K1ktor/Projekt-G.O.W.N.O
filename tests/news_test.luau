-- VIRALO NEWS headlines. Run from the repo root with Lune: `lune run tests/news_test`.
-- Runs the real NewsService on a fake clock with fake players and workspace attributes.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end
local function signal(): any
	local s: any = { F = {} }
	function s:Connect(f)
		table.insert(self.F, f)
	end
	function s:Fire(...)
		for _, f in self.F do
			f(...)
		end
	end
	return s
end
local function withAttributes(o: any): any
	local a, sig = {}, {}
	function o:GetAttribute(k)
		return a[k]
	end
	function o:SetAttribute(k, v)
		if a[k] ~= v then
			a[k] = v
			if sig[k] then
				sig[k]:Fire()
			end
		end
	end
	function o:GetAttributeChangedSignal(k)
		sig[k] = sig[k] or signal()
		return sig[k]
	end
	return o
end

local now = 1000
local workspace = withAttributes({})
local players = { PlayerAdded = signal(), PlayerRemoving = signal(), GetPlayers = function() return {} end }
local loop: thread
local names = setmetatable({}, { __index = function(_, k) return k end })
local modules: any = {
	Registry = { DataService = { Loaded = signal() }, TowerService = { FloorCleared = signal() } },
	Config = {
		Influencers = { chad = { Name = "Chad", Rarity = "Legendary" }, ghost = { Name = "Ghost", Rarity = "Secret" } },
		Crates = { gold = { Name = "Gold Crate" } },
	},
}
local env: any = {
	game = { GetService = function(_, n) return if n == "Players" then players elseif n == "Workspace" then workspace else { Shared = names } end },
	script = { Parent = { Parent = names } },
	require = function(n) return modules[n] end,
	task = { wait = function() coroutine.yield() end },
	os = { clock = function() return now end },
	warn = function(m) check(false, m) end,
	Random = { new = function() return { NextInteger = function(_, a, b) return math.random(a, b) end } end },
}
local function source(path: string): any
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end
modules.NewsLines = source("src/server/NewsLines.luau")
local Lines = modules.NewsLines
local News = source("src/server/Services/NewsService.luau")
News:Init()
loop = coroutine.create(function() News:Start() end)
coroutine.resume(loop)

type Shown = { At: number, Text: string, Tag: string }
local shown: { Shown } = {}
workspace:GetAttributeChangedSignal("NewsSeq"):Connect(function()
	table.insert(shown, { At = now, Text = workspace:GetAttribute("NewsText"), Tag = workspace:GetAttribute("NewsTag") })
end)
local function advance(sec: number)
	for _ = 1, sec do
		now += 1
		local ok, err = coroutine.resume(loop)
		assert(ok, err)
	end
end
local function count(tag: string): number
	local n = 0
	for _, s in shown do
		n += if s.Tag == tag then 1 else 0
	end
	return n
end
local function player(name: string): any
	local p = withAttributes({ DisplayName = name })
	players.PlayerAdded:Fire(p)
	return p
end
local function reset()
	advance(400)
	table.clear(shown)
end

-- texts: length with the longest nick, no leftover placeholders
local known = { p = string.rep("W", 20), i = "Professor Long Name", r = "Legendary", c = "the Influencer Crate", n = "999", t = "Long Track Name" }
for kind, def in Lines.Kinds do
	for _, line in def.Lines do
		local text = string.gsub(line, "{(%a)}", known)
		check(#text <= 120, kind .. " too long: " .. text)
		check(not string.find(text, "[{}]"), kind .. " unknown placeholder: " .. text)
	end
end
for _, q in Lines.Quiet do
	check(#q[2] <= 120, "quiet too long: " .. q[2])
end

-- a drop is not on the screens before the normal banner is gone, then shows once
reset()
local ann = player("Ann%1{i}") -- nick with pattern characters stays as it is
News:Drop(ann, "chad", "gold") -- colon and dot both work
advance(11)
check(count("BREAKING") == 0, "drop shown too early")
advance(30)
check(count("BREAKING") == 1, "drop not shown exactly once")
for _, s in shown do
	if s.Tag == "BREAKING" then
		check(string.find(s.Text, "Ann%1{i}", 1, true), "nick was changed: " .. s.Text)
	end
end

-- cooldown per player, but a Secret passes
reset()
local bob = player("Bob")
for _ = 1, 10 do
	News.Steal(bob, "chad")
end
News.Drop(bob, "ghost", "gold")
advance(140)
check(count("CRIME DESK") == 1, "player cooldown")
check(count("SECRET SCOOP") == 1, "Secret must pass the cooldown")
check(shown[1].Tag == "SECRET SCOOP" or shown[2] and shown[2].Tag == "SECRET SCOOP", "Secret goes first")

-- 30 players at once: queue stays small, headlines keep their distance
reset()
for i = 1, 30 do
	News.Steal(player("P" .. i), "chad")
end
advance(200)
check(count("CRIME DESK") == 6, "queue limit, got " .. count("CRIME DESK"))
for i = 2, #shown do
	check(shown[i].At - shown[i - 1].At >= 15, "headlines too close")
end

-- rebirth: loading a save is not news, a new rebirth is
reset()
local cat = player("Cat")
cat:SetAttribute("Rebirths", 3)
advance(60)
check(count("BIG BANG") == 0, "loaded rebirths are not news")
cat:SetAttribute("Rebirths", 4)
advance(60)
check(count("BIG BANG") == 1, "rebirth headline")

-- crown: first owner of an event, then the summary
reset()
workspace:SetAttribute("CrownEndsAt", 5000)
for _, p in { ann, bob, cat } do
	p:SetAttribute("HasCrown", true)
	p:SetAttribute("HasCrown", nil)
end
workspace:SetAttribute("CrownEndsAt", 0)
advance(100)
check(count("ROYAL NEWS") == 2, "crown headlines, got " .. count("ROYAL NEWS"))

-- tower: only the first clear of every 10th floor
reset()
local reports = 0
local realReport = News.Report
News.Report = function(kind, ...)
	reports += if kind == "tower" then 1 else 0
	return realReport(kind, ...)
end
modules.Registry.TowerService.FloorCleared:Fire(ann, 10, false)
modules.Registry.TowerService.FloorCleared:Fire(ann, 11, true)
modules.Registry.TowerService.FloorCleared:Fire(ann, 20, true)
News.Report = realReport
check(reports == 1, "tower headlines, got " .. reports)

-- greeting does not use up the player's cooldown
reset()
local dan = player("Dan")
modules.Registry.DataService.Loaded:Fire(dan)
News.Steal(dan, "chad")
advance(100)
check(count("CRIME DESK") == 1, "first real headline after joining")

-- quiet town: something new now and then
reset()
advance(300)
check(#shown >= 7 and #shown <= 10, "quiet headlines, got " .. #shown)
check(#(workspace:GetAttribute("NewsTicker")) > 40, "strip has text")

print(if failed == 0 then "news_test: ok" else ("news_test: %d failed"):format(failed))
process.exit(if failed == 0 then 0 else 1)
