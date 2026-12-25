-- Main island top-up: runs the real hub block of CrateService on a fake clock.
-- Run from the repo root with Lune: `lune run tests/hub_crates_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local V3 = roblox.Vector3

local SRC = "src/server/Services/CrateService.luau"
local src = string.gsub(fs.readFile(SRC), "\r\n", "\n")
local cfgSrc = string.gsub(fs.readFile("src/shared/Config.luau"), "\r\n", "\n")
luau.compile(src) -- syntax and register limit of the whole service

local function number(key: string): number
	return tonumber(string.match(cfgSrc, "\n\t" .. key .. " = (%d+)")) :: number
end
local Game = {
	MapCrateMax = number("MapCrateMax"), MapCrateRespawn = number("MapCrateRespawn"),
	HubCrateMax = number("HubCrateMax"), HubCrateRespawn = number("HubCrateRespawn"), HubCrateStart = number("HubCrateStart"),
}
local pool = luau.load("return " .. (string.match(cfgSrc, "Config%.HubExtraCrates = (%b{})") :: string))()
for id in pool do
	assert(string.find(cfgSrc, '{ Id = "' .. id .. '"', 1, true), "unknown crate in HubExtraCrates: " .. id)
end
assert(pool.gold == nil, "extra hub crates must stay cheap")

-- the block from countMapCrates up to the delivery section, exactly as shipped
local from = string.find(src, "local function countMapCrates", 1, true) :: number
local to = string.find(src, "-- Delivery & Timer Loops", from, true) :: number
local block = string.sub(src, from, to - 1) .. "\nreturn { countMap = countMapCrates, countHub = countHubCrates, extra = spawnHubExtra }"

local now = 0
local active: { [any]: any } = {}
local rng = {
	NextInteger = function(_, a, b) return math.random(a, b) end,
	NextNumber = function(_, a, b) return a + (b - a) * math.random() end,
}
math.randomseed(7)

-- 16.5% of the spawn points are on the hub, like on the real map
local points = {}
for i = 1, 255 do
	table.insert(points, V3.new((i % 51) * 34 - 850, 0, (i // 51) * 130 - 260))
end
for i = 1, 1291 do
	table.insert(points, V3.new(2000 + (i % 80) * 30, 0, (i // 80) * 60 - 240))
end

local function isFree(pos)
	for _, info in active do
		if (info.Position - pos).Magnitude < 22 then
			return false
		end
	end
	return true
end
local function spawnCrate(id, pos, isEvent, _, hubExtra, lifetime)
	active[{}] = { CrateId = id, Position = pos, IsEvent = isEvent, HubExtra = hubExtra, Dies = now + (lifetime or 120) }
end
local api = luau.load(luau.compile(block), {
	environment = {
		active = active, rng = rng, isFree = isFree, spawnCrate = spawnCrate,
		Config = { Game = Game, HubExtraCrates = pool },
		typeof = typeof, type = type, table = table, ipairs = ipairs,
		tryCall = function(_, fn, pos)
			if fn == "GetCrateSpawnPoints" then
				return true, points
			end
			return true, { Id = if math.abs(pos.X) <= 902 then "hub" else "desert" }
		end,
		weightedPick = function(entries)
			local sum = 0
			for _, e in entries do sum += e.weight end
			local x = math.random() * sum
			for _, e in entries do
				x -= e.weight
				if x <= 0 then return e.value end
			end
			return nil
		end,
	},
})()

local function run(withExtra: boolean): (number, number, number)
	table.clear(active)
	now = 0
	if withExtra then
		for _ = 1, Game.HubCrateStart do
			api.extra(rng:NextNumber(60, 120))
		end
		assert(api.countHub() == Game.HubCrateStart, "hub starts filled")
	end
	local hub, other, low, n = 0, 0, math.huge, 0
	for t = 1, 60000 do
		now = t
		for k, info in active do
			if info.Dies <= t then active[k] = nil end
		end
		if t % Game.MapCrateRespawn == 0 and api.countMap() < Game.MapCrateMax then
			local p = points[math.random(1, #points)]
			if isFree(p) then spawnCrate("cardboard", p, false, false) end
		end
		if withExtra and t % Game.HubCrateRespawn == 0 then
			api.extra()
		end
		local h, all = api.countHub(), 0
		for _ in active do all += 1 end
		assert(api.countMap() <= Game.MapCrateMax, "map cap")
		if t > 300 then
			hub += h; other += all - h; n += 1
			low = math.min(low, h)
		end
	end
	return hub / n, other / n, low
end

local h0, o0 = run(false)
local h1, o1, low = run(true)
print(string.format("hub crates: %.1f -> %.1f (lowest %d), other islands: %.1f -> %.1f", h0, h1, low, o0, o1))
assert(h1 > 3 * h0, "hub clearly fuller")
assert(low >= Game.HubCrateMax - 5, "hub never empties by itself")
assert(math.abs(o1 - o0) < 1, "other islands unchanged")
print("OK")
