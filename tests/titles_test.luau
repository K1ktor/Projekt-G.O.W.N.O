-- Silly titles: every one can really be earned, old saves get theirs, one title at a time, and the name tag grows and
-- shrinks. Real Titles + TitleService + LevelService on a fake Roblox. Run from the repo root: `lune run tests/titles_test`
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")
local V3 = roblox.Vector3

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local w = Game.new({ Id = "hub", Name = "Creator Island", MinLevel = 0, Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340 })
w.env.ColorSequence, w.env.ColorSequenceKeypoint = roblox.ColorSequence, roblox.ColorSequenceKeypoint
w.env.os = setmetatable({ clock = function() return w.clock end }, { __index = os })
w.env.typeof = function(v) return if type(v) == "table" and v.ClassName then "Instance" else typeof(v) end
getmetatable(w.inst("Folder")).AddTag = function(self, tag) self:SetAttribute("Tag_" .. tag, true) end
local Titles, Config = w.load("Titles"), w.load("Config")

----------------------------------------------------------------------
-- The list
----------------------------------------------------------------------
local sources = ""
for _, name in fs.readDir("src/server/Services") do
	if name:sub(-5) == ".luau" and name ~= "TitleService.luau" then
		sources ..= fs.readFile("src/server/Services/" .. name)
	end
end
local private = fs.readFile("src/server/Services/DataService.luau"):match("PRIVATE_FIELDS = (%b{})") :: string
local seen, tierCount = {}, { 0, 0, 0, 0 }
local goals: { [string]: number } = {}
for _, d in Titles.List do
	check(not seen[d.Id] and not seen[d.Name] and not seen[d.How], "unique " .. d.Id)
	seen[d.Id], seen[d.Name], seen[d.How] = true, true, true
	check(#d.Name <= 22 and #d.How <= 46, "fits: " .. d.Id)
	check(d.Name == d.Name:upper(), "capitals: " .. d.Id)
	check(Titles.Tiers[d.Tier] and d.Min >= 1, "tier and goal: " .. d.Id)
	check(not private:find(d.Path:match("^%w+") .. " = true"), "the client can see " .. d.Path)
	tierCount[d.Tier] += 1
	-- the same deed again = a rarer title for more of it
	check(goals[d.Path .. d.Tier] == nil, "two titles of one tier for the same number: " .. d.Id)
	goals[d.Path .. d.Tier] = d.Min
	local stat = d.Path:match("^Stats%.(%w+)$")
	if stat then
		check(sources:find("Stats%." .. stat .. " [%+=]") or sources:find('"' .. stat .. '"', 1, true), "nobody counts Stats." .. stat)
	end
end
check(tierCount[1] > tierCount[4] and tierCount[4] >= 5, "rarer = fewer")
local function count(list: any, test: ((any) -> boolean)?): number
	local n = 0
	for _, v in list do n += if not test or test(v) then 1 else 0 end
	return n
end
local by = Titles.ById
check(by.weirdest.Min == w.load("HiddenTrophies").Total, "all hidden trophies")
check(by.fishbook.Min <= w.load("CloudFishing").Total and w.load("CloudFishing").ById.flipflop, "enough creatures")
check(by.hats.Min <= count(w.load("Closet").List), "enough things for the closet")
check(by.garage.Min <= count(Config.VehicleList, function(v) return not v.GamePass end), "8 cars without Robux")
check(by.followers.Min <= count(Config.InfluencerList, function(i) return not Config.IsLimited(i.Id) and not Config.IsFusion(i.Id) end), "enough influencers")
check(by.phones.Min <= w.load("GoldenPhonePlan").Total, "enough phones")
check(w.load("FlexPlan").ById.rocket, "there is a rocket")

----------------------------------------------------------------------
-- Service
----------------------------------------------------------------------
local saves: any = {}
local R = w.registry
R.DataService.Get = function(p) return saves[p] end
R.DataService.QueuePush = function() end
R.DataService.AddCash = function() end
R.LevelService = nil
w.env.game.GetService = (function(old)
	return function(self, n)
		return if n == "AnalyticsService" then {} else old(self, n)
	end
end)(w.env.game.GetService)
local LevelService = w.load("LevelService")
R.LevelService = LevelService
local service = w.load("TitleService")
R.TitleService = service
service:Init()
local function player(name: string, save: any): any
	local p = w.player(name, V3.new(0, 5, 0))
	w.inst("Part", "Head", p.Character)
	saves[p] = save
	save.Level, save.XP = save.Level or 7, 0
	return p
end
local function act(p: any, ...) w.clock += 3 w.remote("TitleAction").OnServerEvent:Fire(p, ...) end
local function owned(p: any): number return count(saves[p].Titles and saves[p].Titles.Owned or {}) end
local function told(p: any): number return count(w.messages, function(m) return m[1] == p end) end
local function tag(p: any): any return p.Character:FindFirstChild("Head"):FindFirstChild("LevelTag") end

-- each title: one short of the goal gives nothing, the goal gives it
for i, d in Titles.List do
	local function at(n: number): any
		local save, t = {}, nil
		t = save :: any
		local keys = d.Path:split(".")
		for k = 1, #keys - 1 do t[keys[k]] = {} t = t[keys[k]] end
		if d.Count then
			local list = {}
			for j = 1, n do list["k" .. j] = true end
			t[keys[#keys]] = list
		else
			t[keys[#keys]] = n
		end
		return save
	end
	local p = player("L" .. i, at(d.Min - 1))
	act(p, "Look")
	check(not Titles.Owns(saves[p], d.Id), "almost is not enough: " .. d.Id)
	local save = at(d.Min)
	save.Titles, saves[p] = saves[p].Titles, save
	act(p, "Look")
	check(Titles.Owns(save, d.Id), "earned: " .. d.Id)
	w.kick(p)
end

-- an old save: everything at once, one message, not in the first seconds
local old = player("Old", { Stats = { Steals = 60, TimesRobbed = 30, CratesOpened = 2_500 }, Missions = { PlayMinutes = 3_100 }, Rebirths = 4 })
service._step()
check(owned(old) == 0, "waits for the loading screen")
w.clock += 20
service._step()
check(owned(old) == 8 and told(old) == 1 and w.told(old, "8 silly titles"), "old save gets 8 at once, got " .. owned(old))
service._step()
check(told(old) == 1, "told once")
saves[old].Stats.Steals = 200
service._step()
check(told(old) == 2 and w.told(old, "NEIGHBORHOOD PROBLEM"), "a single one is named")
check(service.Current(old) == nil, "nothing is put on by itself")

-- wearing
LevelService.Refresh(old)
local bb = tag(old)
local plain = bb.Size.Y.Offset
check(bb:FindFirstChild("Title") == nil and bb.SizeOffset.Y == 0, "no title, no empty line")
act(old, "Wear", "victim")
check(service.Current(old).Name == "PROFESSIONAL VICTIM" and bb:FindFirstChild("Title").Text == "PROFESSIONAL VICTIM", "on the name tag")
check(bb.Size.Y.Offset > plain and math.abs(bb.SizeOffset.Y * bb.Size.Y.Offset - (bb.Size.Y.Offset - plain) / 2) < 0.01, "the level line stays in its place")
check(old:GetAttribute("WornTitle") == "PROFESSIONAL VICTIM" and old:GetAttribute("Title") == Config.TitleFor(7), "the level title is untouched")
act(old, "Wear", "space")
act(old, "Wear", "nonsense")
act(old, "Wear", { "victim" })
act(old, "Wear", 5)
act(old, "Wear", "title_meme")
check(service.Current(old).Name == "PROFESSIONAL VICTIM", "only owned ones")
act(old, "Wear", "menace")
check(bb:FindFirstChild("Title").Text == "★ NEIGHBORHOOD PROBLEM ★" and count(bb:GetChildren()) == 2, "changed, still two lines")
check(count(bb:FindFirstChild("Title"):GetChildren()) == 2, "one stroke, one gradient")

-- Battle Pass titles share the line
saves[old].Cosmetics = { Owned = { title_meme = true, trail_fire = true } }
act(old, "Wear", "trail_fire")
check(service.Current(old).Name == "NEIGHBORHOOD PROBLEM", "a trail is no title")
act(old, "Wear", "title_meme")
check(service.Current(old).Name == "LIVING MEME" and saves[old].Titles.Worn == nil and saves[old].Cosmetics.Title == "title_meme", "pass title takes the silly one off")
act(old, "Wear", "victim")
check(saves[old].Cosmetics.Title == nil and service.Current(old).Name == "PROFESSIONAL VICTIM", "and the other way round")
act(old, "Wear", nil)
check(service.Current(old) == nil and bb:FindFirstChild("Title") == nil and bb.Size.Y.Offset == plain and old:GetAttribute("WornTitle") == nil, "taken off")

-- the legendary one shines
service.DevAll(old)
act(old, "Wear", "space")
check(bb:FindFirstChild("Title"):FindFirstChild("TitleColors"):GetAttribute("Tag_ShinyTitle"), "legendary shines")

-- broken save, no save
local odd = player("Odd", { Titles = { Owned = "x", Worn = 7 }, Stats = 5, Cosmetics = "?" })
act(odd, "Look")
act(odd, "Wear", "victim")
act(odd, "Wear", nil)
check(service.Current(odd) == nil and w.warnings == 0, "broken save is repaired")
local ghost = player("Ghost", {})
saves[ghost] = nil
act(ghost, "Look")
act(ghost, "Wear", "victim")
service._step()
check(service.Current(ghost) == nil and w.warnings == 0, "no save yet")

print(if failed == 0 then ("titles_test: OK (%d titles)"):format(Titles.Total) else ("titles_test: %d failed"):format(failed))
process.exit(if failed == 0 then 0 else 1)
