-- Loading screen tips: every number and rule named in src/first/LoadingTips still matches the game. Run from the repo root:
-- `lune run tests/loading_tips_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local cache = {}
local function load(name: string): any
	if cache[name] == nil then
		local path = "src/shared/" .. name .. ".luau"
		cache[name] = luau.load(fs.readFile(path), { debugName = path, injectGlobals = true, environment = {
			Color3 = roblox.Color3, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, Enum = roblox.Enum, CFrame = roblox.CFrame,
			script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) },
			require = load,
		} })()
	end
	return cache[name]
end
local C, Base = load("Config"), load("BasePlan")
local Lines = luau.load(fs.readFile("src/first/LoadingTips.luau"), { debugName = "LoadingTips" })()
local map = fs.readFile("src/server/Services/MapService.luau")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end
local function island(id: string): (string, string)
	local name, level = string.match(map, 'Id = "' .. id .. '", Height = %-?%d+, Name = "([^"]+)", MinLevel = (%d+)')
	return name or "no island " .. id, level or "?"
end
local function percent(x: number): string
	return "+" .. math.round(x * 100) .. "%"
end

-- what has to be in the text, and what has to be true
local G, soup = C.Game, C.SwampSoup
local desert, desertLevel = island("desert")
local jungle, jungleLevel = island("jungle")
local gate: any = {}
for _, u in Base.Upgrades do
	if u.Id == "gate" then
		gate = u
	end
end
local rules: { [string]: { any } } = {
	steal = { "for " .. G.StealHoldTime .. " seconds" },
	slow = { true, G.StealCarrySpeed < G.NormalWalkSpeed },
	lock = { "Main Gate", gate.Kind == "Lock" and gate.Name == "Main Gate" },
	shield = { "first " .. G.NewPlayerShieldSeconds / 60 .. " minutes" },
	favorite = { true, G.FavoriteBase >= 1 },
	stars = { C.Stars.Max .. " stars earn " .. C.Stars.Mult[C.Stars.Max] .. "x" },
	aura = { "for " .. C.AuraFarm.StillSeconds .. " seconds", C.AuraFarm.RampMax > 1 },
	hidden = { "HIDDEN tab", load("HiddenTrophies").Total > 0 },
	police = { "for " .. load("PolicePlan").Levels[1].Seconds .. " seconds", load("PolicePlan").Enabled },
	nitro = { desert, C.NitroFuel.Tank > 0 },
	food = { "food trucks", #load("WeirdFood").List > 0 },
	islands = { desert .. " opens at level " .. desertLevel .. ", " .. jungle .. " at level " .. jungleLevel },
	offline = { true, G.OfflineIncomeRate > 0 },
	rebirth = { percent(G.RebirthMultiplierStep) },
	friends = { percent(G.FriendBonusPerFriend) .. " income, up to " .. percent(G.FriendBonusMax) },
	home = { "for " .. C.HomeTeleport.CastSeconds .. " seconds" },
	crown = { "earns " .. C.CrownClash.Mult .. "x" },
	swell = { true, C.SwellCrate.Enabled },
	rooms = { load("HiddenRoomPlan").Total .. " hidden rooms", C.HiddenRooms.Enabled },
	viral = { "EXIT" },
	fishing = { #load("CloudFishing").Pages[1].Catches .. " creatures", C.CloudFishing.Enabled },
	desert = { desert, load("SandstormPlan").Enabled },
	boo = { (island("boo")), C.BooBash.Enabled },
	jungle = { jungle, C.DinoNest.Enabled },
	frost = { (island("frost")), C.IceBlocks.Enabled },
	swamp = { "Bring " .. soup.Prizes[#soup.Prizes].Count, soup.Enabled and soup.Base >= soup.Prizes[#soup.Prizes].Count },
	candy = { (island("candy")), C.ColorCrunch.Enabled },
	lava = { (island("lava")), C.Volcano.Enabled },
	underburn = { "within " .. C.BombRun.Fuse .. " seconds", C.BombRun.Enabled },
	cloud = { C.Crates[C.CloudClimb.Reward].Name, C.CloudClimb.Enabled },
	moon = { (island("moon")), C.StarHop.Enabled },
}

for _, tip in Lines.Tips do
	local rule = rules[tip.Id]
	check(rule, "no rule for tip " .. tip.Id)
	if rule then
		check(rule[1] == true or string.find(tip.Text, rule[1], 1, true), ("%s: should say %q"):format(tip.Id, tostring(rule[1])))
		check(rule[2] ~= false, tip.Id .. ": not true any more")
	end
	check(#tip.Text <= 105, tip.Id .. ": too long for the card")
end
for _, joke in Lines.Jokes do
	check(#joke <= 105, "too long for the card: " .. joke)
end
check(#C.InfluencerList >= 200, "the joke says 200 influencers, there are " .. #C.InfluencerList)

print(if failed == 0 then ("OK: %d tips, %d jokes"):format(#Lines.Tips, #Lines.Jokes) else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
