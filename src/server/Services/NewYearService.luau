-- NewYearService: the New Year countdown and the big show over the hub (dates, places and the show: Shared/NewYear).
-- By date, every full hour while it is midnight somewhere on December 31 / January 1, without anybody pressing anything.
--   * Workspace attributes for UI/NewYear: NewYearAt (unix time of the midnight, nil = nothing close), NewYearPlace,
--     NewYearYear. They are set Notice seconds before and cleared after the show; clients count down and draw alone.
--   * At midnight everybody gets the present, once a year (data.Fireworks.Gift = year).
--   * BossService reads Busy() and doesn't start a fight that would run into the show.
-- API: ForceStart() -> boolean (dev console: 3, 2, 1 and the show, also during another one; a present every time)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandGame = require(script.Parent.Parent.IslandGame)
local NewYear = require(ReplicatedStorage.Shared.NewYear)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local NewYearService = {}

local GOLD = Color3.fromRGB(255, 214, 60)
local FORCE_LEAD = 3 -- s
local TICK = 0.25

local g = IslandGame.new("NewYearService", "🎆", GOLD)
type Moment = { At: number, Year: number, Place: string, Forced: boolean? }
local current: Moment? = nil
local called = false
local served: { [Player]: boolean } = {} -- done with this midnight's present

local function set(moment: Moment?)
	current, called, served = moment, false, {}
	-- At last: clients read the others when it changes
	workspace:SetAttribute("NewYearPlace", if moment then moment.Place else nil)
	workspace:SetAttribute("NewYearYear", if moment then moment.Year else nil)
	workspace:SetAttribute("NewYearAt", if moment then moment.At else nil)
end

-- false = the save is not loaded yet, try again
local function gift(player: Player, moment: Moment): boolean
	local data = g.call("DataService", "Get", player)
	if type(data) ~= "table" then
		return false
	end
	if not moment.Forced and type(data.Fireworks) == "table" and data.Fireworks.Gift == moment.Year then
		return true
	end
	if not g.call("FireworkService", "Give", player, NewYear.Gift) then
		return false
	end
	if not moment.Forced then
		data.Fireworks.Gift = moment.Year
	end
	g.notify(player, "New Year present: free fireworks! Menu, then Fireworks.")
	return true
end

local function step()
	local now = g.now()
	local moment = current
	if moment and now >= moment.At + NewYear.Seconds then
		set(nil)
		moment = nil
	end
	if not moment then
		if not NewYear.Enabled then
			return
		end
		local soon = NewYear.Next(now)
		if now < soon.At - NewYear.Notice then
			return
		end
		set(soon)
		moment = soon
	end
	local m = moment :: Moment
	if not called and not m.Forced and now >= m.At - NewYear.Call then
		called = true
		if now < m.At then
			Remotes.Event("Announce"):FireAllClients(("🎆 Almost midnight in %s! Come to the hub and look up!"):format(m.Place), GOLD)
		end
	end
	if now >= m.At then
		for _, player in Players:GetPlayers() do -- also the ones who join during the show
			if not served[player] then
				served[player] = gift(player, m)
			end
		end
	end
end
NewYearService._step = step -- for tests/fireworks_test

-- true from `ahead` seconds before a midnight until its show is over
function NewYearService.Busy(a: any, b: any): boolean
	local ahead = tonumber(if a == NewYearService then b else a) or 0
	local m = current
	return m ~= nil and g.now() >= m.At - ahead
end

function NewYearService.ForceStart(): boolean
	local soon = NewYear.Next(g.now())
	set({ At = g.now() + FORCE_LEAD, Year = soon.Year, Place = "Creator Island", Forced = true })
	return true
end

function NewYearService:Start()
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[NewYearService] step: " .. tostring(err))
		end
	end
end

return NewYearService
