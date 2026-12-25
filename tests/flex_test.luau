-- Flex Lawn: prices, ground, rocket flight, buying, the rented moon and what the pilot may do.
-- Run from the repo root with Lune: `lune run tests/flex_test`
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")
local V3, CF = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local w = Game.new({ Id = "hub", MinLevel = 0 })
local env = w.env
for _, k in { "ColorSequence", "NumberSequence", "NumberRange", "UDim" } do
	env[k] = roblox[k]
end
env.CFrame = setmetatable({ fromAxisAngle = function(axis, a) -- not in Lune
	local x, y, z, c, s = axis.X, axis.Y, axis.Z, math.cos(a), math.sin(a)
	local t = 1 - c
	return CF.new(0, 0, 0, t * x * x + c, t * x * y - s * z, t * x * z + s * y, t * x * y + s * z, t * y * y + c, t * y * z - s * x, t * x * z - s * y, t * y * z + s * x, t * z * z + c)
end }, { __index = CF })
env.Vector3 = setmetatable({ yAxis = V3.new(0, 1, 0), zero = V3.zero, one = V3.one }, { __index = V3 })
env.typeof = typeof
local later: { any } = {}
env.task = {
	spawn = function(fn, ...) fn(...) end,
	defer = function() end,
	wait = function() end,
	delay = function(s, fn, ...) table.insert(later, { At = w.clock + s, Fn = fn, Args = { ... } }) end,
}
local function pass(seconds: number)
	w.clock += seconds
	for i = #later, 1, -1 do
		local l = later[i]
		if l.At <= w.clock then
			table.remove(later, i)
			l.Fn(table.unpack(l.Args))
		end
	end
end

local Plan = w.load("FlexPlan")
local Config = w.load("Config")

----------------------------------------------------------------------
-- Prices: worth hours to a rich player, out of reach for a new one
----------------------------------------------------------------------
local total = 0
for _, item in Plan.Items do
	local last = 0
	for _, l in item.Levels do
		check(l.Price > last, item.Id .. ": the next size costs more")
		last = l.Price
		total += l.Price
	end
end
check(Plan.HintCash > 250e6 * 10, "cheaper than what the base sells")
check(total > 5e12, "gone in a few hours")

----------------------------------------------------------------------
-- Ground: between the base wall and the boulevard, clear of driveway and watchtowers
----------------------------------------------------------------------
local PLOT_Z, WALL, TOWER, ROAD_EDGE = 108, 63 - 5, 126 - 8.2, 28
for i, x in { -580, -218, 218, 580 } do
	for _, sz in { 1, -1 } do
		local plot = CF.new(x, 0.5, sz * PLOT_Z) * CF.Angles(0, if sz > 0 then math.pi else 0, 0)
		local lawn = Plan.LawnCFrame(plot)
		check(math.abs(lawn.Position.Y) < 0.01, "lawn on the ground")
		for _, lx in { -Plan.Outer, -Plan.Inner, Plan.Inner, Plan.Outer } do
			for _, lz in { -Plan.HalfZ, Plan.HalfZ } do
				local at = (lawn * CF.new(lx, 0, lz)).Position
				local z = math.abs(at.Z)
				check(z > ROAD_EDGE and z < WALL + 0.01, `lawn {i}: z {z}`)
				check(math.abs(at.X - x) < TOWER and math.abs(at.X - x) > 12, `lawn {i}: x {at.X}`)
			end
		end
		check(math.abs((lawn * CF.new(0, 0, -30)).Position.Z) < math.abs(lawn.Position.Z), "-Z looks at the boulevard")

		-- flight: starts and ends on the pad, never under it, no jumps, nose up near the ground
		local home = lawn * CF.new(Plan.RocketX, 2.5, 0)
		local before, top = home, 0
		for step = 0, (Plan.Rocket.Total + 1) * 60 do
			local cf = Plan.RocketCFrame(home, step / 60)
			local up = cf.Position.Y - home.Position.Y
			check(up > -0.01, "rocket under the ground")
			check((cf.Position - before.Position).Magnitude < 5, `rocket jumps at {step / 60}`)
			check((cf.UpVector - before.UpVector).Magnitude < 0.08, `rocket flips at {step / 60}`)
			check(up > 60 or cf.UpVector.Y > 0.9, `rocket leans near the ground at {step / 60}`)
			check(math.abs(cf.Position.X) < 900 and math.abs(cf.Position.Z) < 700, "rocket leaves the hub")
			before, top = cf, math.max(top, up)
		end
		check(top > 300, "rocket flies too low")
		check((before.Position - home.Position).Magnitude < 0.01, "rocket lands somewhere else")
	end
end

----------------------------------------------------------------------
-- Service
----------------------------------------------------------------------
local saves: any = {}
w.registry.DataService = {
	Get = function(_, p) return saves[p] end,
	QueuePush = function() end,
	SpendCash = function(_, p, n)
		if saves[p].Cash < n then return false end
		saves[p].Cash -= n
		return true
	end,
}
local plots: any = {}
w.registry.PlotService = { PlotAssigned = { Connect = function() end }, GetPlotIndex = function(_, p) return plots[p] end }
w.registry.MapService = { GetPlotCFrame = function(_, i) return CF.new(218 * i, 0.5, 108) * CF.Angles(0, math.pi, 0) end }
local news: any = {}
w.registry.NewsService = { Report = function(_, kind) table.insert(news, kind) return true end }
w.players.CreateHumanoidModelFromUserId = function() error("offline") end

local function join(name: string, id: number, plot: number, cash: number): any
	local p = w.player(name, V3.new(0, 3, 0))
	p.UserId = id
	p.Character:FindFirstChild("Humanoid").Died = { Connect = function(_, fn)
		p.die = fn
		return { Disconnect = function() p.die = nil end }
	end }
	saves[p], plots[p] = { Cash = cash }, plot
	return p
end
local rich, poor = join("Rich", 1, 1, 7e12), join("Poor", 2, 2, 100)
poor._props.Name = "Poor"
-- a saved luxury from an older visit, with nonsense in it
saves[poor].Flex = { fountain = 1, statue = "x", rocket = 0 }

local Service = w.load("FlexService")
Service:Init()
local steps = 0
env.task.wait = function()
	steps += 1
	if steps > 0 then error("stop") end
end
local _, stopped = pcall(function() Service:Start() end)
check(string.find(tostring(stopped), "stop"), "start: " .. tostring(stopped))
env.task.wait = function() end

local holder = w.workspace:FindFirstChild("FlexLawns")
local function lawn(i: number): any return holder:FindFirstChild("Lawn" .. i) end
local function find(i: number, model: string): any return lawn(i):FindFirstChild(model) end
local function prompts(i: number, name: string): { any }
	local out = {}
	for _, d in lawn(i):GetDescendants() do
		if d.ClassName == "ProximityPrompt" and d.Name == name then table.insert(out, d) end
	end
	return out
end
local function press(i: number, who: any, object: string)
	for _, p in prompts(i, "FlexBuy") do
		if p.ObjectText == object then
			p.Triggered:Fire(who)
			return true
		end
	end
	return false
end
check(lawn(1) and lawn(2), "both players have a lawn")
check(find(2, "FlexFountain") and not find(2, "FlexStatue") and not find(2, "FlexRocket"), "saved items come back")
check(#prompts(1, "FlexBuy") == 3 and #prompts(2, "FlexBuy") == 2, "stands for what is missing")
check(lawn(1):GetAttribute("OwnerUserId") == 1, "prompts belong to the owner")

press(1, poor, "Golden Statue of You")
check(saves[rich].Cash == 7e12 and not find(1, "FlexStatue"), "nobody buys for somebody else")
press(2, poor, "Golden Statue of You")
check(saves[poor].Cash == 100 and w.told(poor, "more"), "not enough cash")
for level = 1, 3 do
	check(press(1, rich, Plan.ById.statue.Levels[level].Name), "statue stand " .. level)
	check(saves[rich].Flex.statue == level, "statue level saved")
	local n = 0
	for _, m in lawn(1):GetChildren() do n += if m.Name == "FlexStatue" then 1 else 0 end
	check(n == 1, "one statue at a time")
	check(find(1, "FlexStatue"):FindFirstChild("Avatar"), "a figure stands there without Roblox avatars")
end
check(saves[rich].Cash == 7e12 - 5.26e12, "paid once each")
press(1, rich, "Private Rocket")
check(#prompts(1, "FlexBuy") == 1, "finished stands are gone")

-- rocket
local rocket = find(1, "FlexRocket")
local go = prompts(1, "FlexLaunch")[1]
local char = rich.Character
local root = char:FindFirstChild("HumanoidRootPart")
go.Triggered:Fire(poor)
check(rocket:GetAttribute("LaunchAt") == nil, "only the owner flies")
rich:SetAttribute("CarryingInfluencer", "x")
go.Triggered:Fire(rich)
check(rocket:GetAttribute("LaunchAt") == nil, "no loot on board")
rich:SetAttribute("CarryingInfluencer", nil)
go.Triggered:Fire(rich)
check(rocket:GetAttribute("LaunchAt") == w.clock and root.Anchored and char:GetAttribute("InDomainClash") and rich:GetAttribute("InRocket"), "lift-off")
pass(Plan.Rocket.Total + 0.1)
check(not root.Anchored and not char:GetAttribute("InDomainClash") and rich:GetAttribute("InRocket") == nil and not char:FindFirstChild("RocketShield"), "pilot is free again")
local first = rocket:GetAttribute("LaunchAt")
go.Triggered:Fire(rich)
check(rocket:GetAttribute("LaunchAt") == first, "cooldown")
pass(Plan.Rocket.Cooldown)
go.Triggered:Fire(rich)
check(rocket:GetAttribute("LaunchAt") ~= first, "flies again")
pass(5)
rich.die()
check(rich:GetAttribute("InRocket") == nil and not root.Anchored, "reset during the flight lets go")
pass(100)

-- moon
local moonOf = function(i) return prompts(i, "FlexMoon")[1] end
saves[rich].Cash, saves[poor].Cash = 1e12, 1e12
moonOf(1).Triggered:Fire(poor)
check(w.workspace:GetAttribute("FlexMoonId") == nil, "only on the own lawn")
moonOf(1).Triggered:Fire(rich)
check(w.workspace:GetAttribute("FlexMoonId") == 1 and saves[rich].Cash == 950e9, "moon rented")
moonOf(1).Triggered:Fire(rich)
check(saves[rich].Cash == 950e9, "not twice")
moonOf(2).Triggered:Fire(poor)
check(w.workspace:GetAttribute("FlexMoonId") == 1, "safe for the first two minutes")
pass(Plan.Moon.Safe + 1)
moonOf(2).Triggered:Fire(poor)
check(w.workspace:GetAttribute("FlexMoonId") == 2 and saves[poor].Cash == 925e9, "outbid costs 1.5x")
pass(Plan.Moon.Seconds + 1)
Service._step()
check(w.workspace:GetAttribute("FlexMoonId") == nil, "moon is free after the time")
check(Plan.MoonPrice(nil, 1, 0) == Plan.Moon.Price, "price falls back")

-- hint for the rich with an empty lawn, once
saves[rich].Flex = {}
Service._step()
local n = #w.messages
Service._step()
check(w.told(rich, "Too much cash") and #w.messages == n, "one hint")

check(Service.DevGive(rich) and saves[rich].Flex.rocket == 1, "dev console")

-- how heavy one finished lawn is (up to 8 on a server, a full base is ~3700)
local parts, lights = 0, 0
for _, d in lawn(1):GetDescendants() do
	parts += if d:IsA("BasePart") then 1 else 0
	lights += if string.find(d.ClassName, "Light") then 1 else 0
end
print(`a full lawn: {parts} parts, {lights} lights`)
check(parts < 170 and lights == 0, "lawn too heavy")

w.kick(rich)
check(not lawn(1), "lawn goes with its owner")
check(table.find(news, "flex") and table.find(news, "moon"), "headlines")
check(Config.FormatNumber(5e12) == "5T", "prices are readable")

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
