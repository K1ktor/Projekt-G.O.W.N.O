-- Car radio: the texts and the clock (Shared/Radio), its tracks and sounds, and the real RadioService on a fake Roblox
-- (who may turn the knob, saving, news for the DJs). Run from the repo root: `lune run tests/radio_test`
local luau = require("@lune/luau")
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

local w = Game.new({ Id = "hub", Name = "Hub", MinLevel = 0, Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340 })
local Radio, Music = w.load("Radio"), w.load("MusicConfig")
local Library = luau.load(fs.readFile("src/shared/Sounds.luau"), { debugName = "Sounds", injectGlobals = true, environment = {
	game = { GetService = function() return {} end },
} })().Library

----------------------------------------------------------------------
-- Texts
----------------------------------------------------------------------
local licensed = {}
for _, list in Music.Playlists do
	for _, track in list do
		licensed[track.Id] = true
	end
end
local seen = {}
local function line(where: string, text: string)
	check(#text <= Radio.MAX_LENGTH, where .. ": too long: " .. text)
	check(not string.find(text, "[\128-\255]"), where .. ": the voice can't read: " .. text)
	check(not seen[text], where .. ": twice: " .. text)
	seen[text] = true
end
for _, s in Radio.List do
	local where = s.Name
	for _, list in { s.Hello, s.Talk, s.Ads } do
		check(#list >= 3, where .. ": too few lines")
		for _, text in list do
			line(where, text)
			check(not string.find(text, "{"), where .. ": a gap nobody fills: " .. text)
		end
	end
	for _, text in s.News do
		line(where, text)
		check(select(2, string.gsub(text, "{n}", "")) == 1, where .. ": news needs {n} once: " .. text)
	end
	for _, kind in Radio.DriveKinds do
		check(s.Drive[kind] and #s.Drive[kind] >= 1, where .. ": nothing to say about " .. kind)
		for _, text in s.Drive[kind] or {} do
			line(where, text)
		end
	end
	for kind in s.Drive do
		check(table.find(Radio.DriveKinds, kind), where .. ": nobody asks for " .. kind)
	end
	check(math.abs(s.Voice.Pitch) <= 12 and s.Voice.Speed >= 0.5 and s.Voice.Speed <= 2, where .. ": voice limits of Roblox")
	local jingle = Library[s.Jingle]
	check(jingle, where .. ": no jingle")
	for _, layer in jingle and jingle.Layers or {} do
		check(Library[layer[1]], s.Jingle .. ": no layer " .. layer[1])
	end
	local def = Music.Radio[s.Id]
	check(def and #def.Tracks >= 3 and def.Speed > 0.5 and def.Speed < 1.6, where .. ": tracks")
	for _, track in def and def.Tracks or {} do
		check(licensed[track.Id], where .. ": a track that is not in the licensed playlists: " .. track.Id)
	end
end
check(Library.RadioStatic, "no static")

-- facts: every kind exists in the news, and fits into every station even with long names
local NewsLines = luau.load(fs.readFile("src/server/NewsLines.luau"), { debugName = "NewsLines" })()
local vars = { p = "Twentylettersplayer1", i = "Billionaire Raccoon", n = "123", t = "Sky Highway" }
for kind in Radio.Facts do
	check(NewsLines.Kinds[kind], "no such news: " .. kind)
	local fact = Radio.Fact(kind, vars)
	check(fact and not string.find(fact, "[{}]"), kind .. ": gaps")
	for _, s in Radio.List do
		for turn = 1, #s.News do
			local text = Radio.News(s.Id, fact, turn)
			check(string.find(string.lower(text), string.lower(fact), 1, true) and not string.find(text, "{") and #text <= 200, "news: " .. text)
		end
	end
end
check(Radio.Fact("secret", { i = "X" }) == nil and Radio.Fact("join", vars) == nil, "no fact without its names, no fact about nothing")
check(string.find(Radio.News("ads", "the giant crab is beaten", 1), "The giant") or string.find(Radio.News("ads", "the giant crab is beaten", 2), "The giant"), "a sentence starts big")
check(Radio.News("granny", "50% %1 off", 0) and true, "signs in names")

----------------------------------------------------------------------
-- Knob and clock
----------------------------------------------------------------------
local id, round = Radio.Default, {}
for _ = 1, #Radio.List + 1 do
	round[id] = true
	id = Radio.Next(id)
end
check(id == Radio.Default and round[Radio.Off], "the knob goes round, off included")
check(Radio.Next("gone") == Radio.List[1].Id and Radio.Next(nil) == Radio.List[1].Id, "unknown station")
check(Radio.Has("off") and not Radio.Has(5) and not Radio.Has("x") and Radio.Get("off") == nil, "Has / Get")

local T = 1_798_225_000
for _, s in Radio.List do
	local n = #Music.Radio[s.Id].Tracks
	local before = nil
	for t = T, T + 4000, 10 do
		local index, elapsed = Radio.TrackAt(s.Id, t, n)
		check(index >= 1 and index <= n and elapsed >= 0 and elapsed < Radio.Slot, s.Id .. ": track")
		if before and Radio.SlotOf(s.Id, t) ~= before[1] then
			check(index ~= before[2], s.Id .. ": the same track twice")
		end
		before = { Radio.SlotOf(s.Id, t), index }
	end
	-- jokes: nothing twice in a row, all of them come within a while
	local heard, last, ads, count = {}, nil, 0, 0
	for i = 0, 200 do
		local number, ago, text, ad = Radio.BreakAt(s.Id, T + i * Radio.BreakEvery)
		check(text and text ~= last and ago >= 0 and ago < Radio.BreakEvery and number, s.Id .. ": joke")
		last, heard[text] = text, true
		ads += if ad then 1 else 0
	end
	for _ in heard do
		count += 1
	end
	check(count == #s.Talk + #s.Ads and ads > 60 and ads < 75, s.Id .. ": lines that never come: " .. count)
	for turn = 1, 20 do
		check(Radio.HelloLine(s.Id, turn), "hello")
		for _, kind in Radio.DriveKinds do
			check(Radio.DriveLine(s.Id, kind, turn), kind)
		end
	end
end

----------------------------------------------------------------------
-- RadioService
----------------------------------------------------------------------
w.clock = 1000
w.env.os = setmetatable({ clock = function() return w.clock end }, { __index = os })
local datas = {}
w.registry.DataService.Get = function(a, b) return datas[b or a] end
w.registry.VehicleService = { GetVehicle = function(p) return p.car end }
local listener: any = nil
w.registry.NewsService = { Listen = function(fn) listener = fn end }
w.players.GetPlayerByUserId = function(_, userId)
	for _, p in w.players.list do
		if p.UserId == userId then return p end
	end
	return nil
end
local vehicles = w.inst("Folder", "Vehicles", w.replicated) -- the fake has one object for all services
local added: any = nil
vehicles.ChildAdded = { Connect = function(_, fn) added = fn end }
w.replicated.WaitForChild = function(self, name) return self:FindFirstChild(name) end
local Service = w.load("RadioService")
Service:Init()
pcall(Service.Start, Service) -- the loop ends at the first task.wait of the fake
local function run(seconds: number)
	for _ = 1, seconds do
		w.clock += 1
		-- one round of the loop: Start again only runs the step (no cars, the same listener)
		pcall(Service.Start, Service)
	end
end

local function driver(name: string, userId: number, saved: any): any
	local p = w.player(name, V3.new(0, 0, 0))
	p.UserId = userId
	datas[p] = { Radio = saved }
	local car = w.inst("Model", "Car", vehicles)
	car:SetAttribute("OwnerUserId", userId)
	added(car)
	p.car = car
	p.Character:FindFirstChildOfClass("Humanoid").SeatPart = w.inst("VehicleSeat", "Seat", car)
	return p
end
local a, b = driver("Ann", 1, "snail"), driver("Bob", 2, "deleted station")
check(a.car:GetAttribute("Radio") == "snail", "the saved station")
check(b.car:GetAttribute("Radio") == Radio.Default, "an unknown one becomes the default")
local tune = w.remote("RadioTune").OnServerEvent
tune:Fire(a, "granny")
check(a.car:GetAttribute("Radio") == "granny" and datas[a].Radio == "granny", "tuned and saved")
tune:Fire(a, "ads")
check(a.car:GetAttribute("Radio") == "granny", "too fast")
w.clock += 1
for _, junk in { "nope", 5, {}, false } do
	tune:Fire(a, junk)
end
check(a.car:GetAttribute("Radio") == "granny", "junk")
a:SetAttribute("InRace", "block")
tune:Fire(a, "ads")
check(a.car:GetAttribute("Radio") == "granny", "not in a race")
a:SetAttribute("InRace", nil)
tune:Fire(a, "off")
check(a.car:GetAttribute("Radio") == "off" and datas[a].Radio == "off", "off")
b.Character:FindFirstChildOfClass("Humanoid").SeatPart = nil
tune:Fire(b, "ads")
check(b.car:GetAttribute("Radio") == Radio.Default, "not from outside of the car")
b.Character:FindFirstChildOfClass("Humanoid").SeatPart = a.car:FindFirstChild("Seat")
tune:Fire(b, "ads")
check(b.car:GetAttribute("Radio") == Radio.Default and a.car:GetAttribute("Radio") == "off", "not from another car")

local state = w.replicated:FindFirstChild("RadioState")
listener("secret", a, { i = "Mr Feast" })
listener("join", a)
listener("crown", b)
run(10)
check(state:GetAttribute("Seq") == nil, "news wait until the banner is gone")
run(6)
check(state:GetAttribute("Seq") == 1 and state:GetAttribute("Fact") == "Ann found Mr Feast, and that one is a Secret", "the first news")
run(15)
check(state:GetAttribute("Seq") == 1, "a pause between two")
run(15)
check(state:GetAttribute("Seq") == 2 and string.find(state:GetAttribute("Fact"), "Bob has a crown"), "the second one")
check(w.warnings == 0, "warnings")

print(if failed == 0 then "radio_test: OK" else ("radio_test: %d failed"):format(failed))
process.exit(if failed == 0 then 0 else 1)
