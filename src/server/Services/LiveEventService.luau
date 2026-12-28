--!nonstrict
-- LiveEventService: one live event on ALL servers at the same time. The list of events: Config.LiveEvents.
--
-- StartGlobal(id) starts here at once, tells running servers through MessagingService and saves { Id, StartAt } in a DataStore. Every server
-- runs the steps by itself against os.time, so they go off together. A server that opens later (or missed the
-- message) finds the event in the DataStore and joins in the middle with the time that is left.
-- Config.LiveEvents.Schedule starts events by the clock, without anybody pressing anything. So does the event of the day
-- (Shared/DailyShow), unless something from the dev console or the Schedule is on.
-- In Studio an event stays in Studio: nothing is written or sent to the real game.
--
-- API: LiveEventService.StartGlobal(id, lead?) -> boolean   -- dev console; id "" stops what is left of the running one
-- Workspace attributes for UI/LiveEvent: LiveEventId ("" = none), LiveEventStartAt, LiveEventEndAt (os.time)
local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local DailyShow = require(ReplicatedStorage.Shared.DailyShow)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local LiveEventService = {}

local L = Config.LiveEvents
local TOPIC = "LiveEvent"
local KEY = "current"
local POLL = 60 -- s between DataStore checks, for a lost message
local LATE = 5 -- s; a one-off step older than this is skipped by a server that joins in the middle
local GREY = Color3.fromRGB(180, 200, 230)
local WAVE = 6 -- crates per "Crates" step
local WAVE_CRATES = { "silver", "silver", "silver", "gold", "gold", "gold", "gold", "neon", "neon", "neon", "diamond" }

local store: any = nil
local current: any = nil -- { Id, StartAt, Def }
local token = 0
local stamp = 0 -- when the newest record was made: an older one never replaces it
local stoppedAt = 0
local scheduled: { [number]: boolean } = {} -- StartAt of the Schedule items this server already ran

local function call(service: string, fn: string, ...: any): any
	local svc = Registry[service]
	if type(svc) ~= "table" or type(svc[fn]) ~= "function" then
		return nil
	end
	local ok, res = pcall(svc[fn], ...)
	if not ok then
		warn(string.format("[LiveEventService] %s.%s failed: %s", service, fn, tostring(res)))
		return nil
	end
	return res
end

local function announce(text: string, color: Color3)
	pcall(function()
		Remotes.Event("Announce"):FireAllClients(text, color)
	end)
end

-- (seconds left) for boosts, nothing for the rest
local ACTIONS: { [string]: (number) -> () } = {
	Luck = function(seconds)
		call("LuckService", "StartMegaLuck", seconds)
	end,
	Cash = function(seconds)
		call("EventService", "StartServerBoost", seconds, "The LIVE EVENT")
	end,
	Crates = function()
		local points = call("MapService", "GetCrateSpawnPoints")
		if type(points) ~= "table" or #points == 0 then
			return
		end
		for _ = 1, WAVE do
			call("CrateService", "SpawnMapCrate", WAVE_CRATES[math.random(1, #WAVE_CRATES)], points[math.random(1, #points)])
			task.wait(0.3)
		end
	end,
	Volcano = function()
		call("VolcanoService", "ForceStart", 10)
	end,
	Sandstorm = function()
		call("SandstormService", "ForceStart")
	end,
	IceBlocks = function()
		call("IceBlockService", "ForceSpawn")
	end,
	SwellCrate = function()
		call("SwellCrateService", "ForceSpawn")
	end,
	Crown = function()
		call("CrownService", "ForceStart")
	end,
	Boss = function()
		-- another big show may still be on: wait for its end, but not for ever
		for _ = 1, 24 do
			if not Workspace:GetAttribute("BossActive") and (tonumber(Workspace:GetAttribute("CrownEndsAt")) or 0) <= os.time() then
				call("BossService", "ForceStart")
				return
			end
			task.wait(5)
		end
	end,
	Dealer = function()
		call("BlackMarketService", "ForceVisit")
	end,
}
LiveEventService.ACTIONS = ACTIONS

local function defOf(id: any): any
	for _, def in L.List do
		if def.Id == id then
			return def
		end
	end
	return nil
end

-- every moment something happens: { At, Do, Seconds? }, repeats written out, in order
function LiveEventService.Timeline(def: any): { any }
	local out = {}
	for _, step in def.Steps do
		local at = step.At
		repeat
			table.insert(out, { At = at, Do = step.Do, Seconds = step.Seconds })
			at += step.Every or math.huge
		until at >= def.Seconds
	end
	table.sort(out, function(a, b)
		return a.At < b.At
	end)
	return out
end

local function inTime(seconds: number): string
	return if seconds < 90 then seconds .. " seconds" else math.floor(seconds / 60 + 0.5) .. " minutes"
end

local function setAttributes()
	Workspace:SetAttribute("LiveEventStartAt", if current then current.StartAt else 0)
	Workspace:SetAttribute("LiveEventEndAt", if current then current.StartAt + current.Def.Seconds else 0)
	Workspace:SetAttribute("LiveEventId", if current then current.Id else "")
end

local function run(ev: any)
	token += 1
	local mine = token
	current = ev
	setAttributes()
	local def = ev.Def
	-- waits for a moment of the event; false = another event took over
	local function at(second: number): boolean
		local left = ev.StartAt + second - os.time()
		if left > 0 then
			task.wait(left)
		end
		return token == mine
	end
	task.spawn(function()
		if os.time() < ev.StartAt then
			announce(string.format("%s LIVE EVENT: %s starts in %s on ALL servers!", def.Emoji, def.Name, inTime(ev.StartAt - os.time())), def.Color)
		end
		if not at(0) then
			return
		end
		announce(string.format("%s %s IS LIVE! %s", def.Emoji, string.upper(def.Name), def.Desc), def.Color)
		for _, step in LiveEventService.Timeline(def) do
			if not at(step.At) then
				return
			end
			local late = os.time() - ev.StartAt - step.At
			if step.Seconds then
				if step.Seconds - late > 0 then
					task.spawn(ACTIONS[step.Do], step.Seconds - late)
				end
			elseif late <= LATE then
				task.spawn(ACTIONS[step.Do], 0)
			end
		end
		if at(def.Seconds) then
			current = nil
			setAttributes()
			announce(string.format("%s is over. Thanks for playing!", def.Name), GREY)
		end
	end)
end

-- a record from the message, the DataStore or this server; the same one may come many times
local function apply(record: any)
	if type(record) ~= "table" or type(record.StartAt) ~= "number" or type(record.Made) ~= "number" or record.Made <= stamp then
		return
	end
	stamp = record.Made
	if record.Id == "" then
		stoppedAt = record.Made
		if current then
			token += 1
			current = nil
			setAttributes()
			announce("The live event was stopped.", GREY)
		end
		return
	end
	local def = defOf(record.Id)
	if def and os.time() < record.StartAt + def.Seconds then
		run({ Id = def.Id, StartAt = record.StartAt, Def = def })
	end
end

function LiveEventService.StartGlobal(...: any): boolean
	local args = { ... }
	if args[1] == LiveEventService then
		table.remove(args, 1)
	end
	local id, lead = args[1], tonumber(args[2]) or L.Lead
	if id ~= "" and not defOf(id) then
		return false
	end
	local record = { Id = id, StartAt = os.time() + lead, Made = math.max(stamp + 1, os.time()) }
	-- this server first, the DataStore last: it may wait several seconds between two writes
	apply(record)
	if store then
		local ok, err = pcall(function()
			MessagingService:PublishAsync(TOPIC, record)
		end)
		if not ok then
			warn("[LiveEventService] publish failed, other servers find it within a minute: " .. tostring(err))
		end
		ok, err = pcall(function()
			store:SetAsync(KEY, record)
		end)
		if not ok then
			warn("[LiveEventService] save failed, servers opened later won't know: " .. tostring(err))
			return false
		end
	end
	return true
end

-- true = this item starts (or starts counting down) now
local function runItem(id: string, startAt: number, lead: number): boolean
	local def = defOf(id)
	local now = os.time()
	if not def or now < startAt - lead or now >= startAt + def.Seconds or scheduled[startAt] or stoppedAt >= startAt - lead then
		return false
	end
	scheduled[startAt] = true
	run({ Id = def.Id, StartAt = startAt, Def = def })
	return true
end

local function checkSchedule()
	if current then
		return
	end
	for _, item in L.Schedule do
		if runItem(item.Id, item.StartAt, L.ScheduleLead) then
			return
		end
	end
	if L.Daily.Enabled then
		local startAt, def = DailyShow.Next(os.time())
		runItem(def.Id, startAt, L.Daily.Lead)
	end
end

function LiveEventService:Init()
	setAttributes()
	if RunService:IsStudio() then
		return
	end
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore("LiveEvent_v1")
	end)
	if ok then
		store = res
	else
		warn("[LiveEventService] DataStore unavailable: " .. tostring(res))
	end
end

function LiveEventService:Start()
	if store then
		task.spawn(function()
			local ok, err = pcall(function()
				MessagingService:SubscribeAsync(TOPIC, function(message: any)
					apply(message.Data)
				end)
			end)
			if not ok then
				warn("[LiveEventService] subscribe failed: " .. tostring(err))
			end
		end)
	end
	while true do
		if store then
			local ok, record = pcall(function()
				return store:GetAsync(KEY)
			end)
			if ok then
				apply(record)
			end
		end
		checkSchedule()
		task.wait(POLL)
	end
end

return LiveEventService
