--!strict
-- DailyShow: every day of the week has its own live event, the same one on all servers (LiveEventService runs it,
-- UI/DailyShow shows today's one and a riddle about tomorrow's in the Rewards window). Settings: Config.LiveEvents.Daily.
-- Pure rules: everything comes from the UTC clock, nothing is saved. Test: tests/daily_show_test.
local Config = require(script.Parent.Config)

local DailyShow = {}

local L = Config.LiveEvents
local D = L.Daily
local DAY = 86400

local byId: { [string]: any } = {}
for _, def in L.List do
	byId[def.Id] = def
end

-- the event of the UTC day that holds the moment t; 1 January 1970 was a Thursday, Week starts on Monday
function DailyShow.On(t: number): any
	return byId[D.Week[(t // DAY + 3) % 7 + 1]]
end

-- the show that runs at t or, when none does, the next one: (start, event)
function DailyShow.Next(t: number): (number, any)
	local start = t // D.Every * D.Every
	local def = DailyShow.On(start)
	if t >= start + def.Seconds then
		start += D.Every
		def = DailyShow.On(start)
	end
	return start, def
end

-- the next show of the same UTC day (nil = today's last one is over)
function DailyShow.Today(t: number): number?
	local start = DailyShow.Next(t)
	return if start // DAY == t // DAY then start else nil
end

return DailyShow
