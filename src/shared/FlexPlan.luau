-- FlexPlan: the Flex Lawn, luxury for players who own everything else. Looks only: no income, no luck, no Robux.
-- It lies in front of every base, left and right of the driveway. Items bought there are kept forever, also
-- through a rebirth: data.Flex = { [itemId] = level }. The moon is rented, for the whole server to see.
-- Server: FlexService, models: IslandDecor/FlexLawn, client: FlexLawn.client. Test: `lune run tests/flex_test`
-- Prices: a player after ~5 h of play makes about $5-60M/s, after 10 h $120M/s, after 30 h $300M/s.
local Plan = {}

export type Level = { Name: string, Price: number, News: string }
export type Item = { Id: string, Emoji: string, Levels: { Level } }

Plan.Items = {
	{ Id = "statue", Emoji = "🗿", Levels = {
		{ Name = "Golden Statue of You", Price = 10e9, News = "put up a GOLDEN STATUE of themselves!" },
		{ Name = "Diamond Statue of You", Price = 250e9, News = "now has a DIAMOND STATUE. Of themselves. Again." },
		{ Name = "Galaxy Colossus of You", Price = 5e12, News = "built a GALAXY COLOSSUS of themselves!" },
	} },
	{ Id = "fountain", Emoji = "⛲", Levels = {
		{ Name = "Money Fountain", Price = 60e9, News = "opened a MONEY FOUNTAIN! Wishes are free." },
	} },
	{ Id = "rocket", Emoji = "🚀", Levels = {
		{ Name = "Private Rocket", Price = 1e12, News = "bought a PRIVATE ROCKET!" },
	} },
} :: { Item }

Plan.ById = {} :: { [string]: Item }
for _, item in Plan.Items do
	Plan.ById[item.Id] = item
end

Plan.HintCash = Plan.ById.statue.Levels[1].Price -- with this much and an empty lawn the player gets one hint per visit

-- the level that can be bought next, nil = finished
function Plan.Next(flex: any, id: string): (Level?, number)
	local item = Plan.ById[id]
	local have = if type(flex) == "table" then tonumber(flex[id]) or 0 else 0
	return item and item.Levels[have + 1], have + 1
end

----------------------------------------------------------------------
-- The moon: your face on it for the whole server
----------------------------------------------------------------------
Plan.Moon = {
	Price = 50e9,
	Outbid = 1.5, -- somebody is up there: pay this many times what they paid
	Seconds = 600,
	Safe = 120, -- nobody can be thrown off sooner
	Position = Vector3.new(0, 1500, -2000),
	Size = 640,
}

export type Rent = { UserId: number, Name: string, Paid: number, Since: number }

-- price for `userId` at `now`, or nil + why not
function Plan.MoonPrice(rent: Rent?, userId: number, now: number): (number?, string?)
	local M = Plan.Moon
	if not rent or now >= rent.Since + M.Seconds then
		return M.Price, nil
	elseif rent.UserId == userId then
		return nil, "You're already on the moon. Look up!"
	elseif now < rent.Since + M.Safe then
		return nil, ("%s just got there. Try again in %d s!"):format(rent.Name, math.ceil(rent.Since + M.Safe - now))
	end
	return math.floor(rent.Paid * M.Outbid), nil
end

----------------------------------------------------------------------
-- Ground
----------------------------------------------------------------------
-- Yard frame: middle of the driveway, world ground level, -Z = boulevard, +Z = the base wall. The two halves cover
-- X = +-(Inner .. Outer), Z = +-HalfZ. Behind them: the base wall (Z = 18) and, at X = +-126, the watchtowers.
Plan.Inner, Plan.Outer, Plan.HalfZ, Plan.Top = 19, 71, 13.5, 1.4
Plan.StatueX, Plan.FountainX, Plan.MoonX, Plan.RocketX = 30, 57, -31, -57

-- plot = MapService.GetPlotCFrame(index): 0.5 above the ground, its local +Z looks at the boulevard
function Plan.LawnCFrame(plot: CFrame): CFrame
	return plot * CFrame.new(0, -0.5, 63.5) * CFrame.Angles(0, math.pi, 0)
end

----------------------------------------------------------------------
-- Rocket flight. Every client draws it from the start time alone, the server moves nothing.
----------------------------------------------------------------------
local R = {
	Countdown = 5,
	Flight = 30, -- lift-off to touch-down
	Height = 380,
	Radius = 300,
	Cooldown = 60, -- after landing
	Rise = { 0, 9 }, -- s after lift-off
	Loop = { 5, 24 },
	Fall = { 20, 30 },
	Lean = 30, -- smaller = the nose follows the flight direction more
}
Plan.Rocket = R
R.Total = R.Countdown + R.Flight

local function smooth(range: { number }, t: number): number
	local k = math.clamp((t - range[1]) / (range[2] - range[1]), 0, 1)
	return k * k * k * (k * (k * 6 - 15) + 10)
end

local function offset(home: Vector3, t: number): Vector3
	local up = R.Height * (smooth(R.Rise, t) - smooth(R.Fall, t))
	local a = smooth(R.Loop, t) * math.pi * 2
	local side = if home.X > 0 then -1 else 1 -- the circle lies on the side of the hub's middle
	return Vector3.new(side * R.Radius * (1 - math.cos(a)), up, (if home.Z > 0 then -1 else 1) * R.Radius * math.sin(a) * 0.6)
end

-- t = seconds since the button was pressed
function Plan.RocketCFrame(home: CFrame, t: number): CFrame
	local s = t - R.Countdown
	if s <= 0 or s >= R.Flight then
		return home
	end
	local at = offset(home.Position, s)
	local speed = (offset(home.Position, s + 0.05) - offset(home.Position, s - 0.05)) / 0.1
	local flat = Vector3.new(speed.X, 0, speed.Z)
	local up = (flat + Vector3.new(0, R.Lean, 0)).Unit
	local axis = Vector3.yAxis:Cross(up)
	local lean = if axis.Magnitude < 1e-4 then CFrame.new() else CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(up.Y, -1, 1)))
	return CFrame.new(home.Position + at) * lean * home.Rotation
end

-- lines of the fountain
Plan.Wishes = {
	"Wish received. It is now number 4,817 in line.",
	"You wished for more followers. A duck now follows you.",
	"The fountain says: 'Same.'",
	"Wish approved! Delivery time: someday.",
	"Your wish was too powerful. Please wish smaller.",
	"Someone already wished for that. Be original!",
	"The coins whisper: 'Subscribe.'",
	"Wish saved as a draft.",
	"You wished for money? In front of all this money?",
	"The fountain is thinking about it.",
	"Granted! You are now 1% shinier.",
	"Sorry, wishes for a second fountain are full.",
}
Plan.WishRest = 8

return Plan
