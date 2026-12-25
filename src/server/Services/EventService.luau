-- EventService (agent B)
-- Every 5 minutes a rotating server event: Supply Drop -> Viral Hour -> Crate Rain -> Lucky Hour -> ...
-- Server-wide income boost (x2) used by Viral Hour and the "ViralHour" developer product.
--
-- Public API (works with "." and ":" calls):
--   EventService.StartServerBoost(seconds, byName?)  -- extends an active boost
--   EventService.GetServerBoostMult() -> number       -- 2 while boost active, else 1
--   EventService.GetServerBoostUntil() -> number      -- os.time() when boost ends (0 if none)
--   EventService.GetNextEvent() -> (name, os.time())
--   EventService.ForceEvent(name) -> boolean          -- runs one event now, the rotation stays as it was (dev console)
-- Workspace attributes (for client UI): ServerBoostUntil, NextEventAt, NextEventName (os.time() based).
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local EventService = {}

local EVENT_INTERVAL = 5 * 60
local WARNING_BEFORE = 30
local VIRAL_HOUR_SECONDS = 120
local BOOST_MULT = 2
local CRATE_RAIN_COUNT = 20
local SUPPLY_CRATES = { "gold", "neon", "diamond" }

local GOLD = Color3.fromRGB(255, 200, 40)
local PINK = Color3.fromRGB(255, 70, 170)
local CYAN = Color3.fromRGB(80, 220, 255)

local boostUntil = 0
local boostToken = 0
local nextEventAt = 0
local nextEventName = ""

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function announce(text: string, color: Color3?)
	local ok, err = pcall(function()
		Remotes.Event("Announce"):FireAllClients(text, color)
	end)
	if not ok then
		warn("[EventService] announce failed: " .. tostring(err))
	end
end

local function notifyAll(text: string, color: Color3?, duration: number?)
	pcall(function()
		Remotes.Event("Notify"):FireAllClients(text, color, duration, true)
	end)
end

local function tryCall(svcName: string, fnName: string, ...: any): (boolean, any)
	local svc = Registry[svcName]
	if type(svc) ~= "table" or type(svc[fnName]) ~= "function" then
		return false, nil
	end
	return pcall(svc[fnName], ...)
end

local function pushAll()
	for _, p in Players:GetPlayers() do
		tryCall("DataService", "Push", p)
	end
end

local function crateName(id: string): string
	local c = Config.Crates[id]
	return if c then c.Name else id
end

local function setBoostAttribute()
	Workspace:SetAttribute("ServerBoostUntil", if boostUntil > os.time() then boostUntil else 0)
end

----------------------------------------------------------------------
-- Server boost
----------------------------------------------------------------------
local function startBoost(seconds: number, announceText: string?)
	seconds = math.clamp(math.floor(tonumber(seconds) or 0), 1, 24 * 3600)
	local now = os.time()
	boostUntil = math.max(boostUntil, now) + seconds
	boostToken += 1
	local token = boostToken
	setBoostAttribute()
	if announceText then
		announce(announceText, PINK)
	end
	pushAll()
	task.delay(boostUntil - now + 0.5, function()
		if token ~= boostToken then
			return
		end
		setBoostAttribute()
		announce("Server boost ended. Back to normal income!", CYAN)
		pushAll()
	end)
end

function EventService.StartServerBoost(a: any, b: any, c: any)
	local seconds, byName = a, b
	if a == EventService then
		seconds, byName = b, c
	end
	seconds = tonumber(seconds) or 600
	local mins = math.max(1, math.floor(seconds / 60 + 0.5))
	local who = if type(byName) == "string" and byName ~= "" then byName else "Someone"
	startBoost(seconds, string.format("⚡ %s activated a SERVER BOOST! x%d income for EVERYONE for %d min!", who, BOOST_MULT, mins))
end

function EventService.GetServerBoostMult(...: any): number
	return if os.time() < boostUntil then BOOST_MULT else 1
end

function EventService.GetServerBoostUntil(...: any): number
	return if os.time() < boostUntil then boostUntil else 0
end

function EventService.GetNextEvent(...: any): (string, number)
	return nextEventName, nextEventAt
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local function randomRoadPoint(): Vector3
	local ok, p = tryCall("MapService", "GetRandomRoadPoint")
	if ok and typeof(p) == "Vector3" then
		return p
	end
	return Vector3.new(math.random(-200, 200), 0.5, math.random(-200, 200))
end

local function supplyDrop()
	local crateId = SUPPLY_CRATES[math.random(1, #SUPPLY_CRATES)]
	local pos = randomRoadPoint()
	announce(string.format("📦 SUPPLY DROP! A %s is falling from the sky - follow the light beam!", crateName(crateId)), GOLD)
	local ok, model = tryCall("CrateService", "SpawnMapCrate", crateId, pos)
	if not ok then
		warn("[EventService] SpawnMapCrate failed: " .. tostring(model))
	end
end

local function viralHour()
	startBoost(VIRAL_HOUR_SECONDS, string.format("🔥 VIRAL HOUR! Everyone earns x%d income for %d minutes!", BOOST_MULT, math.floor(VIRAL_HOUR_SECONDS / 60)))
end

local function crateRain()
	announce("🌧️ CRATE RAIN! Crates are falling all over the city - grab them!", CYAN)
	local okPts, points = tryCall("MapService", "GetCrateSpawnPoints")
	local pts: { Vector3 } = {}
	if okPts and type(points) == "table" then
		for _, p in points do
			if typeof(p) == "Vector3" then
				table.insert(pts, p)
			end
		end
	end
	-- shuffle
	for i = #pts, 2, -1 do
		local j = math.random(1, i)
		pts[i], pts[j] = pts[j], pts[i]
	end
	for i = 1, CRATE_RAIN_COUNT do
		local pos = pts[i] or randomRoadPoint()
		local id = if math.random() < 0.7 then "cardboard" else "basic"
		local ok, err = tryCall("CrateService", "SpawnMapCrate", id, pos)
		if not ok then
			warn("[EventService] crate rain spawn failed: " .. tostring(err))
		end
		task.wait(0.25)
	end
end

-- x2 crate luck for everyone for a few minutes (LuckService, Wiktor 2026-12-20)
local function luckyHour()
	local secs = (Config.Luck and Config.Luck.EventSeconds) or 180
	local ok, err = tryCall("LuckService", "StartLuckEvent", secs)
	if not ok then
		warn("[EventService] Lucky Hour failed: " .. tostring(err))
	end
end

local EVENTS = {
	{ Name = "Supply Drop", Run = supplyDrop },
	{ Name = "Viral Hour", Run = viralHour },
	{ Name = "Crate Rain", Run = crateRain },
	{ Name = "Lucky Hour", Run = luckyHour },
}

local function runEvent(ev: any)
	task.spawn(function()
		local ok, err = pcall(ev.Run)
		if not ok then
			warn("[EventService] event " .. ev.Name .. " failed: " .. tostring(err))
		end
	end)
end

function EventService.ForceEvent(a: any, b: any): boolean
	local name = if a == EventService then b else a
	for _, ev in EVENTS do
		if ev.Name == name then
			runEvent(ev)
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function EventService:Init()
	setBoostAttribute()
end

function EventService:Start()
	local idx = 0
	while true do
		local ev = EVENTS[idx % #EVENTS + 1]
		idx += 1
		nextEventAt = os.time() + EVENT_INTERVAL
		nextEventName = ev.Name
		Workspace:SetAttribute("NextEventAt", nextEventAt)
		Workspace:SetAttribute("NextEventName", nextEventName)

		task.wait(EVENT_INTERVAL - WARNING_BEFORE)
		while Workspace:GetAttribute("BossActive") do -- one big event at a time (BossService)
			nextEventAt = os.time() + WARNING_BEFORE
			Workspace:SetAttribute("NextEventAt", nextEventAt)
			task.wait(1)
		end
		if #Players:GetPlayers() > 0 then
			notifyAll(string.format("⏰ %s starts in %d seconds!", ev.Name, WARNING_BEFORE), GOLD, 5)
		end
		task.wait(WARNING_BEFORE)

		if #Players:GetPlayers() > 0 then
			runEvent(ev)
		end
	end
end

return EventService
