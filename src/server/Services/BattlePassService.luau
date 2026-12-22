-- BattlePassService: Battle Pass (dane i zasady: Shared/BattlePass, panel: UI/BattlePass).
--   * Clout: misje (MissionService woła MissionClaimed), wyzwania sezonu, granie, poziomy za Robuxy.
--   * Nagrody odbiera się ręcznie. Pojedyncza skrzynka otwiera się od razu; CLAIM ALL odsyła skrzynki do bazy,
--     a te, które się nie zmieszczą, dalej czekają w passie.
--   * Zmiana sezonu: nieodebrane nagrody trafiają do Old i dalej można je odebrać.
--   * Kosmetyki: smuga i napis nad głową powstają tutaj, kolor aury to atrybut gracza "AuraSkin" (TitleAuras.client).
--
-- Zapis: data.BattlePass = { Season = key, Points, Premium, Free = {[lvl]=true}, Paid = {[lvl]=true}, Bonus = ile
--          dodatkowych skrzynek odebrano, Last = {[stat]=n}, Tasks = {[id]={T=cel,P=postęp,D=zrobione}},
--          Day, DayPlays, PlayMin, Old = {Reward} }
--        data.Cosmetics = { Owned = {[id]=true}, Trail = id?, Title = id?, Aura = id? }
-- Remote: BattlePassAction (klient), BattlePassEvent (serwer), patrz Shared/Remotes.
-- API (kropka i dwukropek):
--   AddPoints(player, n, reason) -> boolean      MissionClaimed(player, kind)
--   GrantPremium(player) -> boolean              GrantLevels(player, n) -> boolean
--   BuyRefusal(player, productKind, levels?) -> string?   (nil = można sprzedać)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local BattlePass = require(ReplicatedStorage.Shared.BattlePass)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local BattlePassService = {}

local TICK = 2
local DAY = 86400
local ACTION_GAP = 0.2 -- s między akcjami jednego gracza
local GOLD = Color3.fromRGB(255, 214, 40)
local GREEN = Color3.fromRGB(80, 235, 120)
local RED = Color3.fromRGB(255, 90, 90)

local busy: { [Player]: boolean } = {}
local lastAction: { [Player]: number } = {}

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function call(svcName: string, fnName: string, ...: any): (boolean, any)
	local s = Registry[svcName]
	if type(s) ~= "table" or type(s[fnName]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(s[fnName], ...)
	if not ok then
		warn(string.format("[BattlePassService] %s.%s failed: %s", svcName, fnName, tostring(res)))
	end
	return ok, res
end

local function getData(player: Player): any
	local ok, data = call("DataService", "Get", player)
	return if ok then data else nil
end

local function push(player: Player)
	call("DataService", "QueuePush", player)
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	if player.Parent == Players then
		Remotes.Event("Notify"):FireClient(player, text, color, duration)
	end
end

local function count(v: any): number
	return if type(v) == "number" and v == v and v >= 0 and v < math.huge then v else 0
end

local function income(player: Player): number
	local _, v = call("InfluencerService", "GetIncomePerSecond", player)
	return count(v)
end

local function newState(seasonKey: string?, old: { any }): any
	return { Season = seasonKey, Points = 0, Premium = false, Free = {}, Paid = {}, Bonus = 0, Last = {}, Tasks = {}, Day = 0, DayPlays = 0, PlayMin = 0, Old = old }
end

-- Stan passa: naprawia zapis i przełącza sezon.
local function state(data: any): any
	local st = data.BattlePass
	local current = BattlePass.Current(os.time())
	if type(st) ~= "table" then
		st = newState(current and current.Key, {})
		data.BattlePass = st
	end
	for _, field in { "Free", "Paid", "Last", "Tasks", "Old" } do
		if type(st[field]) ~= "table" then
			st[field] = {}
		end
	end
	for _, field in { "Points", "Bonus", "Day", "DayPlays", "PlayMin" } do
		st[field] = math.floor(count(st[field]))
	end
	st.Premium = st.Premium == true
	if current and st.Season ~= current.Key then
		local old = st.Old
		for _, c in BattlePass.Claimable(st) do
			table.insert(old, table.clone(c.Reward))
		end
		for _ = 1, BattlePass.BonusReady(st) do
			table.insert(old, table.clone(if st.Premium then BattlePass.BonusPaid else BattlePass.BonusFree))
		end
		st = newState(current.Key, old)
		data.BattlePass = st
	end
	return st
end

local function cosmetics(data: any): any
	local c = data.Cosmetics
	if type(c) ~= "table" then
		c = {}
		data.Cosmetics = c
	end
	if type(c.Owned) ~= "table" then
		c.Owned = {}
	end
	return c
end

----------------------------------------------------------------------
-- Kosmetyki
----------------------------------------------------------------------
local function equipped(data: any, slot: string): any
	local c = cosmetics(data)
	local def = BattlePass.Cosmetics[c[slot]]
	return if def and def.Slot == slot and c.Owned[def.Id] == true then def else nil
end

local function applyTrail(char: Model, def: any)
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	for _, name in { "PassTrail", "PassTrailTop", "PassTrailBottom", "PassTrailSparks" } do
		local old = root:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	if not def then
		return
	end
	local top = Instance.new("Attachment")
	top.Name = "PassTrailTop"
	top.Position = Vector3.new(0, 0.9, 0.5)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Name = "PassTrailBottom"
	bottom.Position = Vector3.new(0, -1.9, 0.5)
	bottom.Parent = root
	local colors = BattlePass.Gradient(def)
	local trail = Instance.new("Trail")
	trail.Name = "PassTrail"
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = colors
	trail.Transparency = NumberSequence.new(0.25, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Lifetime = 0.7
	trail.MinLength = 0.1
	trail.LightEmission = 0.6
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Parent = root
	if def.Particles then
		local p = Instance.new("ParticleEmitter")
		p.Name = "PassTrailSparks"
		p.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		p.Color = colors
		p.Size = NumberSequence.new(0.45, 0)
		p.Transparency = NumberSequence.new(0.1, 1)
		p.Lifetime = NumberRange.new(0.5, 0.9)
		p.Rate = 12
		p.Speed = NumberRange.new(0.5, 1.5)
		p.SpreadAngle = Vector2.new(180, 180)
		p.LightEmission = 0.8
		p.Parent = root
	end
end

local function applyTitle(char: Model, def: any)
	local head = char:FindFirstChild("Head")
	if not head then
		return
	end
	local old = head:FindFirstChild("PassTitleTag")
	if old then
		old:Destroy()
	end
	if not def then
		return
	end
	-- sits right above LevelTag (LevelService)
	local bb = Instance.new("BillboardGui")
	bb.Name = "PassTitleTag"
	bb.Size = UDim2.fromOffset(200, 24)
	bb.StudsOffset = Vector3.new(0, 3.1, 0)
	bb.MaxDistance = 90
	bb.LightInfluence = 0
	bb.Adornee = head
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.LuckiestGuy
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = "★ " .. def.Name .. " ★"
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(22, 18, 38)
	stroke.Parent = label
	local gradient = Instance.new("UIGradient")
	gradient.Color = BattlePass.Gradient(def)
	gradient.Rotation = 90
	gradient.Parent = label
	label.Parent = bb
	bb.Parent = head
end

local function applyCosmetics(player: Player)
	local data = getData(player)
	if not data then
		return
	end
	local aura = equipped(data, "Aura")
	player:SetAttribute("AuraSkin", if aura then aura.Id else nil)
	local char = player.Character
	if char then
		applyTrail(char, equipped(data, "Trail"))
		applyTitle(char, equipped(data, "Title"))
	end
end

local function equip(player: Player, slot: any, id: any)
	if type(slot) ~= "string" or not table.find(BattlePass.Slots, slot) then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	local c = cosmetics(data)
	if id == nil then
		c[slot] = nil
	else
		local def = type(id) == "string" and BattlePass.Cosmetics[id]
		if not def or def.Slot ~= slot or c.Owned[id] ~= true then
			return
		end
		c[slot] = id
	end
	applyCosmetics(player)
	push(player)
end

----------------------------------------------------------------------
-- Clout
----------------------------------------------------------------------
local function addPoints(player: Player, n: any, reason: any): boolean
	local data = getData(player)
	if not data or type(n) ~= "number" or n ~= n or n <= 0 or n == math.huge then
		return false
	end
	local st = state(data)
	local current = BattlePass.Current(os.time())
	if not current then
		return false
	end
	local before = BattlePass.Progress(st.Points)
	st.Points += math.floor(n)
	local after = BattlePass.Progress(st.Points)
	Remotes.Event("BattlePassEvent"):FireClient(player, {
		Points = math.floor(n),
		Reason = tostring(reason or ""),
		Level = after,
		Before = before,
	})
	push(player)
	return true
end

local function missionClaimed(player: Player, kind: any)
	local n = type(kind) == "string" and BattlePass.MissionPoints[kind]
	if n then
		addPoints(player, n, "Mission")
	end
end

----------------------------------------------------------------------
-- Nagrody
----------------------------------------------------------------------
-- Daje jedną nagrodę. toBase = skrzynki lecą do bazy zamiast się otwierać. Zwraca false, gdy nic nie dano.
local function grant(player: Player, data: any, r: any, toBase: boolean): boolean
	if r.Kind == "Cash" then
		local ok = call("DataService", "AddCash", player, BattlePass.CashAmount(r, income(player)))
		return ok
	elseif r.Kind == "Crate" then
		local n = math.max(1, math.floor(tonumber(r.Count) or 1))
		if toBase then
			local _, free = call("CrateService", "FreeBaseSpace", player)
			if count(free) < n then
				return false
			end
			local items = {}
			for i = 1, n do
				items[i] = { CrateId = r.CrateId }
			end
			local ok, delivered = call("CrateService", "DeliverToBase", player, items)
			return ok and count(delivered) > 0
		end
		local opened = 0
		for _ = 1, n do
			local ok, record = call("CrateService", "OpenCrate", player, r.CrateId, true)
			if ok and record then
				opened += 1
			end
		end
		return opened > 0
	elseif r.Kind == "Luck" then
		return (call("LuckService", "AddPotion", player, r.Seconds or 300))
	elseif r.Kind == "Cosmetic" then
		local def = BattlePass.Cosmetics[r.Id]
		if not def then
			return false
		end
		local c = cosmetics(data)
		c.Owned[def.Id] = true
		c[def.Slot] = def.Id -- od razu założone, żeby było widać nagrodę
		applyCosmetics(player)
		return true
	elseif r.Kind == "Influencer" then
		local ok, record = call("InfluencerService", "AddInfluencer", player, r.Id, "Normal")
		if not (ok and record) then
			return false
		end
		local inf = Config.Influencers[r.Id]
		Remotes.Event("Announce"):FireAllClients(string.format("🏆 %s unlocked the LIMITED %s!", player.DisplayName, inf.Name), GOLD)
		task.spawn(call, "DataService", "SaveNow", player)
		return true
	end
	return false
end

-- Oznacza przed wydaniem, cofa, gdy wydanie się nie udało.
local function claimLevel(player: Player, data: any, st: any, track: string, level: number, reward: any, toBase: boolean): boolean
	local key = tostring(level)
	st[track][key] = true
	if grant(player, data, reward, toBase) then
		return true
	end
	st[track][key] = nil
	return false
end

local function claimOne(player: Player, data: any, st: any, track: any, level: any)
	if type(level) ~= "number" then
		return
	end
	for _, c in BattlePass.Claimable(st) do
		if c.Track == track and c.Level == level then
			if claimLevel(player, data, st, c.Track, c.Level, c.Reward, false) then
				if c.Reward.Kind ~= "Crate" then
					notify(player, "🎁 " .. BattlePass.RewardText(c.Reward, income(player)) .. "!", GREEN, 4)
				end
			else
				notify(player, "That reward didn't work, try again!", RED)
			end
			return
		end
	end
end

local function claimAll(player: Player, data: any, st: any)
	local got, waiting, crates = 0, 0, 0
	local function done(ok: boolean, r: any)
		if ok then
			got += 1
			crates += if r.Kind == "Crate" then (r.Count or 1) else 0
		else
			waiting += 1
		end
	end
	for i = #st.Old, 1, -1 do
		local r = table.remove(st.Old, i)
		local ok = grant(player, data, r, true)
		if not ok then
			table.insert(st.Old, i, r)
		end
		done(ok, r)
	end
	for _, c in BattlePass.Claimable(st) do
		done(claimLevel(player, data, st, c.Track, c.Level, c.Reward, true), c.Reward)
	end
	local bonus = if st.Premium then BattlePass.BonusPaid else BattlePass.BonusFree
	for _ = 1, BattlePass.BonusReady(st) do
		st.Bonus += 1
		local ok = grant(player, data, bonus, true)
		if not ok then
			st.Bonus -= 1
		end
		done(ok, bonus)
	end
	if got > 0 then
		notify(player, string.format("🎁 %d rewards claimed!%s", got, if crates > 0 then ` 📦 {crates} crates are waiting in your base` else ""), GREEN, 6)
	end
	if waiting > 0 then
		notify(player, string.format("📦 Your base is full! Open some crates, %d rewards are still waiting in the pass.", waiting), GOLD, 6)
	end
end

local function onAction(player: Player, action: any, arg: any, arg2: any)
	local now = os.clock()
	if busy[player] or now - (lastAction[player] or -1) < ACTION_GAP then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	lastAction[player] = now
	busy[player] = true
	local ok, err = pcall(function()
		local st = state(data)
		if action == "Claim" then
			claimOne(player, data, st, arg, arg2)
		elseif action == "ClaimAll" then
			claimAll(player, data, st)
		elseif action == "ClaimBonus" then
			if BattlePass.BonusReady(st) > 0 then
				st.Bonus += 1
				if not grant(player, data, if st.Premium then BattlePass.BonusPaid else BattlePass.BonusFree, false) then
					st.Bonus -= 1
				end
			end
		elseif action == "ClaimOld" then
			local r = table.remove(st.Old, 1)
			if r and not grant(player, data, r, false) then
				table.insert(st.Old, 1, r)
			end
		elseif action == "Equip" then
			equip(player, arg, arg2)
		end
	end)
	busy[player] = nil
	if not ok then
		warn("[BattlePassService] " .. tostring(action) .. ": " .. tostring(err))
	end
	push(player)
end

----------------------------------------------------------------------
-- Zakupy (MonetizationService)
----------------------------------------------------------------------
local function buyRefusal(player: Player, kind: any, levels: any): string?
	local data = getData(player)
	if not data then
		return "Your data is still loading!"
	end
	if not BattlePass.Current(os.time()) then
		return "The next season starts soon!"
	end
	local st = state(data)
	if kind == "BattlePass" then
		return if st.Premium then "You already have Premium this season!" else nil
	end
	local left = BattlePass.MaxLevel - (BattlePass.Progress(st.Points))
	if left < (tonumber(levels) or 1) then
		return if left <= 0 then "You already reached the last level!" else string.format("Only %d levels left!", left)
	end
	return nil
end

local function grantLevels(player: Player, n: any): boolean
	return addPoints(player, (tonumber(n) or 1) * BattlePass.PointsPerLevel, "Levels")
end

local function grantPremium(player: Player): boolean
	local data = getData(player)
	if not data then
		return false
	end
	local st = state(data)
	-- a receipt can arrive just after the season ended: the pass still belongs to the season that was on sale
	if not BattlePass.ByKey(st.Season) then
		return false
	end
	if st.Premium then
		return grantLevels(player, BattlePass.DuplicateLevels)
	end
	st.Premium = true
	notify(player, string.format("👑 PREMIUM unlocked! %d rewards are ready to claim!", BattlePass.ClaimCount(st)), GOLD, 7)
	push(player)
	return true
end

----------------------------------------------------------------------
-- Tick: granie i wyzwania
----------------------------------------------------------------------
local function challengeTarget(player: Player, target: any): number
	if type(target) == "table" then
		local n = math.max(target.Min or 1, income(player) * (target.Seconds or 0))
		local mag = 10 ^ math.max(0, math.floor(math.log10(n)) - 1)
		return math.floor(n / mag + 0.5) * mag
	end
	return target
end

local function tickPlayer(player: Player)
	local data = getData(player)
	if not data then
		return
	end
	local st = state(data)
	local now = os.time()
	local season = BattlePass.Current(now)
	if not season then
		return
	end
	local okStats, stats = call("MissionService", "GetStats", player)
	if not okStats or type(stats) ~= "table" then
		return
	end
	local delta = {}
	for stat, v in stats do
		local last = st.Last[stat]
		delta[stat] = if type(last) == "number" and v > last then v - last else 0
		st.Last[stat] = v
	end

	-- playing: small Clout with a daily cap
	local today = now // DAY
	if st.Day ~= today then
		st.Day, st.DayPlays = today, 0
	end
	st.PlayMin += delta.PlayMinutes or 0
	if st.PlayMin >= BattlePass.PlayMinutes then
		st.PlayMin -= BattlePass.PlayMinutes
		if st.DayPlays < BattlePass.PlayPerDay then
			st.DayPlays += 1
			addPoints(player, if st.DayPlays == 1 then BattlePass.FirstPlayPoints else BattlePass.PlayPoints, if st.DayPlays == 1 then "First play today" else "Playing")
		end
	end

	-- season challenges
	local changed = false
	for week = 1, BattlePass.OpenWeeks(season, now) do
		for _, def in season.Weeks[week] do
			local task_ = st.Tasks[def.Id]
			if type(task_) ~= "table" then
				task_ = { T = challengeTarget(player, def.Target), P = 0 }
				st.Tasks[def.Id] = task_
				changed = true
				continue -- counts from the next tick on
			end
			local d = delta[def.Stat] or 0
			if task_.D or d <= 0 then
				continue
			end
			task_.P = math.min(task_.T, count(task_.P) + d)
			if task_.P >= task_.T then
				task_.D = true
				notify(player, "🎯 Challenge done: " .. string.format(def.Text, Config.FormatNumber(task_.T)) .. "!", GREEN, 6)
				addPoints(player, BattlePass.ChallengePoints, "Challenge")
			end
		end
	end
	if changed then
		push(player)
	end
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
for name, impl in {
	AddPoints = addPoints,
	MissionClaimed = missionClaimed,
	GrantPremium = grantPremium,
	GrantLevels = grantLevels,
	BuyRefusal = buyRefusal,
} :: { [string]: any } do
	BattlePassService[name] = function(first: any, ...: any)
		if first == BattlePassService then
			return impl(...)
		end
		return impl(first, ...)
	end
end

function BattlePassService:Init()
	Remotes.Event("BattlePassAction").OnServerEvent:Connect(onAction)
	local function hook(player: Player)
		player.CharacterAdded:Connect(function(char)
			char:WaitForChild("Head", 10)
			char:WaitForChild("HumanoidRootPart", 10)
			applyCosmetics(player)
		end)
	end
	for _, p in Players:GetPlayers() do
		hook(p)
	end
	Players.PlayerAdded:Connect(hook)
	Registry.DataService.Loaded:Connect(function(player: Player, data: any)
		state(data)
		applyCosmetics(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		lastAction[player] = nil
	end)
end

function BattlePassService:Start()
	while true do
		task.wait(TICK)
		for _, p in Players:GetPlayers() do
			local ok, err = pcall(tickPlayer, p)
			if not ok then
				warn("[BattlePassService] " .. tostring(err))
			end
		end
	end
end

return BattlePassService
