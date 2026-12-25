-- Fireworks and the New Year show: the list and its pictures, buying and shooting, dates, the show, limits of the drawing.
-- Run from the repo root: `lune run tests/fireworks_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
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

local w = Game.new({ Id = "hub", Name = "Creator Island", Center = V3.zero, HalfX = 900, HalfZ = 340, MinLevel = 0 })
local saves = {}
w.registry.DataService = {
	Get = function(_, p) return saves[p] end,
	SpendCash = function(_, p, n)
		if saves[p].Cash < n then return false end
		saves[p].Cash -= n
		return true
	end,
	QueuePush = function() end,
}
local news = {}
w.registry.NewsService = { Report = function(_, kind, player, vars) table.insert(news, { kind, player, vars }) end }
local F, NY = w.load("Fireworks"), w.load("NewYear")

----------------------------------------------------------------------
-- List and pictures
----------------------------------------------------------------------
local DOTS = { 90, 160, 320 } -- FireworkSky: Off, Low, Full
local DENSITY = { 0.55, 0.7, 1 }
local price = 0
for _, def in F.List do
	check(def.Price > price, def.Id .. ": dearer than the one before")
	price = def.Price
	check(def.Shots[1].T == 0 and F.Seconds(def) <= 8, def.Id .. ": length")
	for _, shot in def.Shots do
		check(shot.Shape == "Ball" or shot.Shape == "Willow" or #F.Dots(shot.Shape, shot.Text, 1) > 0, `{def.Id}: {shot.Shape} has a picture`)
	end
end
local function fits(name: string, shape: string, text: string?)
	for i, density in DENSITY do
		local dots = F.Dots(shape, text, density)
		check(#dots >= 8 and #dots <= DOTS[i], `{name}: {#dots} dots at density {density}`)
		for _, d in dots do
			check(d.X == d.X and math.abs(d.Y) <= 1.05, name .. ": dot outside")
		end
	end
end
for shape in F.Pictures do fits(shape, shape) end
fits("VIRAL", "Text", "VIRAL")
for year = 2026, 2040 do fits(tostring(year), "Text", tostring(year)) end
local letters = #F.Dots("Text", "2027", 1)
check(letters > #F.Dots("Text", "202", 1), "every letter is drawn")

----------------------------------------------------------------------
-- Buying and shooting
----------------------------------------------------------------------
local service = w.load("FireworkService")
local function act(p: any, ...: any)
	w.clock += 0.13

	service._action(p, ...)
end
w.registry.FireworkService = service
local a, b = w.player("A", V3.new(0, 3, 0)), w.player("B", V3.new(50, 3, 0))
saves[a], saves[b] = { Cash = 1000, Fireworks = { Stock = { pop = 3 } } }, { Cash = 0 }
local function shots(): number
	local n = 0
	for _, f in w.fired do n += if f[1] == "FireworkLaunch" then 1 else 0 end
	return n
end
act(a, "Buy", "pop")
check(saves[a].Cash == 750 and F.Count(saves[a], "pop") == 4, "bought")
act(a, "Buy", "bigone")
act(a, "Buy", "nope")
act(a, "Buy", {})
check(saves[a].Cash == 750 and F.Count(saves[a], "bigone") == 0, "no cash / unknown")
act(a, "Launch", "pop")
check(shots() == 1 and F.Count(saves[a], "pop") == 3, "shot: one used")
act(a, "Launch", "pop")
check(shots() == 1 and F.Count(saves[a], "pop") == 3, "not two at once, nothing lost")
act(b, "Launch", "pop")
check(shots() == 1, "nothing in the pocket, nothing in the sky")
w.clock += 10
a:SetAttribute("InRace", true)
act(a, "Launch", "pop")
a:SetAttribute("InRace", nil)
check(shots() == 1 and F.Count(saves[a], "pop") == 3, "not in a mini-game")
-- the sky fills up, then empties
local crowd = {}
for i = 1, F.MaxInAir + 3 do
	local p = w.player("P" .. i, V3.new(i * 10, 3, 0))
	saves[p] = { Cash = 0, Fireworks = { Stock = { pop = 2 } } }
	table.insert(crowd, p)
	act(p, "Launch", "pop")
end
check(shots() == 1 + F.MaxInAir, "limit for the whole server")
check(F.Count(saves[crowd[#crowd]], "pop") == 2, "a refused one is not used up")
w.clock += 10
act(crowd[#crowd], "Launch", "pop")
check(shots() == 2 + F.MaxInAir, "free again later")
for _ = 1, 30 do service._action(b, "Launch", "pop") end
saves[a].Cash, saves[a].Fireworks.Stock.pop = 1e6, F.MaxStock
act(a, "Buy", "pop")
check(saves[a].Cash == 1e6, "never pays for a full pocket")
saves[a].Fireworks.Stock.crown = 1
act(a, "Launch", "crown")
check(#news == 1 and news[1][1] == "firework" and news[1][2] == a, "a dear one makes the news")
saves[b].Fireworks = 5
check(service.Give(b, { pop = 2 }) and F.Count(saves[b], "pop") == 2, "a broken save is repaired")
local at = F.BurstAt(V3.new(0, 0, 0), V3.new(0, 0, -1), { X = 10, Y = 5 })
check(at.X == 10 and at.Y == F.Height + 5 and at.Z == -F.Ahead, "right is right")

----------------------------------------------------------------------
-- Dates
----------------------------------------------------------------------
local Y2027 = 1798761600 -- 2027-01-01 00:00 UTC
local function nextAt(t: number) return NY.Next(t) end
check(nextAt(Y2027 - 14 * 3600 - 5).Place == "Kiritimati" and nextAt(Y2027 - 14 * 3600 - 5).At == Y2027 - 14 * 3600, "the first one")
check(nextAt(Y2027 - 3600).Place == "Warsaw" and nextAt(Y2027 - 3600).Year == 2027, "Warsaw at 23:00 UTC")
check(nextAt(Y2027 - 3600 + NY.Seconds).Place == "London", "then London")
check(nextAt(Y2027 + 12 * 3600 + 60).Year == 2028, "over until next year")
check(nextAt(1830297600 - 100).At == 1830297600 and nextAt(1830297600 - 100).Year == 2028, "2028")
check(nextAt(1861920000 - 100).At == 1861920000 and nextAt(1861920000 - 100).Year == 2029, "2029 after a leap year")
check(#NY.Places == 27, "27 hours")
for i, place in NY.Places do check(place[1] == 15 - i, "one per hour: " .. place[2]) end

----------------------------------------------------------------------
-- The show
----------------------------------------------------------------------
for year = 2026, 2036 do
	local show, again = NY.Show(year), NY.Show(year)
	check(#show == #again and show[20].At == again[20].At, "the same for everybody")
	for _, low in { true, false } do
		for _, s in show do
			local live = 0
			for _, o in show do
				if not (low and o.Extra) and o.T <= s.T and s.T - o.T < (if o.Shape == "Ball" or o.Shape == "Willow" then 3.4 else 2.6) then live += 1 end
			end
			check(live <= (if low then 5 else 9), `{year}: {live} bursts at {s.T}, low = {low}`)
			check(s.T <= NY.Seconds - 2.5 and s.At.Y - s.R > 45 and math.abs(s.At.X) < 420, "inside the time and over the roofs")
		end
	end
end

----------------------------------------------------------------------
-- The night itself
----------------------------------------------------------------------
local ny = w.load("NewYearService")
for _, p in table.clone(w.players.list) do if p ~= a and p ~= b then w.kick(p) end end
saves[a].Fireworks = { Stock = {} }
w.clock = Y2027 - 3600 - NY.Notice - 5
ny._step()
check(w.workspace:GetAttribute("NewYearAt") == nil and not ny.Busy(9999), "quiet before")
w.clock += 6
ny._step()
check(w.workspace:GetAttribute("NewYearAt") == Y2027 - 3600 and w.workspace:GetAttribute("NewYearPlace") == "Warsaw", "the countdown is on")
check(not ny.Busy(60) and ny.Busy(NY.Notice), "the boss may still fight before")
w.clock = Y2027 - 3600 - 30
w.fired = {}
ny._step() ny._step()
check(#w.fired == 1 and w.fired[1][1] == "Announce", "one banner")
local saveB = saves[b]
saves[b] = nil
w.clock = Y2027 - 3600 + 1
ny._step() ny._step()
check(F.Count(saves[a], "pop") == 5 and saves[a].Fireworks.Gift == 2027, "present once")
saves[b] = saveB
ny._step()
check(F.Count(saves[b], "heart") == 1, "also when the save loads late")
w.clock += NY.Seconds
ny._step()
check(w.workspace:GetAttribute("NewYearAt") == nil, "over")
w.clock = Y2027 + 1
ny._step()
check(w.workspace:GetAttribute("NewYearPlace") == "London" and F.Count(saves[a], "pop") == 5, "the next city, no second present")
ny.ForceStart()
check(w.workspace:GetAttribute("NewYearAt") <= w.clock + 3, "dev console: at once")
w.clock += 3.1
ny._step()
check(F.Count(saves[a], "pop") == 10 and saves[a].Fireworks.Gift == 2027, "a forced show gives, the real present stays")
check(w.warnings == 0, "no warnings")

----------------------------------------------------------------------
-- Drawing: the real FireworkSky through the whole show on a fake client; everything is cleaned up
----------------------------------------------------------------------
for quality, limit in { Off = 3, Low = 5, Full = 9 } do
	local now, most, sparks, moved = 0, 0, 0, 0
	local parts = {}
	local step
	local function instance(class: string): any
		local props: any = { ClassName = class }
		local o = setmetatable({}, { __index = function(_, k)
			if k == "Destroy" then
				return function(self) parts[self] = nil if props.Kids then for kid in props.Kids do parts[kid] = nil end end end
			elseif k == "Emit" then
				return function(_, n) sparks += n end
			end
			return props[k]
		end, __newindex = function(self, k, v)
			if k == "Parent" and class == "Part" then
				parts[self] = true
				v.Kids = v.Kids or {}
				v.Kids[self] = true
			end
			props[k] = v
		end })
		return o
	end
	local ws: any = { CurrentCamera = { CFrame = roblox.CFrame.new(0, 10, 200) } }
	function ws:GetServerTimeNow() return now end
	function ws:BulkMoveTo(list, frames) check(#list == #frames, "one frame per dot") moved = math.max(moved, #list) end
	local services: any = {
		Players = { LocalPlayer = { GetAttribute = function() return quality end } },
		RunService = { RenderStepped = { Connect = function(_, fn) step = fn return { Disconnect = function() step = nil end } end } },
		ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function(_, n) return n end } end },
	}
	local Sky = luau.load(fs.readFile("src/client/UI/FireworkSky.luau"), { debugName = "FireworkSky", injectGlobals = true, environment = {
		game = { GetService = function(_, n) return services[n] end }, workspace = ws, Instance = { new = instance },
		require = function(n) return if n == "Sounds" then { Play = function() end } else F end,
		Vector3 = V3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, ColorSequence = roblox.ColorSequence,
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint, NumberSequence = roblox.NumberSequence, NumberSequenceKeypoint = roblox.NumberSequenceKeypoint, NumberRange = roblox.NumberRange,
	} })()
	for _, s in NY.Show(2027) do
		Sky.Add({ At = 2 + s.T, From = V3.new(s.At.X, 2, s.At.Z), To = s.At, Shape = s.Shape, Color = s.Color, R = s.R, Text = s.Text, Extra = s.Extra, Show = true })
	end
	while step and now < 60 do
		now += 1 / 20
		step()
		local n = 0
		for _ in parts do n += 1 end
		most = math.max(most, n)
	end
	check(step == nil and now < 50, quality .. ": stops by itself")
	check(next(parts) == nil, quality .. ": nothing left in the world")
	check(moved > 0 and sparks > 0, quality .. ": really drew")
	print(("%s: at most %d parts at once, %d sparks in the whole show"):format(quality, most, sparks))
	check(most <= ({ Off = 90, Low = 160, Full = 320 })[quality] + limit + 6, quality .. ": parts")
	-- dropped in the middle
	Sky.Add({ At = now + 5, From = V3.zero, To = V3.new(0, 90, 0), Shape = "Heart", Color = F.Colors[1], R = 20, Show = true })
	Sky.Drop()
	step()
	check(step == nil, quality .. ": Drop")
end

print(if failed == 0 then "fireworks_test: OK" else `fireworks_test: {failed} failed`)
process.exit(if failed == 0 then 0 else 1)
