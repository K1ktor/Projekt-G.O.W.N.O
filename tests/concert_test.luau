-- Influencer concerts: texts, places, hype, and the whole server flow on a fake Roblox (booking rules, rewards, the band
-- stays owned, the owner leaves in the middle). Run from the repo root with Lune: `lune run tests/concert_test`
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

local function newWorld(): any
	local w = Game.new({ Id = "hub", Name = "Hub", MinLevel = 0, Center = V3.zero, HalfX = 900, HalfZ = 340 })
	w.players.PlayerAdded = { Connect = function() end }
	w.reports = {}
	w.registry.HomeService = { BusyReason = function(_, p) return p.busy end }
	w.registry.NewsService = { Report = function(_, kind, _, vars) table.insert(w.reports, { kind, vars }) end }
	w.registry.DataService.Get = function(_, p) return p.data end
	w.registry.InfluencerService.GetPlaced = function(_, p)
		local out = {}
		for uid, r in p.data.Influencers do table.insert(out, { Uid = uid, Id = r.Id, Mutation = r.Mutation, Copies = r.Copies }) end
		return out
	end
	w.service = w.load("ConcertService")
	w.Config, w.Plan = w.load("Config"), w.load("ConcertPlan")
	w.service:Init()
	w.state = w.replicated:FindFirstChild("ConcertState")
	w.ask = function(p, ...) w.remote("Concert").OnServerEvent:Fire(p, ...) end
	w.count = 0
	w.join = function(name, at)
		local p = w.player(name, at or w.Plan.JoinSpot(0.5, 0.5) + V3.new(0, 3, 0))
		w.count += 1
		p.Parent, p.UserId = w.players, w.count
		p.data = { Influencers = {
			a = { Id = "mrfeast", Mutation = "Gold", Copies = 3 }, b = { Id = "ksy", Mutation = "Normal", Copies = 1 },
			c = { Id = "crypto_chad", Mutation = "Normal", Copies = 1 }, d = { Id = "sad_streamer", Mutation = "Normal", Copies = 1 },
			e = { Id = "the_algorithm", Mutation = "Normal", Copies = 1 },
		} }
		return p
	end
	w.phase = function() return w.state:GetAttribute("Phase") end
	return w
end
local w = newWorld()
local Config, Plan = w.Config, w.Plan
local C = Config.Concert

----------------------------------------------------------------------
-- Texts
----------------------------------------------------------------------
local seen, texts = {}, 0
for _, list in { Plan.Lyrics, Plan.TomatoLines, Plan.RoseLines } do
	for _, text in list do
		texts += 1
		check(#text <= Plan.MAX_LENGTH and not text:find("[^\32-\126]"), "line: " .. text)
		check(not seen[text], "said twice: " .. text)
		seen[text] = true
	end
end
for seed = 0, #Plan.Lyrics - 1 do
	local sung = {}
	for n = 0, math.floor(C.ShowSeconds / Plan.LyricSeconds) do
		local text = Plan.Lyric(seed, n * Plan.LyricSeconds + 0.1)
		check(not sung[text], "the same lyric twice in one song: " .. text)
		sung[text] = true
	end
end
local names, longest, songs = {}, "", {}
for seed = 0, 3000 do
	local inf = Config.InfluencerList[seed % #Config.InfluencerList + 1]
	local name = Plan.BandName({ inf.Id, "ksy" }, seed)
	names[name] = true
	songs[Plan.Song(seed)] = true
	if #name > #longest then longest = name end
end
local different = 0
for _ in names do different += 1 end
check(#longest <= 34, "band name too long: " .. longest)
check(different > 900, "only " .. different .. " band names")
for _, song in Plan.Songs do check(songs[song], "never played: " .. song) end
check(Plan.BandName({ "ksy" }, 77) == Plan.BandName({ "ksy" }, 77), "same seed, same name")
check(Plan.BandName({}, 5) ~= "", "name without a singer")
print(`{texts} lines, {different} band names, longest "{longest}"`)

----------------------------------------------------------------------
-- Places and hype
----------------------------------------------------------------------
for i = 0, 10 do
	for j = 0, 10 do
		local at = Plan.JoinSpot(i / 10, j / 10)
		check(Plan.AtShow(at + V3.new(0, 3, 0)), "JOIN spot is not at the show")
		check(at.Z > 276.5 and at.Z < 294, "JOIN spot on the road or in the stage: " .. at.Z)
	end
end
for i = 1, #Plan.Roles do
	local d = Plan.Stage:PointToObjectSpace(Plan.Spot(i).Position)
	check(math.abs(d.X) < 13 and d.Z > -8 and d.Z < 7, Plan.Roles[i].Id .. " stands off the stage")
end
check(not Plan.AtShow(V3.new(-610, 3, 221)) and not Plan.AtShow(V3.new(0, 3, 44)), "bases and the spawn are not at the show")
local busy = C.ShowSeconds * C.DancePerSecond + C.ThrowMax * C.ThrowPoints
print(("hype: watching %.0f%%, 1 busy fan %.0f%%, 2 %.0f%%, 3 %.0f%%"):format(
	Plan.Hype(C.ShowSeconds * C.WatchPerSecond) * 100, Plan.Hype(busy) * 100, Plan.Hype(busy * 2) * 100, Plan.Hype(busy * 3) * 100))
check(Plan.Hype(busy) >= 0.5 and Plan.Hype(busy) < 0.75, "alone: good, but not legendary")
check(Plan.Hype(busy * 2) > 0.75, "two busy fans make a legend")
check(C.ShowSeconds * C.WatchPerSecond < C.FanPoints, "just standing there must not pay")
check(Plan.Verdict(0, 0, 0).Title == "AWKWARD SILENCE" and Plan.Verdict(0.9, 9, 2).Title == "LEGENDARY SHOW", "verdicts")
check(Plan.Verdict(0.9, 2, 9) == Plan.Viral and Plan.Verdict(0.1, 0, 2) ~= Plan.Viral, "viral verdict")

----------------------------------------------------------------------
-- Booking rules
----------------------------------------------------------------------
local wendy = w.join("Wendy", V3.new(0, 3, 44))
local fan, watcher = w.join("Fan"), w.join("Watcher")
w.run(w.service, 1)
for what, uids in { none = {}, one = { "a" }, twice = { "a", "a" }, foreign = { "a", "zz" }, five = { "a", "b", "c", "d", "e" }, junk = { 1, true } } :: { [string]: any } do
	w.ask(wendy, "Book", uids, 5)
	check(w.phase() == "Idle", "booked with a wrong list: " .. what)
end
w.ask(wendy, "Book", "a", 5)
w.ask(wendy, "Book", { "a", "b" }, 0 / 0)
w.ask(wendy, "Book", { "a", "b" }, -1)
w.ask(wendy, "Book", { "a", "b" })
check(w.phase() == "Idle", "booked with a wrong seed")
wendy:SetAttribute("CarryingInfluencer", "x")
w.ask(wendy, "Book", { "a", "b" }, 5)
check(w.phase() == "Idle" and w.told(wendy, "loot home"), "loot thief teleported")
wendy:SetAttribute("CarryingInfluencer", nil)
w.workspace:SetAttribute("BossActive", true)
w.ask(wendy, "Book", { "a", "b" }, 5)
check(w.phase() == "Idle", "concert during the boss fight")
w.workspace:SetAttribute("BossActive", nil)

w.ask(wendy, "Book", { "c", "a", "b" }, 5)
check(w.phase() == "Intro" and w.workspace:GetAttribute("ConcertActive"), "booking works")
check(Plan.AtShow(w.at(wendy)), "the owner is brought to the stage")
check(string.sub(w.state:GetAttribute("Band"), 1, 11) == "crypto_chad", "the singer comes first")
check(#string.split(w.state:GetAttribute("Band"), ";") == 3 and wendy:GetAttribute("BandOnStage"), "three on stage")
w.ask(fan, "Book", { "a", "b" }, 5)
check(w.state:GetAttribute("OwnerId") == wendy.UserId, "somebody else took the stage")

----------------------------------------------------------------------
-- The show
----------------------------------------------------------------------
w.ask(fan, "Throw", "Rose")
check(#w.fired == 0, "throwing before the show")
w.run(w.service, C.IntroSeconds + 0.3)
check(w.phase() == "Show", "the show starts")
w.ask(fan, "Throw", "Brick")
check(#w.fired == 0, "unknown thing thrown")
fan.Character:SetAttribute("Emote", "robot")
local far = w.join("Far", V3.new(0, 3, 44))
w.run(w.service, C.ShowSeconds - 1, function()
	w.ask(fan, "Throw", "Rose") -- every tick: the gap limits it
	w.ask(far, "Throw", "Tomato")
end)
local thrown = #w.fired
check(thrown > 40 and thrown <= C.ShowSeconds / C.ThrowGap + 1, "throws: " .. thrown)
for _, e in w.fired do
	check(e[4] == fan.UserId and e[6] >= 1 and e[6] <= 3, "a throw from nowhere or at nobody")
end
check(w.state:GetAttribute("Roses") == C.ThrowMax and w.state:GetAttribute("Tomatoes") == 0, "only the first throws count")
w.run(w.service, 1.5)
check(w.phase() == "End", "the show ends")
local hype = w.state:GetAttribute("Hype")
check(math.abs(hype - Plan.Hype(busy + 2 * C.ShowSeconds * C.WatchPerSecond)) < 0.04, "hype " .. hype) -- Wendy and Watcher only watch
check(w.cash[wendy] == math.max(C.OwnerCashMin, math.floor(100 * (C.OwnerSeconds + C.HypeSeconds * hype))), "owner paid by hype: " .. tostring(w.cash[wendy]))
check(w.cash[fan] == math.max(C.FanCashMin, 100 * C.FanSeconds) and w.fame[fan] == C.FanFame + C.TopFanFame, "best fan paid")
check(w.state:GetAttribute("TopFan") == "Fan", "best fan named")
check(w.cash[watcher] == nil and w.cash[far] == nil, "standing around or being far away doesn't pay")
check(#w.reports == 1 and w.reports[1][1] == "concert", "in the news")
local n = 0
for _ in wendy.data.Influencers do n += 1 end
check(n == 5 and wendy.data.Influencers.a.Copies == 3, "the band still belongs to its owner")

w.run(w.service, C.EndSeconds + 0.3)
check(w.phase() == "Idle" and wendy:GetAttribute("BandOnStage") == nil and fan:GetAttribute("AtConcert") == nil, "all cleaned up")
w.ask(fan, "Book", { "a", "b" }, 9)
check(w.phase() == "Idle", "the stage rests")
w.run(w.service, C.RestSeconds)
w.ask(wendy, "Book", { "a", "b" }, 9)
check(w.phase() == "Idle" and w.told(wendy, "nap"), "the owner rests longer")

----------------------------------------------------------------------
-- The owner leaves in the middle, a player hurries in with JOIN
----------------------------------------------------------------------
w.ask(fan, "Book", { "a", "b", "c", "d" }, 9)
check(w.phase() == "Intro", "the next band may play")
w.ask(far, "Join")
check(Plan.AtShow(w.at(far)), "JOIN brings people")
w.run(w.service, 10)
local before = w.cash[fan]
w.kick(fan)
w.run(w.service, C.ShowSeconds + 1)
check(w.phase() == "End", "the band plays on without the owner")
check(w.cash[fan] == before, "nobody pays a player who left")
check(w.service.ForceStart(far) == true and w.phase() == "Intro", "dev console: at once")
check(w.warnings == 0, "no warnings")

if failed > 0 then
	print(failed .. " failed")
	process.exit(1)
end
print("concert_test: OK")
