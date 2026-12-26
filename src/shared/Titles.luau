-- Titles: silly titles over a player's name, earned by what the player really did anywhere in the game.
-- Looks only: no income, no cash, no Robux. All texts are ours, a player never types one.
--   A title = a number that is already in the save (Path, read like a row of PlayerStats) reaching Min. So old saves get
--   what they have earned on the first look. New title = one line here, plus StatsService.Add(...) if nobody counts it yet.
--   Path must be visible to the client (not one of DataService's PRIVATE_FIELDS): the window shows the progress.
-- Ids are saved in data.Titles = { Owned = { [id] = os.time() }, Worn = id? }: only append, never rename.
-- Only one line is shown above the level: a silly title or a title from the Battle Pass (data.Cosmetics.Title).
-- Server: TitleService. Name tag: LevelService. Window: UI/Titles.
local BattlePass = require(script.Parent.BattlePass)
local PlayerStats = require(script.Parent.PlayerStats)

local Titles = {}

export type Def = { Id: string, Tier: number, Name: string, How: string, Path: string, Min: number, Count: boolean? }
export type Look = { Name: string, Tier: number, Colors: { Color3 } }

local function C(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Rarer = brighter, bigger and with stars; the last one shines (tag ShinyTitle, client/IdleAnims).
-- Height = pixels of the line over the head.
Titles.Tiers = {
	{ Name = "SILLY", Colors = { C(226, 230, 240) }, Mark = "", Height = 20 },
	{ Name = "SILLIER", Colors = { C(150, 255, 200), C(60, 190, 255) }, Mark = "", Height = 22 },
	{ Name = "VERY SILLY", Colors = { C(255, 170, 240), C(170, 90, 255) }, Mark = "★", Height = 24 },
	{ Name = "LEGENDARY NONSENSE", Colors = { C(255, 250, 190), C(255, 190, 30), C(255, 110, 60), C(255, 190, 30), C(255, 250, 190) }, Mark = "✦", Height = 30 },
}
Titles.PassTier = 3 -- Battle Pass titles keep their own colours

Titles.List = {
	-- 1. an evening of playing
	{ Id = "wifi", Tier = 1, Name = "HERE FOR THE WI-FI", How = "Play for 30 minutes", Path = "Missions.PlayMinutes", Min = 30 },
	{ Id = "boxes", Tier = 1, Name = "TALKS TO BOXES", How = "Open 50 crates", Path = "Stats.CratesOpened", Min = 50 },
	{ Id = "pizza", Tier = 1, Name = "NOT A PIZZA GUY", How = "Deliver 50 crates", Path = "Stats.CratesDelivered", Min = 50 },
	{ Id = "gravity", Tier = 1, Name = "GRAVITY TESTER", How = "Fall off the map 10 times", Path = "Stats.VoidFalls", Min = 10 },
	{ Id = "floor", Tier = 1, Name = "FLOOR INSPECTOR", How = "Get knocked down 25 times", Path = "Stats.KnockedDown", Min = 25 },
	{ Id = "statue", Tier = 1, Name = "PART-TIME STATUE", How = "Stand still for 30 minutes in total", Path = "Stats.StillSeconds", Min = 1_800 },
	{ Id = "walker", Tier = 1, Name = "FORGOT THE CAR", How = "Walk 5 km", Path = "Stats.WalkMeters", Min = 5_000 },
	{ Id = "borrowing", Tier = 1, Name = "JUST BORROWING", How = "Steal 5 influencers", Path = "Stats.Steals", Min = 5 },
	{ Id = "buffet", Tier = 1, Name = "FREE BUFFET", How = "Get robbed 5 times", Path = "Stats.TimesRobbed", Min = 5 },
	{ Id = "target", Tier = 1, Name = "EASY TARGET", How = "Fall for 5 pranks", Path = "Stats.Pranked", Min = 5 },
	{ Id = "fishy", Tier = 1, Name = "SMELLS LIKE FISH", How = "Pull 10 things out of the clouds", Path = "Stats.CloudCatches", Min = 10 },
	{ Id = "butler", Tier = 1, Name = "CAT'S BUTLER", How = "Pet a cat 10 times", Path = "HiddenTrophies.Pets", Min = 10 },
	{ Id = "learner", Tier = 1, Name = "LEARNER DRIVER", How = "Finish 5 races", Path = "Races.Runs", Min = 5 },
	{ Id = "stomach", Tier = 1, Name = "IRON STOMACH", How = "Eat 10 weird dishes", Path = "Stats.WeirdFood", Min = 10 },
	{ Id = "couple", Tier = 1, Name = "DRAMA REFEREE", How = "Settle 5 influencer dramas", Path = "Stats.DramasSettled", Min = 5 },
	{ Id = "minute_king", Tier = 1, Name = "KING FOR A MINUTE", How = "Grab the crown 5 times in Crown Clash", Path = "Stats.CrownGrabs", Min = 5 },

	-- 2. a habit
	{ Id = "victim", Tier = 2, Name = "PROFESSIONAL VICTIM", How = "Get robbed 25 times", Path = "Stats.TimesRobbed", Min = 25 },
	{ Id = "neighbor", Tier = 2, Name = "SUSPICIOUS NEIGHBOR", How = "Steal 50 influencers", Path = "Stats.Steals", Min = 50 },
	{ Id = "pie", Tier = 2, Name = "PIE DEALER", How = "Pull 50 pranks", Path = "Stats.Pranks", Min = 50 },
	{ Id = "punchline", Tier = 2, Name = "LIVING PUNCHLINE", How = "Fall for 30 pranks", Path = "Stats.Pranked", Min = 30 },
	{ Id = "faller", Tier = 2, Name = "BRIDGES ARE HARD", How = "Fall off the map 50 times", Path = "Stats.VoidFalls", Min = 50 },
	{ Id = "knight", Tier = 2, Name = "CHICKEN KNIGHT", How = "Ride 10 km on mounts", Path = "Mounts.Meters", Min = 10_000 },
	{ Id = "snack", Tier = 2, Name = "CRAB SNACK", How = "Earn a prize in 3 boss fights", Path = "Stats.BossFights", Min = 3 },
	{ Id = "haters", Tier = 2, Name = "HATER MAGNET", How = "Get caught by haters 20 times in Viral Run", Path = "ViralRun.Caught", Min = 20 },
	{ Id = "shoes", Tier = 2, Name = "CLOUD SHOE STORE", How = "Fish out 3 Left Flip-Flops", Path = "Fishing.Log.flipflop.N", Min = 3 },
	{ Id = "walls", Tier = 2, Name = "KNOCKS ON WALLS", How = "Find 4 hidden rooms", Path = "HiddenRooms", Count = true, Min = 4 },
	{ Id = "phones", Tier = 2, Name = "WHOSE PHONE IS THIS", How = "Find 15 golden phones", Path = "GoldenPhones", Count = true, Min = 15 },
	{ Id = "brakes", Tier = 2, Name = "WHAT ARE BRAKES", How = "Drive 100 km", Path = "Missions.DriveMeters", Min = 100_000 },
	{ Id = "plant", Tier = 2, Name = "BAD AT HIDING", How = "Get caught in a disguise 10 times", Path = "Stats.DisguiseBusts", Min = 10 },
	{ Id = "garage", Tier = 2, Name = "PARKING PROBLEM", How = "Own 8 cars", Path = "Vehicles", Count = true, Min = 8 },
	{ Id = "sequel", Tier = 2, Name = "SEQUEL NOBODY ASKED", How = "Rebirth 3 times", Path = "Rebirths", Min = 3 },
	{ Id = "stairs", Tier = 2, Name = "STAIRS ENJOYER", How = "Clear floor 25 of the Fame Tower", Path = "Stats.TowerBest", Min = 25 },
	{ Id = "manager", Tier = 2, Name = "WORST BAND MANAGER", How = "Put on 5 concerts", Path = "Stats.Concerts", Min = 5 },
	{ Id = "weirdo", Tier = 2, Name = "CERTIFIED WEIRDO", How = "Find 8 hidden trophies", Path = "HiddenTrophies.Found", Count = true, Min = 8 },
	{ Id = "trader", Tier = 2, Name = "TRADED MY SOCKS", How = "Make 15 trades", Path = "Stats.Trades", Min = 15 },
	{ Id = "aura_lost", Tier = 2, Name = "AURA: 404 NOT FOUND", How = "Lose 5 Domain Clashes", Path = "Stats.ClashLosses", Min = 5 },

	-- 3. a lifestyle
	{ Id = "menace", Tier = 3, Name = "NEIGHBORHOOD PROBLEM", How = "Steal 200 influencers", Path = "Stats.Steals", Min = 200 },
	{ Id = "bestie", Tier = 3, Name = "BEST FRIEND: FLOOR", How = "Get knocked down 250 times", Path = "Stats.KnockedDown", Min = 250 },
	{ Id = "doctor", Tier = 3, Name = "SHOULD SEE A DOCTOR", How = "Eat 75 weird dishes", Path = "Stats.WeirdFood", Min = 75 },
	{ Id = "cardboard", Tier = 3, Name = "90% CARDBOARD", How = "Open 2,000 crates", Path = "Stats.CratesOpened", Min = 2_000 },
	{ Id = "coins", Tier = 3, Name = "PAYS IN LOOSE COINS", How = "Earn $1B in total", Path = "TotalEarned", Min = 1_000_000_000 },
	{ Id = "hurry", Tier = 3, Name = "LATE FOR DINNER", How = "Win 10 gold medals in races", Path = "Races.Golds", Min = 10 },
	{ Id = "scientist", Tier = 3, Name = "OOPS, I FUSED IT", How = "Fuse 10 hybrids", Path = "Stats.Fusions", Min = 10 },
	{ Id = "aura", Tier = 3, Name = "AURA BILLIONAIRE", How = "Win 15 Domain Clashes", Path = "Stats.ClashWins", Min = 15 },
	{ Id = "hats", Tier = 3, Name = "TOO MANY HATS", How = "Own 20 things in the Closet", Path = "Closet.Owned", Count = true, Min = 20 },
	{ Id = "whisperer", Tier = 3, Name = "CRAB'S WORST ENEMY", How = "Be the MVP of 3 beaten bosses", Path = "Stats.BossMvps", Min = 3 },
	{ Id = "roots", Tier = 3, Name = "GREW ROOTS", How = "Stand still for 10 hours in total", Path = "Stats.StillSeconds", Min = 36_000 },

	-- 4. are you okay?
	{ Id = "online", Tier = 4, Name = "WHAT IS OUTSIDE?", How = "Play for 100 hours", Path = "Missions.PlayMinutes", Min = 6_000 },
	{ Id = "space", Tier = 4, Name = "WENT TO SPACE IN SOCKS", How = "Own the rocket on the Flex Lawn", Path = "Flex.rocket", Min = 1 },
	{ Id = "weirdest", Tier = 4, Name = "FINAL BOSS OF WEIRD", How = "Find all hidden trophies", Path = "HiddenTrophies.Found", Count = true, Min = 26 },
	{ Id = "elevator", Tier = 4, Name = "ELEVATOR WAS BROKEN", How = "Clear floor 100 of the Fame Tower", Path = "Stats.TowerBest", Min = 100 },
	{ Id = "fishbook", Tier = 4, Name = "THE FISH KNOW MY NAME", How = "Catch 50 different cloud creatures", Path = "Fishing.Log", Count = true, Min = 50 },
	{ Id = "rebirths", Tier = 4, Name = "BORN YESTERDAY. AGAIN.", How = "Rebirth 15 times", Path = "Rebirths", Min = 15 },
	{ Id = "followers", Tier = 4, Name = "KNOWS EVERYBODY", How = "Discover 180 influencers", Path = "Discovered", Count = true, Min = 180 },
} :: { Def }

Titles.ById = {} :: { [string]: Def }
for _, def in Titles.List do
	Titles.ById[def.Id] = def
end
Titles.Total = #Titles.List

-- how far the player is, from the save or the snapshot
function Titles.Progress(data: any, def: Def): number
	return PlayerStats.Read(data, def :: any)
end

function Titles.Owns(data: any, id: string): boolean
	local save = type(data) == "table" and data.Titles
	return type(save) == "table" and type(save.Owned) == "table" and save.Owned[id] ~= nil and Titles.ById[id] ~= nil
end

function Titles.OwnsPass(data: any, id: string): boolean
	local save = type(data) == "table" and data.Cosmetics
	local def = BattlePass.Cosmetics[id]
	return def ~= nil and def.Slot == "Title" and type(save) == "table" and type(save.Owned) == "table" and save.Owned[id] == true
end

function Titles.Count(data: any): number
	local n = 0
	for _, def in Titles.List do
		n += if Titles.Owns(data, def.Id) then 1 else 0
	end
	return n
end

-- id of the title over the head: a silly one or a Battle Pass one (ids never clash), nil = none
function Titles.Worn(data: any): string?
	if type(data) ~= "table" then
		return nil
	end
	local id = type(data.Titles) == "table" and data.Titles.Worn
	if type(id) == "string" and Titles.Owns(data, id) then
		return id
	end
	local pass = type(data.Cosmetics) == "table" and data.Cosmetics.Title
	return if type(pass) == "string" and Titles.OwnsPass(data, pass) then pass else nil
end

function Titles.Look(id: string): Look?
	local def = Titles.ById[id]
	if def then
		return { Name = def.Name, Tier = def.Tier, Colors = Titles.Tiers[def.Tier].Colors }
	end
	local pass = BattlePass.Cosmetics[id]
	return if pass and pass.Slot == "Title" then { Name = pass.Name, Tier = Titles.PassTier, Colors = pass.Colors } else nil
end

-- Paints a TextLabel as the title. Used for the name tag and for the window, so both look the same.
function Titles.Dress(label: TextLabel, look: Look)
	for _, name in { "TitleStroke", "TitleColors" } do
		local old = label:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local tier = Titles.Tiers[look.Tier]
	label.Font = Enum.Font.LuckiestGuy
	label.Text = if tier.Mark == "" then look.Name else tier.Mark .. " " .. look.Name .. " " .. tier.Mark
	label.TextColor3 = if #look.Colors == 1 then look.Colors[1] else Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 1
	local stroke = Instance.new("UIStroke")
	stroke.Name = "TitleStroke"
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(22, 18, 38)
	stroke.Parent = label
	if #look.Colors > 1 then
		local gradient = Instance.new("UIGradient")
		gradient.Name = "TitleColors"
		gradient.Color = BattlePass.Gradient({ Colors = look.Colors } :: any)
		gradient.Rotation = if look.Tier == 4 then 20 else 90
		gradient.Parent = label
		if look.Tier == 4 then
			gradient:AddTag("ShinyTitle")
		end
	end
end

return Titles
