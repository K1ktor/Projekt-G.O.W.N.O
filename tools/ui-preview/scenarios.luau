-- Fake player states + "what to open" for tools/ui-preview. Add a scenario here to look at another screen.
local M = {}

local function crateReward(id)
	return { Kind = "Crate", CrateId = id }
end

-- profile: "new" = first minute of the tutorial, "mid" = an hour or two in, "rich" = has seen it all
function M.Snapshot(api, profile: string)
	local C, now = api.Config, api.Now
	local new, rich = profile == "new", profile == "rich"
	local s = {
		Cash = if new then 250 elseif rich then 48_200_000 else 38_450,
		TotalEarned = if new then 0 elseif rich then 2_400_000_000 else 620_000,
		Pending = if new then 0 else 4_210,
		IncomePerSecond = if new then 0 elseif rich then 84_000 else 312,
		IncomeMultiplier = if new then 1 else 1.5,
		Rebirths = if rich then 3 else 0,
		RebirthCost = C.Game.RebirthBaseCost,
		Influencers = {}, Discovered = {}, DiscoveredMutations = {},
		BaseCrates = {}, CrateStash = {},
		Buildings = {}, Base = {}, BaseVersion = 2,
		Vehicles = { scooter = true }, Weapons = { selfie_stick = true },
		Stats = { CratesOpened = if new then 0 else 64, CratesDelivered = 20, Steals = if new then 0 else 3, TimesRobbed = 1, TowerBest = 6, TowerWins = 9, StillSeconds = if new then 0 else 5_432, WalkMeters = if new then 0 else 8_210, VoidFalls = if new then 0 else 12, KnockedDown = if new then 0 else 31 },
		Settings = { MusicMuted = false, SfxMuted = false, MusicVolume = 0.5, SfxVolume = 1 },
		ShieldUntil = 0, LuckPotionUntil = 0,
		SlotCount = 8, UnboxPadCount = 4,
		CarriedCrates = { Count = 0, Max = 1, Items = {} },
		Passes = {}, LivePrices = { Passes = {}, Products = {} },
		LockedUntil = 0, LockReadyAt = 0, ServerBoostUntil = 0,
		IndexBonus = 0, IndexBonuses = {}, FavoriteLimit = 1, FriendBonus = 0, FriendsOnline = 0,
		Achievements = if new then { welcome = now } else { welcome = now, first_crate = now, index_10 = now, first_steal = now },
		Level = if new then 1 elseif rich then 52 else 12, XP = if new then 0 else 740, XPToNext = if new then 60 else 1_150,
		Title = if new then "Nobody" else "Micro Influencer", TitleColor = api.Roblox.Color3.fromRGB(120, 220, 255),
		ServerTime = now,
		Invite = { Friends = 1, Crates = {}, Milestones = {}, FirstInviteDone = true, DailyLeft = 4, Invited = false, RefSeconds = 0 },
	}
	if new then
		s.Tutorial = { Id = "pickup_crate", Index = 1, Total = #C.Rewards.Tutorial, Text = C.Rewards.Tutorial[1].Text, Reward = "$50" }
	else
		local rarities = if rich then C.RarityList else { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
		local want = if rich then 40 else 14
		for i, inf in C.InfluencerList do
			if want > 0 and i % (if rich then 5 else 11) == 1 and table.find(rarities, inf.Rarity) then
				want -= 1
				s.Influencers["u" .. i] = { Id = inf.Id, Mutation = if i % 4 == 0 then "Gold" else "Normal", Copies = 1 + i % 5, Slot = if want > 6 then want - 6 else nil }
				s.Discovered[inf.Id] = true
			end
		end
		for _, b in C.BuildingList do
			if b.Kind == "Lock" or b.Kind == "Garage" or b.Kind == "Armory" then
				s.Buildings[b.Id], s.Base[b.Id] = true, 1
			end
		end
		s.Vehicles.hatchback = true
		s.Weapons.clapback_glove = true
		s.BaseCrates = { ["1"] = { Uid = "c1", CrateId = "gold", PlacedAt = now, UnlockAt = now + 45 } }
	end
	local texts = { "$93.6K", "$187K", "Silver Crate", "$374K", "Gold Crate", "$562K", "Neon Crate" }
	local daily = {}
	for i, d in C.Rewards.Daily do
		daily[i] = { Kind = d.Kind, CrateId = d.CrateId, Text = texts[i] }
	end
	s.Daily = { Day = if new then 1 else 3, Streak = if new then 0 else 2, CanClaim = true, NextClaimAt = now, Rewards = daily }
	local play, ptexts = {}, { "$56K", "Basic Crate", "$187K", "Silver Crate", "$374K", "Gold Crate" }
	for i, d in C.Rewards.Playtime do
		play[i] = { Kind = d.Kind, CrateId = d.CrateId, Minutes = d.Minutes, Text = ptexts[i] }
	end
	local played = if new then 20 else 760
	s.Playtime = { JoinedAt = now - played, Seconds = played, Claimed = if new then {} else { true }, Rewards = play }
	s.Missions = {
		DailyDay = 1, Pending = {},
		Daily = {
			{ Text = "Open 5 crates", Target = 5, Progress = if new then 0 else 5, Reward = { Kind = "Cash" }, RewardText = "$93.6K", Done = not new, Claimed = false },
			{ Text = "Deliver 8 crates to your base", Target = 8, Progress = if new then 0 else 3, Reward = crateReward("silver"), RewardText = "Silver Crate", Done = false, Claimed = false },
			{ Text = "Drive 800 m in any vehicle", Target = 800, Progress = if new then 0 else 512, Reward = { Kind = "Cash" }, RewardText = "$93.6K", Done = false, Claimed = false },
		},
		Bonus = { Reward = crateReward("gold"), RewardText = "Gold Crate", Claimed = false },
		Story = { Text = "Buy 10 base upgrades", Target = 10, Progress = if new then 0 else 6, Reward = { Kind = "Cash" }, RewardText = "$187K", Done = false, Claimed = false, Step = if new then 1 else 9 },
	}
	return s
end

local function vacation(st)
	local uids = {}
	for uid in st.Influencers do table.insert(uids, uid) end
	table.sort(uids)
	local function trip(uid, dest, ago, left, seed)
		return { Dest = dest, Id = st.Influencers[uid].Id, Mutation = st.Influencers[uid].Mutation, Start = st.ServerTime - ago, Back = st.ServerTime + left, Seed = seed }
	end
	st.Vacation = {
		Trips = { [uids[1]] = trip(uids[1], "sock", 2_700, 900, 7), [uids[2]] = trip(uids[2], "volcano", 14_500, -100, 21) },
		Souvenirs = { couch_coin = 3, couch_chip = 1, couch_remote = 1, fridge_pea = 2, soup_duck = 1 }, Count = 5, Sets = { couch = true },
	}
end

local function sponsor(api, phase: string, step: number)
	local Sponsors = api.Require(api.Shared.Sponsors)
	local more = Sponsors.Steps[step + 1]
	return { Phase = phase, InfluencerId = api.Config.InfluencerList[120].Id, Mutation = "Gold", Brand = 1, Step = step,
		Offer = Sponsors.Offer(12_300, step), Next = more and Sponsors.Offer(12_300, step + 1), Risk = more and more.Risk, Until = api.Now + 40 }
end

local function panel(name: string, profile: string?)
	return { Profile = profile or "mid", Run = function(api)
		api.ctx.OpenPanel(name)
	end }
end

-- Battle Pass: level 12 with Premium by default; tab = text of the tab button to press
local function pass(tab: string?, edit: ((any, any) -> ())?, after: ((any) -> ())?)
	return { Profile = "mid", Snapshot = function(s, api)
		local st = { Season = "s1", Points = 2_530, Premium = true, Free = {}, Paid = {}, Bonus = 0, Day = api.Now // 86400, DayPlays = 7, Tasks = {
			w1_open = { T = 25, P = 25, D = true }, w1_deliver = { T = 10, P = 6 }, w1_drive = { T = 3_000, P = 1_240 },
			w1_earn = { T = 360_000, P = 360_000, D = true }, w1_play = { T = 60, P = 45 },
		} }
		for i = 1, 10 do
			st.Free[tostring(i)], st.Paid[tostring(i)] = true, true
		end
		s.BaseIncome, s.BattlePass = s.IncomePerSecond, st
		s.Cosmetics = { Owned = { trail_pixel = true, trail_fire = true }, Trail = "trail_fire" }
		if edit then
			edit(s, st)
		end
	end, Run = function(api)
		api.ctx.OpenPanel("BattlePass")
		local content = api.ctx.Panels.BattlePass.Content
		for _, b in content:GetChildren() do
			if tab and b:IsA("TextButton") and b.Text == tab then
				b.Activated:Fire()
			end
		end
		if after then
			after(content)
		end
	end }
end

-- Garage: presses buttons by name (paint shop: PaintButton, the tab, a colour)
local function garage(...: string)
	local names = { ... }
	return { Profile = "mid", Run = function(api)
		api.ctx.OpenPanel("Garage")
		for _, name in names do
			for _, d in api.ctx.Panels.Garage.Content:GetDescendants() do
				if d:IsA("TextButton") and d.Name == name then
					d.Activated:Fire()
					break
				end
			end
		end
	end }
end

-- Tutorial step (nil = just finished) with this much cash and this many rewards waiting in Missions
local function tutorial(index: number?, cash: number, rewards: number)
	return { Profile = "new", Snapshot = function(s, api)
		local list = api.Config.Rewards.Tutorial
		local def = index and list[index]
		s.Cash, s.Pending, s.Level = cash, 12, 2
		s.Tutorial = if def then { Id = def.Id, Index = index, Total = #list, Text = def.Text, Reward = if def.Reward.CrateId then api.Config.Crates[def.Reward.CrateId].Name else "$" .. def.Reward.Amount } else nil
		for i = 1, rewards do
			s.Missions.Pending[i] = { Text = "Tutorial: " .. list[i].Text, Reward = list[i].Reward, RewardText = "$" .. list[i].Reward.Amount, Source = "Tutorial" }
		end
	end }
end

M.Scenarios = {
	garage_paint = garage("PaintButton", "Body", "purple"), garage_neon = garage("PaintButton", "Glow", "lime"),
	garage_main = garage(), garage_jet = garage("Dot_jet"), garage_throne = garage("Dot_throne"), garage_horn = garage("HornButton", "Horn_duck"),
	pass = pass(), pass_challenges = pass("CHALLENGES"), pass_style = pass("MY STYLE"),
	pass_new = pass(nil, function(s, st)
		st.Points, st.Premium, st.Free, st.Paid, st.Tasks, s.Cosmetics = 0, false, {}, {}, {}, nil
	end),
	pass_free = pass(nil, function(_, st)
		st.Premium, st.Paid = false, {}
	end),
	pass_max = pass(nil, function(_, st)
		st.Points = 10_450
		for i = 1, 47 do
			st.Free[tostring(i)], st.Paid[tostring(i)] = true, true
		end
	end),
	pass_info = pass(nil, nil, function(content)
		for _, d in content:GetDescendants() do
			if d.Name == "Level14" then
				d:FindFirstChildOfClass("TextButton").Activated:Fire()
			end
		end
	end),
	pass_promo = { Profile = "mid", Run = function(api)
		api.ctx.ShowPassPromo()
	end },
	dev = panel("DevConsole"),
	hud = { Profile = "mid" },
	hud_new = { Profile = "new" },
	tut_claim = tutorial(5, 150, 4), tut_studio = tutorial(6, 400, 0), tut_studio_save = tutorial(6, 10, 1),
	tut_open = tutorial(3, 150, 0), tut_done = tutorial(nil, 900, 2),
	hud_rich = { Profile = "rich" },
	hud_busy = { -- everything at once: event timer, boost, shield, cargo, crates, lucky hour, toasts
		Profile = "mid",
		Snapshot = function(s, api)
			s.ServerBoostUntil, s.ShieldUntil = api.Now + 300, api.Now + 600
			s.CarriedCrates = { Count = 2, Max = 2, Items = {} }
			s.Cash = 5_000_000
		end,
		Run = function(api)
			api.Workspace:SetAttribute("CrownEndsAt", api.Now + 90)
			api.Workspace:SetAttribute("LuckEventUntil", api.Now + 200)
			api.Player:SetAttribute("Luck", 4)
			for _, t in { "📦 Silver Crate delivered!", "💵 +$4.2K collected", "🎯 Mission done: Open 5 crates" } do
				api.ctx.Toast(t)
			end
		end,
	},
	hud_menu = { Profile = "mid", Run = function(api)
		api.ctx.MenuButtons.Rewards.Parent.Menu.Activated:Fire()
	end },
	offline = { Profile = "mid", Run = function(api)
		api.Remotes.OfflineEarnings.OnClientEvent:Fire(8_420_000, 30_000, 10_000_000)
	end },
	offline_full = { Profile = "mid", Run = function(api)
		api.Remotes.OfflineEarnings.OnClientEvent:Fire(10_000_000, 200_000, 10_000_000)
	end },
	sponsor_ring = { Profile = "mid", Run = function(api)
		api.Remotes.SponsorCall.OnClientEvent:Fire(sponsor(api, "Ring", 1))
	end },
	sponsor_talk = { Profile = "mid", Run = function(api)
		api.Remotes.SponsorCall.OnClientEvent:Fire(sponsor(api, "Talk", 1))
	end },
	sponsor_max = { Profile = "mid", Run = function(api)
		api.Remotes.SponsorCall.OnClientEvent:Fire(sponsor(api, "Talk", 1))
		api.Remotes.SponsorCall.OnClientEvent:Fire(sponsor(api, "Talk", 5))
	end },
	live_event = { Profile = "mid", Run = function(api)
		api.Workspace:SetAttribute("LiveEventStartAt", api.Now - 60)
		api.Workspace:SetAttribute("LiveEventEndAt", api.Now + 240)
		api.Workspace:SetAttribute("LiveEventId", "crate_storm")
		api.Remotes.Announce.OnClientEvent:Fire("📦 CRATE STORM IS LIVE! Great crates fall from the sky every 30 seconds!", api.Config.LiveEvents.List[2].Color)
		api.Remotes.WorldNumber.OnClientEvent:Fire("mrfeast", 1_204)
	end },
	chaos = { Profile = "mid", Run = function(api)
		api.Workspace:SetAttribute("ChaosEndsAt", api.Now + 43)
		api.Workspace:SetAttribute("ChaosId", "heads")
	end },
	index_world = { Profile = "rich", Run = function(api)
		local counts = api.New("Configuration", "WorldCounts", api.Shared.Parent)
		counts:SetAttribute("Ready", true)
		for i, inf in api.Config.InfluencerList do
			if i % 3 > 0 then
				counts:SetAttribute(inf.Id, if i % 3 == 1 then i * 7 else i * 400)
			end
		end
		api.ctx.OpenPanel("Index")
		for _, b in api.ctx.Panels.Index.Content:GetDescendants() do
			if b.Name == "influencer" and b:IsA("TextButton") then
				b.Activated:Fire()
			end
		end
	end },
	rebirth = panel("Rebirth"), rebirth_ready = panel("Rebirth", "rich"),
	confirm = { Profile = "mid", Run = function(api)
		api.ctx.Confirm("SELL INFLUENCER?", "Sell Alan Walkerr for $54K?\nThis cannot be undone!", "SELL", nil, function() end)
	end },
	rewards_claimed = { Profile = "mid", Snapshot = function(s)
		s.Daily.CanClaim, s.Daily.Day, s.Daily.Streak = false, 3, 3
		s.Daily.NextClaimAt += 40_000
	end, Run = function(api)
		api.ctx.OpenPanel("Rewards")
	end },
	restricted_crates = { Profile = "mid", Run = function(api) -- account that may not buy random items (PaidPolicyService)
		api.Player:SetAttribute("PaidRandomOff", true)
		api.ctx.OpenPanel("Crates")
	end },
	restricted_store = { Profile = "mid", Run = function(api) -- account that may not buy random items (PaidPolicyService)
		api.Player:SetAttribute("PaidRandomOff", true)
		api.ctx.OpenPanel("Store")
	end },
	crates_cash = { Profile = "mid", Run = function(api)
		api.ctx.OpenPanel("Crates")
		api.ctx.Panels.Crates.Content.ScrollingFrame.CanvasPosition = api.Roblox.Vector2.new(0, 400)
	end },
	steal = { Profile = "mid", Run = function(api)
		api.Remotes.StealAlert.OnClientEvent:Fire("xX_Thief_Xx", "Gym Bro Brody", 2)
	end },
	crates = panel("Crates"), inventory = panel("Inventory"), garage = panel("Garage"), weapons = panel("Weapons"),
	store = panel("Store"), rewards = panel("Rewards"), missions = panel("Missions"), index = panel("Index"),
	stats_new = panel("Stats", "new"),
	disguise = { Profile = "mid", Snapshot = function(st)
		st.Disguises = { Owned = { box = true, plant = true } }
	end, Run = function(api)
		api.ctx.OpenPanel("Disguise")
	end },
	disguise_on = { Profile = "mid", Run = function(api)
		local char = api.New("Model", "Me", api.Workspace)
		api.Player.Character = char
		api.Player.CharacterAdded:Fire(char)
		char:SetAttribute("Disguise", "vending")
		char:GetAttributeChangedSignal("Disguise"):Fire()
	end },
	travel_new = panel("Vacations", "new"),
	travel = { Profile = "mid", Snapshot = vacation, Run = function(api)
		api.ctx.OpenPanel("Vacations")
	end },
	travel_send = { Profile = "mid", Snapshot = function(st) st.Vacation = { Trips = {}, Souvenirs = { couch_coin = 1 }, Count = 5, Sets = {} } end, Run = function(api)
		api.ctx.OpenPanel("Vacations")
		local content = api.ctx.Panels.Vacations.Content
		content:FindFirstChild("Send", true).Activated:Fire()
		for _, b in content:GetDescendants() do
			if b.Name:sub(1, 5) == "Pick_" then b.Activated:Fire() break end
		end
	end },
	travel_shelf = { Profile = "mid", Snapshot = vacation, Run = function(api)
		api.ctx.OpenPanel("Vacations")
		api.ctx.Panels.Vacations.Content:FindFirstChild("Tab_Shelf", true).Activated:Fire()
	end },
	travel_unpack = { Profile = "mid", Snapshot = vacation, Run = function(api)
		api.ctx.OpenPanel("Vacations")
		api.Remotes.Vacation.OnClientEvent:Fire("Unpacked", { Id = "mrfeast", Mutation = "Normal", Dest = "soup", Souvenir = "soup_duck", New = true, Cash = 18_400, Crate = "gold" })
	end },
	travel_inventory = { Profile = "mid", Snapshot = vacation, Run = function(api)
		api.ctx.OpenPanel("Inventory")
	end },
	closet_new = panel("Closet", "new"),
	closet = { Profile = "mid", Snapshot = function(st)
		st.Closet = { Owned = { cone = true, party = true, duck = true, pigeon = true, nerd = true }, Worn = {} }
		for uid in st.Influencers do st.Closet.Worn[uid] = { Hat = "duck", Face = "nerd" } end
	end, Run = function(api)
		api.ctx.OpenCloset()
	end },
	closet_try = { Profile = "mid", Run = function(api)
		api.ctx.OpenCloset()
		api.ctx.Panels.Closet.Content:FindFirstChild("Item_pan", true).Activated:Fire()
	end },
	achievements = panel("Achievements"), settings = panel("Settings"), invite = panel("Invite"), trade = panel("Trade"),
	tradeup = panel("TradeUp"), tradeup_filled = { Profile = "rich", Run = function(api)
		api.ctx.OpenPanel("TradeUp")
		for _, b in api.ctx.Panels.TradeUp.Content:GetDescendants() do
			if b:IsA("TextButton") and b.Text == "AUTO FILL" then
				b.Activated:Fire()
			end
		end
	end },
	wheel = { Profile = "mid", Run = function(api)
		local pool, known = api.Require(api.Shared.TradeUp).Pool("gold", "Epic"), {}
		for i, id in pool do
			known[id] = i % 2 == 0 or nil
		end
		local nothing = function() end
		api.Require(api.Player.PlayerScripts.Client.UI.TradeUpWheel).Open({ Rarity = "Epic", Pool = pool, Known = known, OnSpin = nothing, OnClose = nothing })
	end },
	-- the pick window of the fusion machine and its result screen
	fusion = { Profile = "rich", Run = function(api)
		api.Remotes.FusionAction.OnClientEvent:Fire("Pick", "A")
	end },
	fusion_result = { Profile = "mid", Run = function(api)
		local id = api.Config.FusionId({ Id = "leo_messy", Mutation = "Normal", Copies = 1 }, { Id = "tung_tung_tung_sahur", Mutation = "Normal", Copies = 1 })
		local nothing = function() end
		api.Require(api.Player.PlayerScripts.Client.UI.TradeUpResult).Show(api.ctx.Gui, { Id = id, Rarity = api.Config.Influencers[id].Rarity, Mutation = "Normal", Copies = 1, IsNew = true }, nothing, nothing)
	end },
	-- the wheel stopped on somebody the player has: 4th copy = a new star
	wheel_result = { Profile = "mid", Run = function(api)
		local id = api.Require(api.Shared.TradeUp).Pool("gold", "Epic")[1]
		local nothing = function() end
		api.Require(api.Player.PlayerScripts.Client.UI.TradeUpResult).Show(api.ctx.Gui, { Id = id, Rarity = "Epic", Mutation = "Normal", Copies = 4 }, nothing, nothing)
	end }, tower = panel("Tower"),
	market = { Profile = "mid", Run = function(api)
		local now, offers = api.Now, {}
		for i, id in { api.Config.InfluencerList[9].Id, api.Config.InfluencerList[60].Id, api.Config.InfluencerList[120].Id } do
			offers[i] = { Slot = i, Id = id, Price = 20_000 * 10 ^ i, Stock = 1, MaxStock = 2, Bought = false }
		end
		api.Remotes.BlackMarketState.OnClientEvent:Fire({ Active = true, EndsAt = now + 200, NextAt = now + 900, Mood = "Normal", Offers = offers }, true)
	end }, inventory_new = panel("Inventory", "new"), index_new = panel("Index", "new"), inventory_rich = panel("Inventory", "rich"),
}
-- crew panel: no crew yet / host with friends / helping in somebody's base / the invite popup
local function crew(fields: any, run: ((any) -> ())?)
	return { Profile = "mid", Snapshot = function(st)
		st.Crew = { HostId = 0, HostName = "", HostOnline = false, ChipIn = true, Members = {}, Cut = 0, HostBonus = 0 }
		for k, v in fields do
			st.Crew[k] = v
		end
	end, Run = run or function(api)
		api.ctx.OpenPanel("Crew")
	end }
end
M.Scenarios.loading = { Loading = "only", Profile = "new", Wait = 2.6 }
M.Scenarios.loading_slow = { Loading = "only", Profile = "new", Wait = 10 }
M.Scenarios.loading_stuck = { Loading = "only", Profile = "new", Wait = 27 } -- has to be empty
M.Scenarios.loading_done = { Loading = "game", Profile = "new", Wait = 6 } -- has to show only the game
M.Scenarios.crew = crew({})
M.Scenarios.crew_host = crew({ HostBonus = 0.1, Members = {
	{ UserId = 2, Name = "PixelKuba", Paid = 1_250_000, Online = true }, { UserId = 3, Name = "xX_LongNickname_2015_Xx", Paid = 0, Online = false },
} })
M.Scenarios.crew_partner = crew({ HostId = 2, HostName = "PixelKuba", HostOnline = true, Cut = 312 })
M.Scenarios.crew_away = crew({ HostId = 2, HostName = "PixelKuba" })
M.Scenarios.crew_invite = crew({}, function(api)
	api.Remotes.CoopInvite.OnClientEvent:Fire(2, "xX_LongNickname_2015_Xx", 30)
end)
-- stats page: the top, and the silly half further down
for name, y in { stats = 0, stats_end = 830 } do
	M.Scenarios[name] = { Profile = "mid", Snapshot = function(st)
		st.Missions = st.Missions or {}
		st.Missions.PlayMinutes, st.Missions.DriveMeters = 192, 12_430
	end, Run = function(api)
		api.ctx.OpenPanel("Stats")
		api.ctx.Panels.Stats.Content.ScrollingFrame.CanvasPosition = api.Roblox.Vector2.new(0, y)
	end }
end
local freePass = M.Scenarios.pass_free
M.Scenarios.restricted_pass = { Profile = "mid", Snapshot = freePass.Snapshot, Run = function(api)
	api.Player:SetAttribute("PaidRandomOff", true)
	freePass.Run(api)
end }
-- island mini-games: state = Configuration name in ReplicatedStorage, attributes as their services set them
local function miniGame(state: string, attributes: { [string]: any }, zone: string, playing: string, value: ((any) -> any)?)
	return { Profile = "mid", Run = function(api)
		local c = api.New("Configuration")
		c.Name = state
		for k, v in attributes do
			c:SetAttribute(k, if k == "EndsAt" or k == "PhaseEndsAt" or k == "ReadyAt" then api.Now + v else v)
		end
		api.Player:SetAttribute("Zone", zone)
		api.Player:SetAttribute(playing, if value then value(api) else true)
		c.Parent = api.Shared.Parent
	end }
end
M.Scenarios.dino_nest = miniGame("DinoNestState", { Phase = "Look", PhaseEndsAt = 2, Eggs = 3, Golden = true }, "jungle", "InDinoNest")
M.Scenarios.color_crunch_ready = miniGame("ColorCrunchState", { Phase = "Idle", EndsAt = 100, ReadyAt = -5, Length = 120, MinLevel = 0, Grid = "" }, "candy", "Nothing")
M.Scenarios.color_crunch = miniGame("ColorCrunchState", { Phase = "Show", EndsAt = 3, Round = 3, Safe = 5, Alive = 4, MinLevel = 28, Grid = string.rep("1", 64) }, "candy", "InColorCrunch")
M.Scenarios.swamp_soup = miniGame("SwampSoupState", { Phase = "Collect", EndsAt = 0, Need_1 = 2, Have_1 = 1, Need_2 = 2, Have_2 = 0, Need_3 = 0, Have_3 = 0, Need_4 = 2, Have_4 = 2 }, "swamp", "SoupItems", function() return 2 end)
M.Scenarios.bomb_run = miniGame("BombRunState", { Phase = "Sealed", EndsAt = 0, Health = 3, MaxHealth = 4 }, "underburn", "CarryingBomb", function(api) return api.Now + 14 end)
M.Scenarios.boo_bash = miniGame("BooBashState", { Phase = "Play", EndsAt = 18, StartAt = 0, Seed = 5, ReadyAt = -5 }, "boo", "InBooBash")
M.Scenarios.star_hop = miniGame("StarHopState", {}, "moon", "InStarHop", function(api) return api.Now + 21 end)
M.Scenarios.bomb_run_open = miniGame("BombRunState", { Phase = "Open", EndsAt = 80, Health = 0, MaxHealth = 4 }, "underburn", "Nothing")
-- server boss: `at` = where the player stands, `attack` = the last BossAttack
local function boss(attributes: { [string]: any }, at: { number }, attack: any?)
	return { Profile = "mid", Run = function(api)
		local c = api.New("Configuration")
		c.Name = "BossState"
		for k, v in attributes do
			c:SetAttribute(k, if k == "EndsAt" or k == "StartAt" then api.Now + v else v)
		end
		api.Player:SetAttribute("InBossFight", attack ~= nil)
		api.Player:SetAttribute("BossShare", 0.42)
		local char = api.New("Model", "Me", api.Workspace)
		local root = api.New("Part", "HumanoidRootPart", char)
		root.Position = api.Roblox.Vector3.new(at[1], at[2], at[3])
		root.CFrame = api.Roblox.CFrame.new(root.Position)
		api.Player.Character = char
		api.Workspace.BulkMoveTo = function(_, parts, frames)
			for i, p in parts do
				p.CFrame = frames[i]
			end
		end
		c.Parent = api.Shared.Parent
		if attack then
			attack.At = api.Now + 1
			if attack.Kind == "Low" then
				attack.Ends = api.Now + 8
			end
			api.Task.delay(0.3, function()
				api.Remotes.BossAttack.OnClientEvent:Fire(attack)
			end)
		end
	end }
end
M.Scenarios.boss_join = boss({ Phase = "Warn", StartAt = -5, EndsAt = 40, Health = 1 }, { 0, 3, 0 })
M.Scenarios.boss_wait = boss({ Phase = "Warn", StartAt = -5, EndsAt = 40, Health = 1 }, { -92, 4, -410 })
M.Scenarios.boss_flash = boss({ Phase = "Fight", StartAt = -60, EndsAt = 120, Health = 0.64, Yaw = math.pi }, { -92, 4, -430 }, { Kind = "Flash", Dir = math.pi })
M.Scenarios.boss_low = boss({ Phase = "Fight", StartAt = -60, EndsAt = 120, Health = 0.31, Yaw = math.pi, Rage = true }, { -92, 4, -430 }, { Kind = "Low" })
-- car races: parked in the box / driving / the card after the finish
local function race(attributes: (any) -> { [string]: any }, result: any?)
	return { Profile = "mid", Snapshot = function(st)
		st.Races = { Best = { block = { street = 42_310 } }, Runs = 3, Golds = 0 }
	end, Run = function(api)
		local V3, CF = api.Roblox.Vector3, api.Roblox.CFrame
		local char = api.New("Model", "Kid123", api.Workspace)
		local root = api.New("Part", "HumanoidRootPart", char)
		root.CFrame, root.Position = CF.new(-390, 3, 100), V3.new(-390, 3, 100)
		local hum = api.New("Humanoid", "Humanoid", char)
		local car = api.New("Model", "Car", api.Workspace)
		car:SetAttribute("VehicleId", "hatchback")
		local chassis = api.New("Part", "Chassis", car)
		chassis.CFrame, chassis.Position = root.CFrame, root.Position
		hum.Health, hum.SeatPart = 100, api.New("VehicleSeat", "DriverSeat", car)
		api.Player.Character = char
		local folder = api.New("Configuration", "RaceState")
		local track = api.New("Configuration", "block", folder)
		track:SetAttribute("StartPos", V3.new(-390, 0, 130))
		for i = 1, 8 do
			track:SetAttribute("G" .. i, V3.new(-320 + i * 40, 0, 255))
		end
		track:SetAttribute("LobbyEndsAt", api.Now + 5)
		track:SetAttribute("LobbyCount", 2)
		for k, v in attributes(api) do
			api.Player:SetAttribute(k, v)
		end
		folder.Parent = api.Shared.Parent
		if result then
			api.Remotes.RaceResult.OnClientEvent:Fire(result)
		end
	end }
end
M.Scenarios.race_box = race(function() return {} end)
M.Scenarios.race_lobby = race(function() return { RaceLobby = "block" } end)
M.Scenarios.race_count = race(function(api) return { InRace = "block", RaceStartAt = api.Now + 2.5, RaceGate = 1 } end)
M.Scenarios.race_drive = race(function(api) return { InRace = "block", RaceStartAt = api.Now - 24, RaceT0 = api.Now - 23.6, RaceGate = 4, RacePlace = "2/3" } end)
M.Scenarios.race_result = race(function() return {} end, { Track = "block", Class = "street", Time = 44.87, Old = 46.02, Medal = "Silver", Cash = 12_600, Fame = 10, Place = 1, Of = 2, Win = true, Record = true })
-- police: the wanted meter / a chase / the ticket / got away
local function police(attributes: { [string]: any }, chase: number?, result: any?)
	return { Profile = "mid", Run = function(api)
		local folder = api.New("Configuration", "PoliceState")
		for k, v in attributes do
			api.Player:SetAttribute(k, v)
		end
		if chase then
			local c = api.New("Configuration", tostring(api.Player.UserId))
			for k, v in { At = api.Roblox.Vector3.new(0, 0, 20), Level = chase, StartAt = api.Now - 10, EndsAt = api.Now + 22, Phase = "Chase" } do
				c:SetAttribute(k, v)
			end
			c.Parent = folder
		end
		folder.Parent = api.Shared.Parent
		if result then
			api.Remotes.PoliceResult.OnClientEvent:Fire(result)
		end
	end }
end
M.Scenarios.police_wanted = police({ PoliceHeat = 63, PoliceDeed = "Horn" })
M.Scenarios.police_chase = police({}, 2)
M.Scenarios.police_ticket = police({}, nil, { Kind = "Caught", Level = 1, Seconds = 9, Cash = 1_240 })
M.Scenarios.police_escaped = police({}, nil, { Kind = "Escaped", Level = 2, Seconds = 32, Cash = 48_200, Fame = 8 })
-- golden elevator of the VIP island: `into` = seconds since the phase started
local function hotel(phase: string, into: number, length: number, more: { [string]: any }, inside: boolean)
	return { Profile = "mid", Run = function(api)
		local c = api.New("Configuration")
		c.Name = "VipHotelState"
		for k, v in { Phase = phase, StartAt = api.Now - into, EndsAt = api.Now - into + length, Boarding = 0, Seed = 7, Level = 0, Center = api.Roblox.Vector3.new(390, 70, 1000) } do
			c:SetAttribute(k, v)
		end
		for k, v in more do
			c:SetAttribute(k, if k == "Boarding" then api.Now + v else v)
		end
		for k, v in { Zone = "vip", VipTrip = "Island", VipRide = not inside or nil, InHotel = inside or nil, HotelGold = if inside then 46 else nil, HotelGrabbed = "," } do
			api.Player:SetAttribute(k, v)
		end
		c.Parent = api.Shared.Parent
	end }
end
M.Scenarios.hotel_lobby = hotel("Lobby", 5, 0, { Boarding = 7 }, false)
M.Scenarios.hotel_slide = hotel("Ride", 2, 6.5, { Level = 4, Floor = "disco", Mod = "Double" }, true)
M.Scenarios.hotel_floor = hotel("Open", 1, 12, { Level = 4, Floor = "disco", Mod = "Double" }, true)
M.Scenarios.hotel_hurry = hotel("Open", 9.5, 12, { Level = 4, Floor = "disco" }, true)
-- hidden trophies: the tab with hints, and the card of a fresh one
local function hiddenSave(st: any, api: any)
	st.Tutorial = nil
	st.HiddenTrophies = { Found = { wrong_house = api.Now, airbag = api.Now, tough_crowd = api.Now }, Pets = 4, Paid = {} }
end
M.Scenarios.hidden_trophies = { Profile = "mid", Snapshot = hiddenSave, Run = function(api)
	api.ctx.OpenPanel("Achievements")
	api.ctx.Panels.Achievements.Content:FindFirstChild("TabHidden").Activated:Fire()
end }
M.Scenarios.hidden_trophy_card = { Profile = "mid", Snapshot = hiddenSave, Run = function(api)
	api.Remotes.HiddenTrophyFound.OnClientEvent:Fire("house_guest", 18_720, 4)
end }
-- the card after the first visit in a hidden room
M.Scenarios.hidden_room = { Profile = "mid", Snapshot = function(st)
	st.HiddenRooms = { luck = true, slumber = true }
	st.Tutorial = nil
end, Run = function(api)
	api.Remotes.HiddenRoom.OnClientEvent:Fire("In", "staff", 37_440)
end }
-- entering an island that still hides golden phones
M.Scenarios.golden_phone = { Profile = "mid", Snapshot = function(st)
	st.GoldenPhones = { hub_1 = true, hub_4 = true, desert_1 = true }
	st.Tutorial = nil
end, Run = function(api)
	local c = api.New("Configuration")
	c.Name = "GoldenPhoneSpots"
	c:SetAttribute("desert_2", api.Roblox.Vector3.new(0, 3, 0))
	api.Player:SetAttribute("Zone", "desert")
	c.Parent = api.Shared.Parent
end }
-- cloud fishing: the button at an edge, the bite, the bar, the catch; then the book (UI/FishingBook)
local function fishLog(st: any)
	st.Tutorial = nil
	st.Fishing = { Rod = 2, Pages = {}, Log = {
		fluffin = { N = 14, Kg = 1.12 }, wifish = { N = 9, Kg = 1.87 }, sidefish = { N = 2, Kg = 3.4 }, hashray = { N = 1, Kg = 11.05 },
		boot = { N = 6, Kg = 2.2 }, pizza = { N = 3, Kg = 0.44 }, cactuna = { N = 1, Kg = 2.8 },
	} }
end
local function fishing(...: any)
	local states = { ... }
	return { Profile = "mid", Snapshot = fishLog, Run = function(api)
		local V3 = api.Roblox.Vector3.new
		local char = api.New("Model", "Kid123", api.Workspace)
		api.New("Part", "HumanoidRootPart", char).Position = V3(-236, 3, -334)
		local hum = api.New("Humanoid", "Humanoid", char)
		hum.Health, hum.MoveDirection = 100, V3(0, 0, 0)
		api.Player.Character = char
		api.Workspace.GetPartBoundsInBox = function() return {} end
		local map = api.Workspace:FindFirstChild("Map") or api.New("Folder", "Map", api.Workspace)
		local hub = api.New("Configuration", "hub", map:FindFirstChild("Zones") or api.New("Folder", "Zones", map))
		for k, v in { Center = V3(0, 0, 0), HalfX = 900, HalfZ = 340 } do
			hub:SetAttribute(k, v)
		end
		api.Task.wait(0.5)
		for _, state in states do
			api.Remotes.FishState.OnClientEvent:Fire(state)
		end
	end }
end
M.Scenarios.fish_edge = fishing()
M.Scenarios.fish_bite = fishing({ Phase = "Bite" })
M.Scenarios.fish_reel = fishing({ Phase = "Reel", Tier = "Legendary", Round = 2, Misses = 1, Start = -0.5, Rounds = { { Center = 0.5, Width = 0.2, Period = 2 }, { Center = 0.68, Width = 0.19, Period = 1.8 }, {}, {} } })
M.Scenarios.fish_caught = fishing({ Phase = "Caught", Id = "cumuluswhale", Kg = 121.4, Cash = 37_400, New = true })
M.Scenarios.fish_crate = fishing({ Phase = "Caught", Id = "crate", Kg = 41.3, Cash = 0, Crate = "Gold Crate", Record = true })
local function book(tab: string)
	return { Profile = "mid", Snapshot = fishLog, Run = function(api)
		api.ctx.OpenPanel("Fishing")
		api.ctx.Panels.Fishing.Content.Tabs[tab].Activated:Fire()
	end }
end
M.Scenarios.fish_book = book("hub")
M.Scenarios.fish_junk = book("anywhere")
M.Scenarios.fish_rods = book("rods")
-- aquarium: a full tank with a giant, and a player who never caught anything
M.Scenarios.aquarium = { Profile = "mid", Snapshot = function(st)
	fishLog(st)
	local log = st.Fishing.Log
	log.goldengold, log.underboss, log.duck, log.phantomjelly = { N = 1, Kg = 118.2 }, { N = 1, Kg = 51 }, { N = 3, Kg = 0.3 }, { N = 1, Kg = 4 }
	st.Aquarium = { Set = true, Fish = { { Id = "goldengold", Name = 1 }, { Id = "duck", Name = 8 }, { Id = "sidefish", Name = 4 } } }
end, Run = function(api)
	api.ctx.OpenPanel("Aquarium")
end }
M.Scenarios.aquarium_empty = panel("Aquarium")
M.Scenarios.emotes = panel("Emotes")
-- fireworks: the shop, the AGAIN button after a shot, the New Year countdown
local function stocked(st: any)
	st.Tutorial = nil
	st.Fireworks = { Stock = { pop = 3, heart = 2, party = 1 }, Gift = 0 }
end
M.Scenarios.fireworks = { Profile = "rich", Snapshot = stocked, Run = function(api)
	api.ctx.OpenPanel("Fireworks")
end }
M.Scenarios.fireworks_again = { Profile = "rich", Snapshot = stocked, Run = function(api)
	api.ctx.OpenPanel("Fireworks")
	api.ctx.Panels.Fireworks.Content:FindFirstChild("Item_heart", true).Shoot.Activated:Fire()
end }
local function newYear(left: number)
	return { Profile = "mid", Snapshot = stocked, Run = function(api)
		local light, C = api.Workspace.Parent.Lighting, api.Roblox.Color3.fromRGB
		light.ClockTime, light.Brightness, light.Ambient, light.OutdoorAmbient = 14.5, 2, C(130, 130, 142), C(175, 176, 190)
		api.Workspace:SetAttribute("NewYearPlace", "Tokyo")
		api.Workspace:SetAttribute("NewYearYear", 2027)
		api.Workspace:SetAttribute("NewYearAt", api.Workspace:GetServerTimeNow() + left)
	end }
end
M.Scenarios.newyear_soon = newYear(400)
M.Scenarios.newyear_call = newYear(40)
M.Scenarios.newyear_ten = newYear(8)
M.Scenarios.newyear_now = newYear(1)
M.Scenarios.pranks = panel("Pranks")
M.Scenarios.mounts = { Profile = "mid", Snapshot = function(st)
	st.Tutorial = nil
	st.Mounts = { Owned = { stick = true, chicken = true }, Last = "chicken", Meters = 2_345 }
end, Run = function(api)
	api.ctx.OpenPanel("Mounts")
end }
M.Scenarios.food = panel("FoodMenu")
M.Scenarios.titles_first = { Profile = "mid", Run = function(api)
	api.ctx.OpenPanel("Titles")
end }
M.Scenarios.titles = { Profile = "mid", Snapshot = function(st, api)
	st.Tutorial = nil
	st.Stats.TimesRobbed, st.Stats.Pranked, st.Stats.WeirdFood = 26, 3, 61
	st.Flex = { rocket = 1 }
	st.Cosmetics = { Owned = { title_meme = true } }
	st.Titles = { Owned = { space = api.Now, victim = api.Now + 60, boxes = api.Now, buffet = api.Now, gravity = api.Now, floor = api.Now, walker = api.Now, statue = api.Now }, Worn = "space" }
end, Run = function(api)
	api.ctx.OpenPanel("Titles")
end }
-- photo mode: its buttons, the picture card, and photo_exit = no picture, checks that everything is given back
local function photo(run: ((any, any, any) -> ())?)
	return { Profile = "mid", Run = function(api)
		local char = api.New("Model", "Kid123", api.Workspace)
		local root = api.New("Part", "HumanoidRootPart", char)
		root.CFrame, root.Position = api.Roblox.CFrame.new(), api.Roblox.Vector3.new(0, 3, 0)
		root.LocalTransparencyModifier = 0
		local hum = api.New("Humanoid", "Humanoid", char)
		hum.Health = 100
		api.Player.Character = char
		api.Workspace.Spherecast = function() end
		api.Workspace.CurrentCamera.CameraType = api.Roblox.Enum.CameraType.Custom
		api.ctx.OpenPanel("Photo")
		if run then
			run(api, root, hum)
		end
	end }
end
M.Scenarios.photo = photo()
M.Scenarios.photo_card = photo(function(api)
	api.Player.PlayerGui.PhotoModeUI.Photo.Visible = true
end)
M.Scenarios.photo_exit = photo(function(api, root, hum)
	local ctx, cam, V = api.ctx, api.Workspace.CurrentCamera, api.Roblox.Vector3.new
	local screen, Custom = api.Player.PlayerGui.PhotoModeUI, api.Roblox.Enum.CameraType.Custom
	local lighting, prompts = api.Workspace.Parent.Lighting, api.Workspace.Parent.ProximityPromptService
	local char = api.Player.Character
	ctx.CloseAll()
	prompts.Enabled = true
	local causes: { { any } } = {
		{ "closed by a cutscene", function() ctx.CloseAll() end },
		{ "damage", function() hum.Health -= 5 end },
		{ "death", function() hum.Health = 0 end, function() hum.Health = 100 end },
		{ "teleport", function() root.Position = V(300, 3, 0) end },
		{ "pushed away slowly", function(wait)
			for _ = 1, 8 do
				root.Position += V(2, 0, 0)
				wait()
			end
		end },
		{ "knocked", function() char:SetAttribute("Knocked", true) end, function() char:SetAttribute("Knocked", nil) end },
		{ "vehicle", function() hum.SeatPart = root end, function() hum.SeatPart = nil end },
		{ "mini-game", function() api.Player:SetAttribute("InViralRun", true) end, function() api.Player:SetAttribute("InViralRun", nil) end },
		{ "server moment", function() api.New("ColorCorrectionEffect", "ServerMomentCC", lighting) end, function() lighting.ServerMomentCC:Destroy() end },
		{ "robbery", function() api.Remotes.StealAlert.OnClientEvent:Fire("Thief", "Brody", 2) end },
		{ "somebody takes the camera", function() cam.CameraType = api.Roblox.Enum.CameraType.Fixed end, function() cam.CameraType = Custom end },
	}
	for _, c in causes do
		cam.CFrame = api.Roblox.CFrame.new(1, 9, 9)
		local before = cam.CFrame
		ctx.OpenPanel("Photo")
		assert(ctx.Panels.Photo.IsOpen and screen.Enabled and not ctx.Gui.Enabled, c[1] .. ": did not open")
		assert(lighting:FindFirstChild("PhotoFilter") and not prompts.Enabled, c[1] .. ": no filter or prompts are on")
		api.Task.wait(0.2)
		assert(ctx.Panels.Photo.IsOpen, c[1] .. ": closed without a reason")
		c[2](function() api.Task.wait(0.05) end)
		api.Task.wait(0.2)
		assert(not ctx.Panels.Photo.IsOpen and not screen.Enabled and ctx.Gui.Enabled and prompts.Enabled, c[1] .. ": still on")
		assert(not lighting:FindFirstChild("PhotoFilter"), c[1] .. ": the filter stayed")
		if c[3] then
			if hum.Health > 0 and c[1] ~= "somebody takes the camera" then
				ctx.OpenPanel("Photo")
				assert(not ctx.Panels.Photo.IsOpen, c[1] .. ": opens again too early")
			end
			c[3]()
		end
		assert(cam.CameraType == Custom, c[1] .. ": camera type")
		if c[1] == "damage" then
			assert(cam.CFrame == before, "camera is not back where it was")
		end
	end
	-- the shutter: no buttons in the picture, then the card; leaving while it is taken shows nothing
	local ready: any, buttons = nil, screen.Controls
	api.Workspace.Parent.CaptureService.CaptureScreenshot = function(_, cb)
		assert(not buttons.Visible, "buttons in the picture")
		ready = cb
	end
	for _, leave in { false, true } do
		ready = nil
		ctx.OpenPanel("Photo")
		buttons.Rail.Shutter.Activated:Fire()
		api.Task.wait(0.2)
		assert(ready, "no picture taken")
		if leave then
			ctx.CloseAll()
		end
		ready("rbxtemp://1")
		api.Task.wait(0.2)
		assert(screen.Photo.Visible == not leave and (leave or buttons.Visible), "picture card")
		ctx.CloseAll()
		assert(ctx.Gui.Enabled and not screen.Photo.Visible, "closed with the card")
	end
	-- somebody else's base
	local plot = api.New("Model", "Plot1", api.Workspace:FindFirstChild("Plots") or api.New("Folder", "Plots", api.Workspace))
	plot:SetAttribute("OwnerUserId", 2)
	local base = api.New("Part", "Base", plot)
	base.CFrame, base.Size = api.Roblox.CFrame.new(root.Position), V(144, 1, 126)
	ctx.OpenPanel("Photo")
	assert(not ctx.Panels.Photo.IsOpen, "opens inside a foreign base")
	print("photo_exit: OK")
end)
M.Scenarios.photo_exit.Wait = 10
-- two influencers fight in my base (UI/Drama): the question, a good end, a bad end; drama_check has the assertions
local function drama(index: number, after: ((any, any) -> ())?)
	return { Profile = "mid", Wait = 9, Run = function(api)
		local char = api.New("Model", "Char", api.Workspace)
		local root = api.New("Part", "HumanoidRootPart", char)
		root.Position = api.Roblox.Vector3.new(0, 3, 0)
		api.Player.Character = char
		local plot = api.New("Model", "Plot1", api.Workspace:FindFirstChild("Plots") or api.New("Folder", "Plots", api.Workspace))
		plot:SetAttribute("OwnerUserId", api.Player.UserId)
		local base = api.New("Part", "Base", plot)
		base.Position = api.Roblox.Vector3.new(0, 0, 0)
		local list = api.Config.InfluencerList
		local folder = api.New("Folder", "Influencers", plot)
		for _, uid in { "a", "b" } do
			local star = api.New("Model", uid, folder)
			star:SetAttribute("Uid", uid)
			local head = api.New("Part", "Head", star)
			head.Position, head.Size = api.Roblox.Vector3.new(5, 5, 0), api.Roblox.Vector3.new(2, 2, 2)
			local plate = api.New("BillboardGui", "InfluencerBillboard", star)
			plate.Adornee, plate.Size, plate.StudsOffsetWorldSpace = head, api.Roblox.UDim2.fromOffset(210, 114), api.Roblox.Vector3.new(0, 3.2, 0)
		end
		api.Remotes.DramaState.OnClientEvent:Fire({ Phase = "Start", Drama = index, Until = api.Workspace:GetServerTimeNow() + 45,
			A = { Uid = "a", Id = list[150].Id, Mutation = "Gold" }, B = { Uid = "b", Id = list[60].Id, Mutation = "Normal" } })
		api.Task.wait(6)
		api.ctx.CloseAll() -- the daily rewards opened by themselves
		if after then
			after(api, root)
		end
	end }
end
local function dramaEnd(good: boolean, reward: string)
	return function(api)
		api.Remotes.DramaState.OnClientEvent:Fire({ Phase = "Result", Drama = 1, Choice = 1, Good = good, Reward = reward, Tip = if reward == "Tip" then 9_400 else nil })
	end
end
M.Scenarios.drama = drama(8)
M.Scenarios.drama_buzz = drama(1, dramaEnd(true, "Buzz"))
M.Scenarios.drama_tip = drama(1, dramaEnd(true, "Tip"))
M.Scenarios.drama_cloud = drama(1, dramaEnd(false, "Cloud"))
M.Scenarios.drama_check = drama(2, function(api, root)
	local me, gui = api.Player, api.ctx.Gui
	local card = assert(gui:FindFirstChild("DramaCard"), "the card comes after the first lines")
	assert(me:GetAttribute("DramaOn") and not api.ctx.IsCalm(), "nothing else may pop up")
	card.Body.Choice2.Activated:Fire()
	assert(gui:FindFirstChild("DramaCard"), "waits for the answer")
	dramaEnd(true, "Buzz")(api)
	assert(gui.DramaCard.Body:FindFirstChild("Ending"), "shows how it ended")
	assert(not api.Workspace:FindFirstChild("DramaCloud"), "no rain after a good end")
	gui.DramaCard.Skip.Activated:Fire()
	assert(not gui:FindFirstChild("DramaCard"), "X closes the result")
	api.Task.wait(7)
	assert(not gui:FindFirstChild("DramaCard") and not me:GetAttribute("DramaOn"), "leaves by itself")
	api.Remotes.DramaState.OnClientEvent:Fire({ Phase = "Start", Drama = 3, Until = api.Workspace:GetServerTimeNow() + 45, A = { Uid = "a", Id = "mrfeast" }, B = { Uid = "b", Id = "leo_messy" } })
	api.Task.wait(6)
	assert(gui:FindFirstChild("DramaCard"), "the second one")
	root.Position = api.Roblox.Vector3.new(500, 3, 0)
	api.Task.wait(1)
	assert(not gui:FindFirstChild("DramaCard"), "walking away closes it")
	api.Remotes.DramaState.OnClientEvent:Fire({ Phase = "Over" })
	api.Task.wait(8)
	assert(not me:GetAttribute("DramaOn"), "over")
	root.Position = api.Roblox.Vector3.new(0, 3, 0)
	api.Remotes.DramaState.OnClientEvent:Fire({ Phase = "Start", Drama = 1, Until = api.Workspace:GetServerTimeNow() + 45, A = { Uid = "a", Id = "mrfeast" }, B = { Uid = "b", Id = "leo_messy" } })
	api.Task.wait(0.5)
	local shown = 0
	for _, b in api.Workspace.DramaFX:GetChildren() do
		shown += if b.Enabled then 1 else 0
	end
	assert(shown == 1, "one of them is shouting")
	dramaEnd(false, "Cloud")(api)
	assert(api.Workspace:FindFirstChild("DramaCloud"), "rain after a bad end")
	print("drama_check: OK")
end)
M.Scenarios.drama_check.Wait = 40
-- the phone with HONKLE (UI/Feed): a drop, a post of an own influencer, nonsense; feed_mine = second tab
local function feed(run: ((any) -> ())?)
	return { Profile = "mid", Wait = 1, Run = function(api)
		local ctx, rgb = api.ctx, api.Roblox.Color3.fromRGB
		local star, own = api.Config.InfluencerList[150], api.Config.InfluencerList[60]
		local function post(id, extra)
			local p = { Id = id, Kind = "x", Text = "", At = api.Now - id * 70, Crowd = 4_000, Likes = 0, Comments = { { By = "potato_cam", Text = "who is watching this from a tree?" }, { By = "snail_mail", Text = "please put this on a mug" } } }
			for k, v in extra do
				p[k] = v
			end
			return p
		end
		ctx.OpenPanel("Feed")
		api.Remotes.FeedState.OnClientEvent:Fire({ Kind = "All", Liked = { 1 }, Said = { 1 }, Posts = {
			post(1, { Name = "Crate Gossip", Handle = "crate_gossip", Emoji = "👀", Color = rgb(255, 120, 190), Text = "Wiktor_The_Great_123 + " .. star.Name .. " = the collab nobody saw coming. Except me. I see everything.", Likes = 3, LikedBy = "Kid123",
				Pic = { Emoji = "📦", Colors = { rgb(255, 170, 40), rgb(255, 90, 140) }, Star = star.Id }, Comments = { { By = "llama_dot_exe", Text = "the box did all the work, change my mind" }, { By = "Kid123", Text = "honk honk", Real = true } } }),
			post(2, { Name = own.Name, Handle = "somebody_famous", Star = own.Id, Owner = api.Player.UserId, Mutation = "Gold", Text = "I make $1.2K a second and I still can't reach the itch on my back." }),
			post(3, { Name = "Pond Duck", Handle = "duck_official", Emoji = "🦆", Color = rgb(90, 190, 110), Text = "Loud boom. Feathers everywhere. Turns out Kid123 did Rebirth 4. Respect.", Pic = { Emoji = "💥", Colors = { rgb(255, 90, 40), rgb(255, 220, 70) } } }),
		} })
		if run then
			run(api)
		end
	end }
end
M.Scenarios.feed = feed()
M.Scenarios.feed_scrolled = feed(function(api)
	api.Remotes.FeedState.OnClientEvent:Fire({ Kind = "Post", Post = { Id = 9, Kind = "quiet", Name = "Pond Duck", Handle = "duck_official", Emoji = "🦆", Color = api.Roblox.Color3.new(0, 1, 0), Text = "Quack.", At = api.Now, Crowd = 5, Likes = 0, Comments = {} } })
	api.ctx.Panels.Feed.Content.ScrollingFrame.CanvasPosition = api.Roblox.Vector2.new(0, 560)
end)
M.Scenarios.feed_mine = feed(function(api)
	api.ctx.Panels.Feed.Content.TabMine.Activated:Fire()
end)
M.Scenarios.feed_menu = { Profile = "mid", Run = function(api)
	api.Workspace:SetAttribute("FeedSeq", 3)
	api.ctx.MenuButtons.Rewards.Parent.Menu.Activated:Fire()
end }
-- likes, comments, pill and tabs without a picture to look at
M.Scenarios.feed_check = feed(function(api)
	local ctx, content = api.ctx, api.ctx.Panels.Feed.Content
	local list, sent = content.ScrollingFrame, {}
	ctx.Fire = function(name, ...)
		table.insert(sent, { name, ... })
	end
	local function cards()
		local out = {}
		for _, c in list:GetChildren() do
			if c.Name == "Post" then
				table.insert(out, c)
			end
		end
		table.sort(out, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		return out
	end
	local c = cards()
	assert(#c == 3, "three posts")
	assert(c[1].LikedBy.Text:find("you", 1, true), "liked by you")
	c[2].Bar.Like.Activated:Fire()
	assert(#sent == 1 and sent[1][2] == "Like" and sent[1][3] == 2 and c[2].LikedBy.Visible, "like")
	c[2].Bar.Like.Activated:Fire()
	assert(#sent == 1, "two likes at once")
	api.Task.wait(0.5)
	c[3].Bar.Say.Activated:Fire()
	c[3].Bar.Say.Activated:Fire()
	assert(#sent == 2 and sent[2][2] == "Comment", "one comment")
	api.Remotes.FeedState.OnClientEvent:Fire({ Kind = "Update", Id = 3, Likes = 5, LikedBy = "Ann", Comment = { By = "Kid", Text = "honk", Real = true } })
	assert(c[3].LikedBy.Text == "Liked by Ann and 4 more here", c[3].LikedBy.Text)
	assert(#c[3].Comments:GetChildren() == 4, "new comment is shown")
	api.Remotes.FeedState.OnClientEvent:Fire({ Kind = "Post", Post = { Id = 9, Kind = "quiet", Name = "Pond Duck", Handle = "d", Emoji = "🦆", Color = api.Roblox.Color3.new(0, 1, 0), Text = "Quack.", At = api.Now, Crowd = 5, Likes = 0, Comments = {} } })
	assert(#cards() == 3 and content.NewPosts.Visible, "a new post waits behind the pill")
	content.TabMine.Activated:Fire()
	assert(#cards() == 1 and not content.NewPosts.Visible, "my stars")
	content.TabAll.Activated:Fire()
	assert(#cards() == 4, "all with the new one")
	ctx.CloseAll()
	assert(sent[#sent][2] == "Close", "server is told")
	api.Task.wait(0.5)
	assert(#cards() == 0, "cards are removed")
	print("feed_check: OK")
end)
M.Scenarios.feed_check.Wait = 3
-- offer_<key>: the Robux offer window (UI/OfferPromo)
for _, key in { "VIP", "DoubleCash", "ExtraSlots", "TurboCrate", "TurboOpCrate", "ViralCrate", "CashLarge", "ViralHour" } do
	M.Scenarios["offer_" .. key] = { Profile = "mid", Run = function(api)
		api.ctx.ShowOffer(key)
	end }
end
-- Roblox's own controls drawn as grey boxes: weapon hotbar (n slots) and the jump button on touch
local function robloxControls(api, slots: number)
	local cam = api.Workspace.CurrentCamera.ViewportSize
	local touch = api.Touch
	local g = api.New("ScreenGui", "RobloxControls", api.Player.PlayerGui)
	local function box(name, pos, size)
		local f = api.New("TextLabel", name, g)
		f.Position, f.Size, f.Text, f.TextSize = api.Roblox.UDim2.new(1, pos[1], 1, pos[2]), api.Roblox.UDim2.fromOffset(size, size), name, 14
		f.BackgroundColor3, f.BackgroundTransparency = api.Roblox.Color3.fromRGB(40, 40, 40), 0.4
		f.TextColor3 = api.Roblox.Color3.new(1, 1, 1)
	end
	if touch and cam.X < 1024 then
		slots = math.min(slots, 3)
	end
	for i = 1, slots do
		box("slot" .. i, { -cam.X / 2 + (i - 1 - slots / 2) * 65 + 2, -65 }, 60)
	end
	if touch then
		local small = math.min(cam.X, cam.Y) <= 500
		box("JUMP", if small then { -95, -90 } else { -170, -210 }, if small then 70 else 120)
	end
end
-- everything that shares the screen: DANCE, DOMAIN, FIRE/ALT, hotbar, toasts / the buttons of a car
M.Scenarios.controls = { Profile = "mid", Scripts = { "DomainClash" }, Run = function(api)
	robloxControls(api, 6)
	local pad = api.ctx.Gui:FindFirstChild("WeaponButtons")
	if pad then
		pad.Visible = api.Touch
	end
	api.Player.PlayerGui:FindFirstChild("ChallengeButton", true).Visible = true
	api.ctx.Toast("🎯 Mission done: Open 5 crates")
end }
-- the same with every optional button on: PRANK, RIDE, firework AGAIN, FISH
M.Scenarios.controls_all = { Profile = "mid", Scripts = { "DomainClash" }, Run = function(api)
	M.Scenarios.controls.Run(api)
	for _, b in api.Player.PlayerGui:FindFirstChild("SideActions", true).Inner:GetChildren() do
		if b:IsA("GuiObject") then
			b.Visible = true
		end
	end
	local fish = api.Player.PlayerGui:FindFirstChild("FishButton", true)
	if fish then
		fish.Visible, fish.Parent.Visible = true, true
	end
end }
M.Scenarios.controls_menu = { Profile = "mid", Scripts = { "DomainClash" }, Run = function(api)
	robloxControls(api, 6)
	api.ctx.MenuButtons.Rewards.Parent.Menu.Activated:Fire()
end }
M.Scenarios.controls_car = { Profile = "mid", Scripts = { "DomainClash", "Speedometer" }, Run = function(api)
	robloxControls(api, 6)
	local char = api.New("Model", "Kid123", api.Workspace)
	local hum, car = api.New("Humanoid", "Humanoid", char), api.New("Model", "Car", api.Workspace)
	local seat = api.New("VehicleSeat", "Seat", car)
	for k, v in { VehicleId = "cart", OwnerUserId = api.Player.UserId, CrateTrunkCount = 2, CrateTrunkMax = 4 } do
		car:SetAttribute(k, v)
	end
	seat.AssemblyLinearVelocity = api.Roblox.Vector3.new(60, 0, 0)
	hum.SeatPart, hum.Health = seat, 100
	api.Player.Character = char
end }
-- cars with other buttons: no ability / no drift either / longest captions / everything running with a full trunk
local function carWith(attrs)
	return { Profile = "mid", Scripts = { "DomainClash", "Speedometer" }, Run = function(api)
		M.Scenarios.controls_car.Run(api)
		for k, v in attrs(api.Now) do
			api.Workspace:FindFirstChild("Car"):SetAttribute(k, v)
		end
	end }
end
M.Scenarios.car_plain = carWith(function() return { VehicleId = "hatchback" } end)
M.Scenarios.car_scooter = carWith(function() return { VehicleId = "scooter" } end)
M.Scenarios.car_takeoff = carWith(function(now) return { VehicleId = "jet", Radio = "tinfoil", AbilityReadyAt = now + 9 } end)
M.Scenarios.car_nitro = carWith(function(now)
	return { VehicleId = "rocket", Radio = "tinfoil", AbilityEndAt = now + 60, Drifting = true, NitroActive = true, CrateTrunkCount = 4 }
end)
-- notifications: a pile of toasts, a banner and a robbery at once / the same in a crate scene (nothing may show) / over a panel
local function noisy(api)
	robloxControls(api, 6)
	api.Player:SetAttribute("AuraFarming", true)
	api.Player:SetAttribute("AuraFarmMult", 1.6)
	for _, t in { "🏆 Achievement unlocked: First Unboxing! (Open your first crate)", "⭐ LEVEL 2! $840 waiting in Missions", "✅ Well done! $75 is waiting in Missions", "📦 Silver Crate delivered!" } do
		api.Remotes.Notify.OnClientEvent:Fire(t, api.ctx.Theme.Colors.Yellow, 5)
	end
end
M.Scenarios.notices = { Profile = "mid", Scripts = { "AuraFarm" }, Run = function(api)
	noisy(api)
	api.Task.wait(0.3)
end }
M.Scenarios.notices_all = { Profile = "mid", Scripts = { "AuraFarm" }, Run = function(api)
	noisy(api)
	api.Remotes.Announce.OnClientEvent:Fire("Kid123 opened a SECRET: Ohio Overlord!", api.ctx.Theme.Colors.Yellow)
	api.Remotes.StealAlert.OnClientEvent:Fire("xX_Thief_Xx", "Gym Bro Brody", 2)
	api.Task.wait(0.3)
end }
M.Scenarios.notices_panel = { Profile = "mid", Run = function(api)
	robloxControls(api, 6)
	api.ctx.OpenPanel("Crates")
	api.ctx.Toast("Not enough cash! You need $1.2K more.", api.ctx.Theme.Colors.Red)
	api.Task.wait(0.3)
end }
local function crateScene(api)
	local light, Color3 = api.Workspace.Parent:GetService("Lighting"), api.Roblox.Color3
	light.GetSunDirection = function() return api.Roblox.Vector3.new(0, 1, 0) end
	for k, v in { Ambient = Color3.new(), OutdoorAmbient = Color3.new(), Brightness = 2, ClockTime = 14, GeographicLatitude = 0, ExposureCompensation = 0, EnvironmentDiffuseScale = 0, EnvironmentSpecularScale = 0 } do
		light[k] = v
	end
	api.Remotes.CrateOpened.OnClientEvent:Fire("basic", { Id = "gym_bro_brody", Rarity = "Common", CrateId = "basic", Upgrades = {}, Source = "shop" })
	api.Task.wait(0.5)
	noisy(api)
	api.Remotes.Announce.OnClientEvent:Fire("Kid123 opened a SECRET: Ohio Overlord!", api.ctx.Theme.Colors.Yellow)
	api.Remotes.StealAlert.OnClientEvent:Fire("xX_Thief_Xx", "Gym Bro Brody", 2)
end
M.Scenarios.notices_scene = { Profile = "mid", Scripts = { "AuraFarm" }, Run = function(api)
	crateScene(api)
	api.Task.wait(2)
end }
-- the whole crate scene: nothing over it, everything after it
M.Scenarios.notices_check = { Profile = "mid", Scripts = { "AuraFarm" }, Run = function(api)
	local hotbar = true
	local starter = api.Workspace.Parent:GetService("StarterGui")
	starter.GetCoreGuiEnabled = function() return hotbar end
	starter.SetCoreGuiEnabled = function(_, _, on) hotbar = on end
	local gui, seen = api.ctx.Gui, {}
	local function toasts(): number
		local n = 0
		for _, f in gui:GetDescendants() do
			if f.Name == "Toast" then
				n += 1
				seen[f:FindFirstChildWhichIsA("TextLabel").Text] = true
			end
		end
		return n
	end
	local banner, alert = gui:FindFirstChild("Announcements", true), gui:FindFirstChild("StealAlert", true)
	local pill = api.Player.PlayerGui:FindFirstChild("AuraFarm").Pill
	crateScene(api)
	local overlay = api.Player.PlayerGui:FindFirstChild("CrateSceneOverlay", true)
	local t = 0
	while api.ctx.IsOpeningCrate() and t < 60 do
		assert(toasts() == 0 and not banner.Visible and not alert.Visible, "a notification over the crate")
		assert(t < 0.5 or t > 5 or not gui.Enabled, "HUD over the crate") -- it comes back behind the last black fade
		assert(t < 0.5 or not hotbar and not pill.Visible, `over the crate at {t} s: hotbar {hotbar}, pill {pill.Visible}`)
		overlay.TapCatcher.Activated:Fire()
		api.Task.wait(0.25)
		t += 0.25
	end
	assert(t < 60, "the scene never ended")
	assert(gui.Enabled and not overlay.Visible, "the HUD is not back")
	local sawBanner, sawAlert = false, false
	for _ = 1, 250 do
		assert(toasts() <= 4, "toasts pile up") -- 3 + one fading out
		sawBanner, sawAlert = sawBanner or banner.Visible, sawAlert or alert.Visible
		api.Task.wait(0.1)
	end
	local count = 0
	for _ in seen do
		count += 1
	end
	assert(count == 4 and sawBanner and sawAlert, `after the scene: {count} toasts, banner {sawBanner}, alert {sawAlert}`)
	assert(hotbar and pill.Visible and toasts() == 0, "hotbar and pill are back, toasts are gone")
	print("notices_check OK")
end }
M.Scenarios.notices_check.Wait = 80

-- the car radio: station and what the DJ says
M.Scenarios.radio = { Profile = "mid", Scripts = { "DomainClash", "Speedometer" }, Run = function(api)
	M.Scenarios.controls_car.Run(api)
	api.Workspace:FindFirstChild("Car"):SetAttribute("Radio", "granny")
	local group = api.ctx.Theme.SoundGroup("Music")
	group:SetAttribute("OnAir", "granny")
end, Wait = 4 }
M.Scenarios.settings_controls = { Profile = "mid", Run = function(api)
	api.ctx.OpenPanel("Settings")
	api.ctx.Panels.Settings.Content.ScrollingFrame.CanvasPosition = api.Roblox.Vector2.new(0, 520)
end }

-- the ads on the screen of somebody who stepped on a Clickbait Trap
M.Scenarios.clickbait_ads = { Profile = "mid", Run = function(api)
	api.Remotes.WeaponFx.OnClientEvent:Fire("clickbait_trap", "Ads", 0, { Count = 4, Seconds = 60 })
end }

-- influencer concerts (UI/Concert): the panel with a band picked, at the stage during a show, JOIN button elsewhere
local function concertState(api, phase: string, here: boolean)
	local st = api.New("Configuration", "ConcertState")
	local now = api.Now
	for k, v in { Phase = phase, StartAt = now - 3, EndsAt = now + 42, ReadyAt = 0, BandName = "Mr Feast & the Raccoons", Seed = 5, Hype = 0.62, Roses = 9, Tomatoes = 4, OwnerId = 2, OwnerName = "Zoe" } do
		st:SetAttribute(k, v)
	end
	st.Parent = api.Shared.Parent
	api.Player:SetAttribute("AtConcert", if here then true else nil)
	api.Task.wait(0.5)
end
M.Scenarios.concert = { Profile = "mid", Run = function(api)
	concertState(api, "Idle", false)
	api.ctx.OpenPanel("Concert")
	local content = api.ctx.Panels.Concert.Content
	for i, card in content.People.ScrollingFrame.Grid:GetChildren() do
		if card:IsA("TextButton") and i % 3 == 0 and i < 12 then
			card.Activated:Fire()
		end
	end
end }
M.Scenarios.concert_show = { Profile = "mid", Run = function(api)
	concertState(api, "Show", true)
	robloxControls(api, 6)
	api.ctx.Toast("🎯 Mission done: Open 5 crates")
end }
M.Scenarios.concert_join = { Profile = "mid", Run = function(api)
	concertState(api, "Show", false)
end }
-- roast battles (UI/Roast): the panel, three lines to choose from, cheering, somebody waits for a rival, the end
local function roastState(api, phase: string, mine: boolean, attrs: { [string]: any }?)
	local st = api.New("Configuration", "RoastState")
	local now = api.Now
	for k, v in { Phase = phase, StartAt = now - 4, EndsAt = now + 7, ReadyAt = 0, Seed = 5, Round = 3, Wish = "dancing", A = "mrfeast|Gold|1|", B = "npc:sarge", AName = "Zoe", BName = "Grill Sergeant", AId = if mine then api.Player.UserId else 99, BId = 0, AScore = 6, BScore = 5, AHint = "wifi,jokes", BHint = "singing,dancing" } do
		st:SetAttribute(k, v)
	end
	for k, v in attrs or {} do
		st:SetAttribute(k, v)
	end
	st.Parent = api.Shared.Parent
	api.Player:SetAttribute("AtRoast", if phase ~= "Wait" then true else nil)
	api.Task.wait(0.5)
end
M.Scenarios.roast = { Profile = "mid", Run = function(api)
	roastState(api, "Idle", false)
	api.ctx.OpenPanel("Roast")
end }
M.Scenarios.roast_pick = { Profile = "mid", Run = function(api)
	api.Player:SetAttribute("InRoast", "A")
	api.Player:SetAttribute("RoastHand", "8,12,37")
	roastState(api, "Pick", true)
	robloxControls(api, 6)
	api.ctx.Toast("🎯 Mission done: Open 5 crates")
end }
M.Scenarios.roast_cheer = { Profile = "mid", Run = function(api)
	roastState(api, "Pick", false)
	robloxControls(api, 6)
end }
M.Scenarios.roast_wait = { Profile = "mid", Run = function(api)
	roastState(api, "Wait", false)
end }
M.Scenarios.roast_end = { Profile = "mid", Run = function(api)
	roastState(api, "End", true, { Winner = "A", BSore = "singing" })
end }
-- the Menu window: first minute, first levels, everything seen, search
local function menu(profile: string, edit: ((any, any) -> ())?, search: string?)
	return { Profile = profile, Snapshot = edit, Run = function(api)
		api.ctx.OpenPanel("Menu")
		if search then
			api.ctx.Panels.Menu.Frame.Header.Search.Text = search
		end
	end }
end
local function seenAll(s, api)
	s.Settings.Menu = {}
	for _, e in api.Require(api.Shared.MenuList).List do
		s.Settings.Menu[e.Id] = 2
	end
end
M.Scenarios.menu_new = menu("new")
M.Scenarios.menu_level3 = menu("mid", function(s)
	s.Level = 3
end)
M.Scenarios.menu_level5 = menu("mid", function(s) -- the most tiles together with the line under them
	s.Level = 5
end)
M.Scenarios.menu_all = menu("rich", seenAll)
M.Scenarios.menu_search = menu("mid", seenAll, "ha")
M.Scenarios.menu_search_none = menu("mid", seenAll, "zebra")
M.Scenarios.hud_seen = { Profile = "mid", Snapshot = seenAll }
-- opening a feature in any way takes its NEW tag away and is remembered
M.Scenarios.menu_check = { Profile = "mid", Run = function(api)
	local ctx, sent = api.ctx, {}
	local fire = ctx.Fire
	ctx.Fire = function(name, ...)
		sent[name] = ...
		fire(name, ...)
	end
	ctx.OpenPanel("Menu")
	local List = api.Require(api.Shared.MenuList)
	local ids = {}
	for id in List.Fresh({ Learning = false, Level = 12, Rebirths = 0, Memory = {} }) do
		table.insert(ids, id)
	end
	local one, two = ids[1], ids[2]
	local stats, invite = ctx.MenuButtons.Stats, ctx.MenuButtons[one]
	assert(invite.NewTag.Visible and not stats.NewTag.Visible, "first three get the tag")
	invite.Activated:Fire()
	assert(ctx.Panels[one].IsOpen and not ctx.Panels.Menu.IsOpen, "a tile opens its panel instead of the menu")
	ctx.OpenPanel("Menu")
	assert(not invite.NewTag.Visible, "opened = not new")
	ctx.TogglePanel(two)
	ctx.OpenPanel("Menu")
	assert(not ctx.MenuButtons[two].NewTag.Visible, "a key counts too")
	ctx.Panels.Menu.Frame.Header.Search.Text = "car"
	assert(not ctx.Panels.Menu.Content.Groups.Visible and ctx.Panels.Menu.Content.Results.Garage.Visible, "search")
	print("menu_check: OK")
end }
return M
