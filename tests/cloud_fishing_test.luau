-- Cloud fishing: the catch list, the odds and prizes, the edges, and the whole server flow on mocked Roblox APIs.
-- Run from the repo root with Lune: `lune run tests/cloud_fishing_test`
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local V3 = roblox.Vector3
local Game = require("./lib/island_game")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local zone = { Id = "hub", Name = "Creator Island", Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340, MinLevel = 0 }
local w = Game.new(zone)
local EDGE = V3.new(-236, 3, -334) -- behind the hut

-- what this service needs on top of the shared fake
local saves: { [any]: any } = {}
local missions, news = {}, {}
local allowed = true
w.registry.DataService.Get = function(_, p)
	saves[p] = saves[p] or { Cash = 0, Stats = {}, Fishing = { Rod = 1, Log = {}, Pages = {} } }
	return saves[p]
end
w.registry.DataService.SpendCash = function(_, p, n)
	if saves[p].Cash < n then return false end
	saves[p].Cash -= n
	return true
end
w.registry.DataService.QueuePush = function() end
w.registry.MissionService = { AddPending = function(_, p, title, reward) table.insert(missions, { p, title, reward }) end }
w.registry.NewsService = { Report = function(_, kind, p, info) table.insert(news, { kind, p, info }) end }
-- called with a dot, like the real one
w.registry.PaidPolicyService = { CanSpendOnRandom = function(p) assert(p.ClassName == "Player", "wrong argument") return allowed, "Not here." end }
w.players.GetPlayerFromCharacter = function(_, char)
	for _, p in w.players.list do if p.Character == char then return p end end
	return nil
end

local Config, Plan = w.load("Config"), w.load("CloudFishing")
local C = Config.CloudFishing
local blocked = false
Plan.Blocked = function() return blocked end
w.inst("Folder", "Map", w.workspace)

----------------------------------------------------------------------
-- The list
----------------------------------------------------------------------
do
	local seen, count = {}, 0
	local function one(c: any, from: string)
		check(not seen[c.Id], "id used twice: " .. c.Id)
		check(not string.find(c.Id, ";"), "id with a ;: " .. c.Id)
		seen[c.Id] = true
		check(C.Tiers[c.Tier] and Plan.TierLook[c.Tier], c.Id .. ": unknown tier")
		check(c.Kg[1] <= c.Kg[2] and #c.Joke <= 60 and #c.Name <= 24, c.Id .. ": weight or text (" .. from .. ")")
	end
	for _, c in Plan.Shared do one(c, "shared") end
	for _, page in Plan.Pages do
		local tiers = {}
		for _, c in page.Catches do
			one(c, page.Zone)
			count += 1
			tiers[c.Tier] = (tiers[c.Tier] or 0) + 1
		end
		check(#page.Catches == 5 and tiers.Common == 2 and tiers.Rare == 1 and tiers.Epic == 1 and tiers.Legendary == 1, page.Zone .. ": wrong set of creatures")
		check(page.Catches[5].Tier == "Legendary", page.Zone .. ": the legendary is last (ForceBite)")
		check(Config.Crates[C.PageCrates[page.Zone]], page.Zone .. ": no crate for the page")
		check(C.MinPerSecond[page.Zone], page.Zone .. ": no minimum income")
		for id in C.Crates[page.Zone] or Config.BiomeCrates[page.Zone] or {} do
			check(Config.Crates[id], page.Zone .. ": unknown crate " .. id)
		end
		check(C.Crates[page.Zone] or Config.BiomeCrates[page.Zone], page.Zone .. ": no crates in its clouds")
	end
	check(count == Plan.Total and count == 60, "total")
end

----------------------------------------------------------------------
-- Odds and money
----------------------------------------------------------------------
do
	local last = 0
	for level, rod in C.Rods do
		local sum, seconds, legendary, wait = 0, 0, 0, (C.WaitMin + C.WaitMax) / 2 * rod.Wait
		for _, e in Plan.Odds("hub", rod.Luck) do
			sum += e.Chance
			seconds += e.Chance * C.Tiers[e.Catch.Tier].Seconds * 0.97
			if e.Catch.Tier == "Legendary" then legendary += e.Chance end
		end
		check(math.abs(sum - 1) < 1e-6, "odds add up to 1")
		check(legendary > last, "a better rod finds more legendaries")
		last = legendary
		-- casting 2 s + wait + bite 0.8 s + reeling 4 s: never better than about 1.2x income on top
		local rate = seconds / (2 + wait + 0.8 + 4)
		print(("rod %d: %.1f s of income per catch, x%.2f income while fishing, legendary 1 in %d"):format(level, seconds, rate, 1 / legendary))
		check(rate > 0.25 and rate < 1.2, "fishing pays too little or too much")
	end
	-- the roll follows the list
	local hits = {}
	for i = 0, 9999 do
		local c = Plan.Pick("hub", 1, (i + 0.5) / 10000)
		hits[c.Id] = (hits[c.Id] or 0) + 1
	end
	for _, e in Plan.Odds("hub", 1) do
		check(math.abs((hits[e.Catch.Id] or 0) / 10000 - e.Chance) < 0.001, "roll of " .. e.Catch.Id)
	end
	check(Plan.Pick("hub", 1, 1) ~= nil and Plan.Pick("nowhere", 1, 0.5).Zone == nil, "roll at the end / unknown island")
end

----------------------------------------------------------------------
-- Reeling in
----------------------------------------------------------------------
for tier in C.Tiers do
	for _, rod in C.Rods do
		for _ = 1, 40 do
			for _, r in Plan.Rounds(tier, rod.Width, math.random) do
				check(r.Center - r.Width / 2 >= 0 and r.Center + r.Width / 2 <= 1, tier .. ": green field over the edge of the bar")
				check(not Plan.Hit(r, 0), tier .. ": a tap at the very start counts")
				local open = 0
				for i = 0, 200 do if Plan.Hit(r, i / 200 * r.Period) then open += r.Period / 200 end end
				check(open / 2 > 0.12, tier .. ": less than 0.12 s to hit the field")
				check(open < r.Period * 0.6, tier .. ": hits nearly always")
			end
		end
	end
end

----------------------------------------------------------------------
-- Edges
----------------------------------------------------------------------
check(Plan.Spot(zone, V3.new(0, 3, 0)) == nil, "middle of the island")
check(Plan.Spot(zone, V3.new(0, 40, -334)) == nil, "high over the edge")
check(Plan.Spot(zone, V3.new(0, 3, -345)) == nil, "outside")
check(Plan.Spot(zone, V3.new(898, 3, 338)) == nil, "the cut-off corner is air")
for i = 0, 359 do -- walk around the whole island 6 studs from its edge
	local a = math.rad(i)
	local p = V3.new(math.cos(a), 0, math.sin(a)) * 2000
	p = V3.new(math.clamp(p.X, -894, 894), 3, math.clamp(p.Z, -334, 334))
	local cx, cz = math.abs(p.X) - 810, math.abs(p.Z) - 250
	if cx > 0 and cz > 0 then
		local k = 84 / math.sqrt(cx * cx + cz * cz)
		p = V3.new(math.sign(p.X) * (810 + cx * k), 3, math.sign(p.Z) * (250 + cz * k))
	end
	local float = Plan.Spot(zone, p)
	check(float, "no spot at " .. tostring(p))
	if float then
		local _, gap = Plan.Edge(zone, float)
		check(math.abs(gap + Plan.Cast) < 0.1, "float is not " .. Plan.Cast .. " studs out: " .. gap)
	end
end

----------------------------------------------------------------------
-- Server
----------------------------------------------------------------------
local S = w.load("CloudFishingService")
S:Init()
local function newPlayer(name: string, at: any): any
	local p = w.player(name, at or EDGE)
	p.Character:FindFirstChildOfClass("Humanoid").UnequipTools = function() end
	return p
end
local function last(p: any): any
	for i = #w.fired, 1, -1 do
		if w.fired[i][1] == "FishState" and w.fired[i][2] == p then return w.fired[i][3] end
	end
	return nil
end
local function phase(p: any): string? return p:GetAttribute("FishingPhase") end
local function toBite(p: any)
	S._act(p, "Cast")
	for _ = 1, 2000 do
		w.run(S, 0.1)
		if phase(p) ~= "Wait" then break end
	end
end
-- a player who hits every field in the middle
local function reel(p: any): any
	S._act(p, "Tap", w.clock)
	for _ = 1, 300 do
		local s = S._sessions[p]
		if not s then break end
		if w.clock > s.Start and Plan.Hit(s.Rounds[s.Round], w.clock - s.Start) then S._act(p, "Tap", w.clock) end
		w.run(S, 0.1)
	end
	return last(p)
end
local function force(id: string)
	Plan.Pick = function() return Plan.ById[id] end
end
local realPick = Plan.Pick

do -- a normal catch
	local p = newPlayer("Ann")
	force("wifish")
	toBite(p)
	check(phase(p) == "Bite" and last(p).Phase == "Bite", "bite")
	check(typeof(p:GetAttribute("Fishing")) == "Vector3" and p:GetAttribute("FishingRod") == 1, "attributes for the others")
	local info = reel(p)
	check(info.Phase == "Caught" and info.Id == "wifish" and info.New and info.Cash > 0, "caught")
	check(w.cash[p] == info.Cash and w.fame[p] == C.Tiers.Common.Fame + C.NewFame, "paid")
	check(info.Cash >= 100 * 3 * 0.8 - 1 and info.Cash <= 100 * 3 * 1.3 + 1, "3 seconds of income: " .. info.Cash)
	local e = saves[p].Fishing.Log.wifish
	check(e.N == 1 and e.Kg == info.Kg and saves[p].Stats.CloudCatches == 1, "written down")
	check(p:GetAttribute("Fishing") == nil and string.split(p:GetAttribute("FishingCatch"), ";")[1] == "wifish", "shown over the head")
	w.run(S, 4)
	check(p:GetAttribute("FishingCatch") == nil, "and gone again")
	toBite(p)
	local again = reel(p)
	check(not again.New and e.N == 2 and again.Record == (again.Kg > info.Kg) and e.Kg == math.max(info.Kg, again.Kg), "second one")
end

do -- no taps, wrong taps, cheats
	local p = newPlayer("Bob")
	force("fluffin")
	toBite(p)
	w.run(S, 3)
	check(last(p).Phase == "Lost" and w.cash[p] == nil, "sleeping at the bite")
	-- an auto clicker
	for _ = 1, 600 do
		S._act(p, "Cast")
		S._act(p, "Tap", w.clock)
		w.run(S, 0.1)
	end
	check(w.cash[p] == nil, "auto clicker gets nothing")
	S._act(p, "Stop")
	w.run(S, 2)
	-- misses
	toBite(p)
	S._act(p, "Tap", w.clock)
	for _ = 1, 60 do
		local s = S._sessions[p]
		if not s then break end
		if w.clock > s.Start and not Plan.Hit(s.Rounds[s.Round], w.clock - s.Start) then S._act(p, "Tap", w.clock) end
		w.run(S, 0.1)
	end
	check(last(p).Phase == "Lost" and not S._sessions[p] and w.cash[p] == nil, "three misses")
	-- nonsense taps and a time from the future or the past
	w.run(S, 2)
	toBite(p)
	S._act(p, "Tap", w.clock)
	local s = S._sessions[p]
	w.run(S, 0.1)
	for _, bad in { 0 / 0, "x", w.clock - 50, w.clock + 50 } do S._act(p, "Tap", bad) end
	S._act(p, "Tap", nil)
	check(s.Round == 1 and s.Misses == 0, "nonsense taps count")
	w.run(S, C.ReelSeconds + 2)
	check(last(p).Phase == "Lost" and not S._sessions[p], "the line snaps")
	S._act(p, "BuyRod", 0 / 0)
	S._act(p, "BuyRod", 1.5)
	S._act(p, "Dance", {})
end

do -- places and reasons
	local p = newPlayer("Cid", V3.new(0, 3, 0))
	S._act(p, "Cast")
	check(not S._sessions[p] and w.told(p, "Stand at the edge"), "middle of the island")
	w.move(p, EDGE)
	w.clock += 5
	blocked = true
	S._act(p, "Cast")
	check(not S._sessions[p] and w.told(p, "in the way"), "bridge")
	blocked = false
	p.carrying = true
	w.clock += 5
	S._act(p, "Cast")
	check(not S._sessions[p] and w.told(p, "hands are full"), "carrying loot")
	p.carrying = false
	local function starts(): boolean
		w.clock += 5
		S._act(p, "Cast")
		return S._sessions[p] ~= nil
	end
	for name, act in {
		walk = function() w.move(p, EDGE + V3.new(8, 0, 0)) end,
		knocked = function() p.knocked = true end,
		pinned = function() p.Character:SetAttribute("Pinned", "trap") end,
		game = function() p.Character:SetAttribute("InDomainClash", true) end,
		seat = function() p.Character:FindFirstChildOfClass("Humanoid").SeatPart = true end,
		death = function() p.Character:FindFirstChildOfClass("Humanoid").Health = 0 end,
	} do
		check(starts(), name .. ": no cast before it")
		act()
		w.run(S, 0.2)
		check(not S._sessions[p] and p:GetAttribute("Fishing") == nil, name .. ": still fishing")
		w.move(p, EDGE)
		p.knocked = false
		p.Character:SetAttribute("Pinned", nil)
		p.Character:SetAttribute("InDomainClash", nil)
		local hum = p.Character:FindFirstChildOfClass("Humanoid")
		hum.SeatPart, hum.Health = nil, 100
	end
	check(starts(), "casts again")
	w.kick(p)
	check(S._sessions[p] == nil, "left the game")
	w.run(S, 1)
end

do -- a crate, no room for a crate, an empty spot
	local p = newPlayer("Dot")
	force("crate")
	toBite(p)
	local info = reel(p)
	local crate = w.crates[#w.crates]
	check(info.Crate and info.Cash == 0 and crate and crate.Opts.Owner == p, "crate")
	local _, gap = Plan.Edge(zone, crate.At)
	check(gap > 5, "the crate lands on the island")
	w.noRoom = true
	w.run(S, 1)
	toBite(p)
	info = reel(p)
	check(not info.Crate and info.Cash > 0, "cash when there is no room")
	w.noRoom = false
	force("boot")
	for _ = 1, C.SpotCatches do
		w.run(S, 1)
		toBite(p)
		reel(p)
	end
	w.run(S, 1)
	S._act(p, "Cast")
	check(last(p).Empty == true, "the spot is empty")
	S._act(p, "Stop")
	w.move(p, EDGE + V3.new(C.SpotRadius + 5, 0, 0))
	w.run(S, 1)
	S._act(p, "Cast")
	check(last(p).Empty == false, "a new spot")
	S._act(p, "Stop")
end

do -- a full page, once; the news; the dev button
	local p = newPlayer("Eve")
	for _ = 1, 2 do
		for _, c in Plan.PageOf.hub.Catches do
			force(c.Id)
			w.run(S, 1)
			toBite(p)
			check(reel(p).Phase == "Caught", "page: " .. c.Id)
		end
	end
	check(#missions == 1 and missions[1][3].CrateId == C.PageCrates.hub and saves[p].Fishing.Pages.hub, "page prize, once")
	check(#news == 2 and news[1][1] == "fish" and news[1][3].i == Plan.PageOf.hub.Catches[5].Name, "legendaries are news")
	Plan.Pick = realPick
	w.move(p, V3.new(100, 3, 50))
	p.Character:FindFirstChildOfClass("Humanoid").Sit = false
	check(S.ForceBite(S, p) and S.ForceBite(p), "dev button, also twice")
	w.run(S, 1)
	check(phase(p) == "Bite" and math.abs(w.at(p).X - Plan.HutX) < 1, "a legendary bites at the hut")
	S._act(p, "Stop")
end

do -- rods
	local p = newPlayer("Fay")
	S._act(p, "BuyRod", 2)
	check(saves[p].Fishing.Rod == 1 and w.told(p, "Not enough cash"), "no money")
	saves[p].Cash = 600_000
	allowed = false
	S._act(p, "BuyRod", 2)
	check(saves[p].Fishing.Rod == 1 and saves[p].Cash == 600_000 and w.told(p, "Not here."), "not allowed in this country")
	allowed = true
	S._act(p, "BuyRod", 3)
	check(saves[p].Fishing.Rod == 3 and saves[p].Cash == 100_000, "bought")
	S._act(p, "BuyRod", 2)
	S._act(p, "BuyRod", 3)
	S._act(p, "BuyRod", 99)
	check(saves[p].Fishing.Rod == 3 and saves[p].Cash == 100_000, "no way back, no paying twice")
	-- a broken or old save
	saves[p].Fishing = nil
	S._act(p, "Cast")
	check(S._sessions[p] and saves[p].Fishing.Rod == 1, "old save")
end

check(w.warnings == 0, "warnings: " .. w.warnings)
if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("cloud_fishing_test: OK")
