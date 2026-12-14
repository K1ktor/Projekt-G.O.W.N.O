-- Crate opening: CS:GO-style horizontal reel, lands on index 25, rarity flash, result card.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local CrateOpening = {}

local WIN_INDEX = 25
local ITEM_W = 140
local ITEM_H = 170
local GAP = 8
local STEP = ITEM_W + GAP
local WINDOW_W = 900
local SPIN_TIME = 5.6

local ctx: any
local overlay: Frame
local stage: Frame
local titleLabel: TextLabel
local reelWindow: Frame
local strip: Frame
local skipBtn: TextButton
local resultHolder: Frame
local popLayer: Frame

local queue: { { crateId: string, result: any, reelIds: { string }? } } = {}
local busy = false
local skipRequested = false

function CrateOpening.IsBusy(): boolean
	return busy
end

----------------------------------------------------------------------
-- Fallback reel generation (if server did not send reelIds)
----------------------------------------------------------------------
local function randomIdForCrate(crate: any): string
	local total = 0
	for _, w in crate.Odds do
		total += w
	end
	local r = math.random() * total
	local rarity = "Common"
	for _, name in Config.RarityList do
		local w = crate.Odds[name]
		if w then
			r -= w
			if r <= 0 then
				rarity = name
				break
			end
		end
	end
	local pool = {}
	for _, inf in Config.InfluencerList do
		if inf.Rarity == rarity then
			table.insert(pool, inf.Id)
		end
	end
	if #pool == 0 then
		return Config.InfluencerList[1].Id
	end
	return pool[math.random(1, #pool)]
end

----------------------------------------------------------------------
-- Reel item
----------------------------------------------------------------------
local function makeItem(parent: Instance, id: string, index: number): Frame
	local inf = Config.Influencers[id]
	local rarity = inf and inf.Rarity or "Common"
	local rc = Theme.RarityBg(rarity)
	local item = Theme.new("Frame", {
		Name = "Item" .. index,
		BackgroundColor3 = Theme.Colors.Card,
		Position = UDim2.fromOffset((index - 1) * STEP, 0),
		Size = UDim2.fromOffset(ITEM_W, ITEM_H),
		Parent = parent,
	})
	Theme.Corner(item, 12)
	Theme.Stroke(item, rc, 3)
	Theme.new("UIGradient", {
		Color = ColorSequence.new(Theme.Colors.Card, Theme.Darken(rc, 0.35)),
		Rotation = 90,
		Parent = item,
	})
	Theme.Avatar(item, id, UDim2.fromOffset(72, 84)).Position = UDim2.new(0.5, -36, 0, 12)
	Theme.Label({
		Text = inf and inf.Name or id,
		TextSize = 16,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(4, 98),
		Size = UDim2.new(1, -8, 0, 38),
		Parent = item,
	})
	local bar = Theme.new("Frame", {
		BackgroundColor3 = rc,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = item,
	})
	Theme.Corner(bar, 10)
	Theme.Label({
		Text = string.upper(rarity),
		TextSize = 14,
		Font = Theme.FontBold,
		TextColor3 = if rarity == "Secret" then Color3.new(1, 1, 1) else Theme.Colors.White,
		TextStrokeTransparency = 0.2,
		Size = UDim2.fromScale(1, 1),
		Parent = bar,
	})
	return item
end

----------------------------------------------------------------------
-- Real odds ("1 in 1,234,567") from Config, mirroring CrateService's roll:
-- rarity weight (x Luck pass for Epic+) -> uniform pick in the rarity (tagged pool if the crate
-- has tags) -> mutation weight (x crate.MutationBoost for non-Normal).
----------------------------------------------------------------------
local function hasTag(inf: any, tags: { string }): boolean
	for _, t in tags do
		if inf.Tags and table.find(inf.Tags, t) then
			return true
		end
	end
	return false
end

function CrateOpening.Chance(crate: any, influencerId: string, mutation: string?): number
	local inf = Config.Influencers[influencerId]
	if not inf or not crate or type(crate.Odds) ~= "table" then
		return 0
	end
	local s = ctx and ctx.Snapshot
	local luck = s and s.Passes and s.Passes.Luck
	local total, mine = 0, 0
	for rarityName, w in crate.Odds do
		local r = Config.Rarities[rarityName]
		if r then
			local weight = w * (if luck and r.Order >= 4 then (Config.LuckPassMult or 1) else 1)
			total += weight
			if rarityName == inf.Rarity then
				mine = weight
			end
		end
	end
	if total <= 0 or mine <= 0 then
		return 0
	end
	local pool, tagged = 0, 0
	for _, other in Config.InfluencerList do
		if other.Rarity == inf.Rarity then
			pool += 1
			if crate.Tags and #crate.Tags > 0 and hasTag(other, crate.Tags) then
				tagged += 1
			end
		end
	end
	local pickChance
	if tagged > 0 then
		pickChance = if hasTag(inf, crate.Tags) then 1 / tagged else 0
	else
		pickChance = 1 / math.max(pool, 1)
	end
	local mutTotal, mutMine = 0, 0
	for _, m in Config.Mutations do
		local w = m.Weight * (if m.Name ~= "Normal" then (crate.MutationBoost or 1) else 1)
		mutTotal += w
		if m.Name == (mutation or "Normal") then
			mutMine = w
		end
	end
	local mutChance = if mutTotal > 0 then mutMine / mutTotal else 1
	return (mine / total) * pickChance * mutChance
end

local function commas(n: number): string
	local str = tostring(math.floor(n + 0.5))
	local out = str:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

function CrateOpening.OddsText(chance: number): string
	if chance <= 0 then
		return ""
	end
	local n = 1 / chance
	if n < 1.5 then
		return "Very common drop"
	end
	return "1 in " .. commas(n) .. " chance!"
end

-- 0 = simple roll (cheap/free crates, low rarity), 1 = big reveal, 2 = huge, 3 = insane
local function revealTier(crate: any, rarityOrder: number, chance: number): number
	local premium = crate.RobuxProduct ~= nil or (crate.Price or 0) >= 15_000
	local tier = 0
	if rarityOrder >= 4 or premium then
		tier = 1
	end
	if rarityOrder >= 5 or (premium and rarityOrder >= 4) or (chance > 0 and chance < 1 / 1000) then
		tier = 2
	end
	if rarityOrder >= 6 or (chance > 0 and chance < 1 / 50_000) then
		tier = 3
	end
	return tier
end

local function playRevealSound(order: number, volume: number)
	-- keys from Shared.Sounds (Bindziarz)
	local key = if order >= 5 then "WinLegendary" elseif order == 4 then "WinEpic" elseif order == 3 then "WinRare" else "Ping"
	Theme.PlaySound(key, volume)
end

----------------------------------------------------------------------
-- Cinematic reveal (premium crates / rare pulls)
----------------------------------------------------------------------
local function fovPunch(amount: number, time: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local base = cam.FieldOfView
	Theme.Tween(cam, 0.12, { FieldOfView = base - amount }, Enum.EasingStyle.Quad)
	task.delay(0.14, function()
		Theme.Tween(cam, time, { FieldOfView = base }, Enum.EasingStyle.Elastic)
	end)
end

local function worldBurst(color: Color3, tier: number)
	-- purely visual explosions + sparkle burst around the local character (client-only)
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	for i = 1, tier do
		task.delay((i - 1) * 0.18, function()
			local ex = Instance.new("Explosion")
			ex.BlastPressure = 0
			ex.BlastRadius = 0
			ex.DestroyJointRadiusPercent = 0
			ex.ExplosionType = Enum.ExplosionType.NoCraters
			local off = Vector3.new(math.random(-8, 8), math.random(4, 9), math.random(-8, 8))
			ex.Position = root.Position + off
			ex.Parent = workspace
		end)
	end
	local att = Instance.new("Attachment")
	att.Parent = root
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	pe.Speed = NumberRange.new(18, 34)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Lifetime = NumberRange.new(0.8, 1.6)
	pe.Drag = 3
	pe.Rate = 0
	pe.Parent = att
	pe:Emit(40 * tier)
	task.delay(2, function()
		att:Destroy()
	end)
end

local function tintScreen(color: Color3, time: number)
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "CrateRevealTint"
	cc.TintColor = Color3.new(1, 1, 1):Lerp(color, 0.5)
	cc.Brightness = 0.25
	cc.Contrast = 0.2
	cc.Saturation = 0.3
	cc.Parent = Lighting
	Theme.Tween(cc, time, { TintColor = Color3.new(1, 1, 1), Brightness = 0, Contrast = 0, Saturation = 0 })
	task.delay(time + 0.1, function()
		cc:Destroy()
	end)
end

-- light rays + glow + flying sparks behind the popped item (pop layer coords)
local function spawnRays(center: UDim2, color: Color3, count: number, length: number): Frame
	local holder = Theme.new("Frame", {
		Name = "Rays",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = center,
		Size = UDim2.fromOffset(length * 2, length * 2),
		ZIndex = 1,
		Parent = popLayer,
	})
	for i = 1, count do
		local ray = Theme.new("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(0, 26, 1, 0),
			Rotation = (i - 1) * (180 / count),
			ZIndex = 1,
			Parent = holder,
		})
		Theme.new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.4, 0.35),
				NumberSequenceKeypoint.new(0.5, 0.15),
				NumberSequenceKeypoint.new(0.6, 0.35),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = ray,
		})
	end
	local sc = Theme.new("UIScale", { Scale = 0.1, Parent = holder })
	Theme.Tween(sc, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
	task.spawn(function()
		while holder.Parent do
			holder.Rotation += 0.6
			RunService.RenderStepped:Wait()
		end
	end)
	return holder
end

local function sparks(center: UDim2, color: Color3, count: number)
	for _ = 1, count do
		local sz = math.random(6, 14)
		local f = Theme.new("Frame", {
			BackgroundColor3 = if math.random() < 0.5 then color else Color3.new(1, 1, 1),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = center,
			Size = UDim2.fromOffset(sz, sz),
			Rotation = math.random(0, 90),
			BorderSizePixel = 0,
			ZIndex = 4,
			Parent = popLayer,
		})
		Theme.Corner(f, sz // 2)
		local a = math.random() * math.pi * 2
		local d = math.random(160, 520)
		local t = math.random(6, 12) / 10
		Theme.Tween(f, t, { Position = center + UDim2.fromOffset(math.cos(a) * d, math.sin(a) * d), BackgroundTransparency = 1, Size = UDim2.fromOffset(2, 2) }, Enum.EasingStyle.Quint)
		task.delay(t + 0.05, function()
			f:Destroy()
		end)
	end
end

local function bigBanner(rarity: string, color: Color3, oddsText: string, tier: number)
	local title = Theme.Label({
		Text = string.upper(rarity) .. "!",
		TextSize = 84 + tier * 10,
		TextColor3 = color,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(900, 100),
		ZIndex = 10,
		Parent = popLayer,
	})
	local stroke = Theme.Stroke(title, Theme.Colors.Dark, 6)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	local sc = Theme.new("UIScale", { Scale = 3, Parent = title })
	title.TextTransparency = 1
	Theme.Tween(sc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	Theme.Tween(title, 0.2, { TextTransparency = 0 })
	local odds = Theme.Label({
		Text = "🎲 " .. oddsText,
		TextSize = 40,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 330),
		Size = UDim2.fromOffset(900, 50),
		TextTransparency = 1,
		ZIndex = 10,
		Parent = popLayer,
	})
	task.delay(0.35, function()
		local osc = Theme.new("UIScale", { Scale = 0.4, Parent = odds })
		Theme.Tween(odds, 0.2, { TextTransparency = 0 })
		Theme.Tween(osc, 0.4, { Scale = 1 }, Enum.EasingStyle.Elastic)
	end)
	if tier >= 3 then
		-- rainbow cycling title for the insane pulls
		task.spawn(function()
			while title.Parent do
				title.TextColor3 = Color3.fromHSV((os.clock() * 0.6) % 1, 0.8, 1)
				RunService.RenderStepped:Wait()
			end
		end)
	end
end

----------------------------------------------------------------------
-- Result card
----------------------------------------------------------------------
local function showResult(crate: any, result: any, onDone: () -> ())
	for _, ch in resultHolder:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	local inf = Config.Influencers[result.Id]
	local rarity = inf and inf.Rarity or "Common"
	local rc = Theme.RarityBg(rarity)
	local mut = Theme.Mutation(result.Mutation)

	resultHolder.Visible = true
	local card = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Bg,
		Size = UDim2.fromScale(1, 1),
		Parent = resultHolder,
	})
	Theme.Corner(card, 24)
	Theme.Stroke(card, rc, 6)
	Theme.Gradient(card, Theme.Darken(rc, 0.3), Theme.Colors.Bg, 90)
	local pop = Theme.new("UIScale", { Scale = 0.3, Parent = card })
	Theme.Tween(pop, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)

	-- rotating rays behind avatar
	local rays = Theme.new("Frame", {
		BackgroundColor3 = rc,
		BackgroundTransparency = 0.6,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 120),
		Size = UDim2.fromOffset(170, 170),
		Parent = card,
	})
	Theme.Corner(rays, 30)
	local rays2 = rays:Clone()
	rays2.Rotation = 45
	rays2.Parent = card
	task.spawn(function()
		while rays.Parent do
			rays.Rotation += 1
			rays2.Rotation += 1
			RunService.RenderStepped:Wait()
		end
	end)

	local av = Theme.Avatar(card, result.Id, UDim2.fromOffset(120, 140), result.Mutation)
	av.AnchorPoint = Vector2.new(0.5, 0.5)
	av.Position = UDim2.new(0.5, 0, 0, 120)
	av.ZIndex = 3

	Theme.Label({
		Text = inf and inf.Name or result.Id,
		TextSize = 40,
		TextColor3 = Theme.RarityColor(rarity),
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(10, 212),
		Size = UDim2.new(1, -20, 0, 46),
		Parent = card,
	})
	local tagRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 262),
		Size = UDim2.new(1, 0, 0, 34),
		Parent = card,
	})
	Theme.List(tagRow, 10, true, Enum.HorizontalAlignment.Center)
	local function tag(text: string, color: Color3)
		local t = Theme.new("Frame", {
			BackgroundColor3 = color,
			Size = UDim2.fromOffset(150, 34),
			Parent = tagRow,
		})
		Theme.Corner(t, 10)
		Theme.Stroke(t, Theme.Colors.Dark, 3)
		Theme.Label({ Text = text, TextSize = 18, Font = Theme.FontBold, TextStrokeTransparency = 0.2, Size = UDim2.fromScale(1, 1), Parent = t })
	end
	tag(string.upper(rarity), rc)
	if mut and mut.Name ~= "Normal" then
		tag("✨ " .. string.upper(mut.Name) .. " x" .. tostring(mut.Mult), mut.Color or Theme.Colors.Yellow)
	end

	Theme.Label({
		Text = "+" .. Theme.Money(Theme.RecordIncome(result)) .. "/s",
		TextSize = 34,
		TextColor3 = Theme.Colors.Cash,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 302),
		Size = UDim2.new(1, 0, 0, 40),
		Parent = card,
	})
	Theme.Label({
		Text = inf and ('"' .. inf.Quote .. '"') or "",
		TextSize = 18,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(20, 342),
		Size = UDim2.new(1, -40, 0, 26),
		Parent = card,
	})
	local oddsText = CrateOpening.OddsText(CrateOpening.Chance(crate, result.Id, result.Mutation))
	if oddsText ~= "" then
		Theme.Label({
			Text = "🎲 " .. oddsText,
			TextSize = 20,
			TextColor3 = Theme.Colors.Yellow,
			TextStrokeTransparency = 0.2,
			Position = UDim2.fromOffset(20, 372),
			Size = UDim2.new(1, -40, 0, 26),
			Parent = card,
		})
	end

	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		Theme.Tween(pop, 0.15, { Scale = 0.6 })
		task.wait(0.15)
		card:Destroy()
		resultHolder.Visible = false
		onDone()
	end

	Theme.Button({
		Text = "AWESOME!",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0.5, -8, 1, -18),
		Size = UDim2.fromOffset(200, 58),
		TextSize = 26,
		Parent = card,
		Callback = function()
			task.spawn(finish)
		end,
	})
	local againText = if crate.RobuxProduct
		then "AGAIN R$ " .. tostring((Config.Products[crate.RobuxProduct] or {}).Price or "?")
		else "AGAIN " .. Theme.Money(crate.Price)
	Theme.Button({
		Text = againText,
		Color = if crate.RobuxProduct then Theme.Colors.Robux else Theme.Colors.Orange,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.5, 8, 1, -18),
		Size = UDim2.fromOffset(200, 58),
		TextSize = 22,
		Parent = card,
		Callback = function()
			if crate.RobuxProduct then
				ctx.Fire("PromptPurchase", "Product", crate.RobuxProduct)
			else
				local s = ctx.Snapshot
				if s and (s.Cash or 0) < crate.Price then
					ctx.Toast("Not enough cash for another " .. crate.Name .. "!", Theme.Colors.Red)
					return
				end
				ctx.Fire("BuyCrate", crate.Id)
			end
			task.spawn(finish)
		end,
	})

	-- auto advance
	task.delay(if #queue > 0 then 2.5 else 12, function()
		task.spawn(finish)
	end)
end

----------------------------------------------------------------------
-- Spin
----------------------------------------------------------------------
local function play(entry: { crateId: string, result: any, reelIds: { string }? })
	busy = true
	skipRequested = false
	local crate = Config.Crates[entry.crateId] or Config.CrateList[1]
	local result = entry.result or {}
	local ids: { string } = {}
	if entry.reelIds then
		for i, id in entry.reelIds do
			ids[i] = id
		end
	end
	for i = 1, math.max(30, WIN_INDEX + 4) do
		if not ids[i] or not Config.Influencers[ids[i]] then
			ids[i] = randomIdForCrate(crate)
		end
	end
	if result.Id and Config.Influencers[result.Id] then
		ids[WIN_INDEX] = result.Id
	else
		result.Id = ids[WIN_INDEX]
	end

	ctx.CloseAll()
	overlay.Visible = true
	overlay.BackgroundTransparency = 1
	Theme.Tween(overlay, 0.25, { BackgroundTransparency = 0.35 })
	stage.Visible = true
	titleLabel.Text = "Opening " .. crate.Name .. "..."
	titleLabel.TextColor3 = Theme.Lighten(crate.Color, 0.4)
	skipBtn.Visible = true

	strip:ClearAllChildren()
	for i, id in ids do
		makeItem(strip, id, i)
	end

	local center = WINDOW_W / 2
	local function xFor(index: number, offset: number): number
		return center - ((index - 1) * STEP + ITEM_W / 2 + offset)
	end
	local startX = xFor(3, 0)
	local endX = xFor(WIN_INDEX, (math.random() - 0.5) * (ITEM_W - 24))
	strip.Position = UDim2.fromOffset(startX, 0)

	local t0 = os.clock()
	local lastIdx = -1
	while true do
		local t = math.clamp((os.clock() - t0) / SPIN_TIME, 0, 1)
		if skipRequested then
			t = 1
		end
		local e = 1 - (1 - t) ^ 4.2
		local x = startX + (endX - startX) * e
		strip.Position = UDim2.fromOffset(x, 0)
		local idx = math.floor((center - x) / STEP)
		if idx ~= lastIdx then
			lastIdx = idx
			if not skipRequested then
				Theme.PlaySound("Tick", 0.25, 1 + (1 - t) * 0.4)
			end
		end
		if t >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
	skipBtn.Visible = false

	-- winner pops OUT of the reel: a copy on the unclipped pop layer, scaled from its center
	local winItem = strip:FindFirstChild("Item" .. WIN_INDEX) :: Frame?
	local inf = Config.Influencers[result.Id]
	local rarity = inf and inf.Rarity or "Common"
	local rc = Theme.RarityBg(rarity)
	local order = Theme.RarityOrder(rarity)
	local chance = CrateOpening.Chance(crate, result.Id, result.Mutation)
	local tier = revealTier(crate, order, chance)
	local center = UDim2.fromOffset(strip.Position.X.Offset + (WIN_INDEX - 1) * STEP + ITEM_W / 2, 70 + 15 + ITEM_H / 2)
	pcall(function()
		SoundService:SetAttribute("CrateRevealTier", tier) -- music can duck harder on big reveals
	end)

	popLayer:ClearAllChildren()
	popLayer.Visible = true
	local glow = Theme.new("Frame", {
		BackgroundColor3 = rc,
		BackgroundTransparency = 0.35,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = center,
		Size = UDim2.fromOffset(ITEM_W + 40, ITEM_H + 40),
		ZIndex = 2,
		Parent = popLayer,
	})
	Theme.Corner(glow, 26)
	local popped = makeItem(popLayer, result.Id, WIN_INDEX)
	popped.AnchorPoint = Vector2.new(0.5, 0.5)
	popped.Position = center
	popped.ZIndex = 5
	for _, d in popped:GetDescendants() do
		if d:IsA("GuiObject") then
			d.ZIndex += 5
		end
	end
	if winItem then
		winItem.Visible = false
	end
	local sc = Theme.new("UIScale", { Parent = popped })
	local gsc = Theme.new("UIScale", { Scale = 0.6, Parent = glow })
	local popScale = if tier >= 2 then 1.45 else 1.25
	Theme.Tween(sc, 0.35, { Scale = popScale }, Enum.EasingStyle.Back)
	Theme.Tween(gsc, 0.45, { Scale = popScale + 0.1 }, Enum.EasingStyle.Back)
	task.spawn(function()
		while glow.Parent do
			glow.BackgroundTransparency = 0.35 + (math.sin(os.clock() * 6) + 1) * 0.2
			RunService.RenderStepped:Wait()
		end
	end)

	if tier == 0 then
		ctx.Effects.Flash(rc, 0.55, 0.7)
		playRevealSound(order, 0.6)
		task.wait(0.9)
	else
		-- big reveal: flash, rays, sparks, explosions, banner with real odds; intensity by tier
		local oddsText = CrateOpening.OddsText(chance)
		titleLabel.Text = ""
		Theme.Tween(overlay, 0.2, { BackgroundTransparency = 0.12 })
		ctx.Effects.Flash(Color3.new(1, 1, 1), 0.95, 0.5 + tier * 0.15)
		task.delay(0.08, function()
			ctx.Effects.Flash(rc, 0.7, 0.9)
		end)
		tintScreen(rc, 1 + tier * 0.4)
		fovPunch(6 + tier * 4, 1.2)
		ctx.Effects.Shake(0.5 + tier * 0.35, 0.8 + tier * 0.6)
		spawnRays(center, rc, 6 + tier * 3, 260 + tier * 80)
		if tier >= 2 then
			spawnRays(center, Color3.new(1, 1, 1), 4 + tier, 200 + tier * 40).Rotation = 15
		end
		sparks(center, rc, 20 + tier * 15)
		worldBurst(rc, tier)
		playRevealSound(math.max(order, 3), 0.6 + tier * 0.1)
		bigBanner(rarity, rc, oddsText, tier)
		ctx.Effects.Confetti(25 + tier * 25, { rc, Theme.Colors.Yellow, Theme.Colors.White })
		if tier >= 2 then
			task.delay(0.6, function()
				sparks(center, Theme.Colors.Yellow, 15 + tier * 10)
				ctx.Effects.Confetti(20 * tier, { rc, Theme.Colors.Pink, Theme.Colors.Cyan })
			end)
		end
		if tier >= 3 then
			task.delay(1.1, function()
				ctx.Effects.Flash(rc, 0.8, 0.6)
				ctx.Effects.Shake(0.6, 2)
				sparks(center, Color3.new(1, 1, 1), 40)
			end)
		end
		task.wait(1.4 + tier * 0.5)
	end
	stage.Visible = false
	popLayer.Visible = false
	popLayer:ClearAllChildren()
	Theme.Tween(overlay, 0.2, { BackgroundTransparency = 0.35 })
	pcall(function()
		SoundService:SetAttribute("CrateRevealTier", 0)
	end)

	showResult(crate, result, function()
		if #queue > 0 then
			play(table.remove(queue, 1) :: any)
		else
			Theme.Tween(overlay, 0.2, { BackgroundTransparency = 1 })
			task.wait(0.2)
			overlay.Visible = false
			busy = false
		end
	end)
end

function CrateOpening.Play(crateId: string, result: any, reelIds: { string }?)
	local entry = { crateId = crateId, result = result, reelIds = reelIds }
	if busy then
		table.insert(queue, entry)
		return
	end
	task.spawn(play, entry)
end

----------------------------------------------------------------------
function CrateOpening.Init(c: any)
	ctx = c
	overlay = Theme.new("Frame", {
		Name = "CrateOpening",
		BackgroundColor3 = Color3.fromRGB(5, 0, 15),
		BackgroundTransparency = 0.35,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Active = true,
		ZIndex = 40,
		Parent = ctx.Gui,
	})

	stage = Theme.new("Frame", {
		Name = "Stage",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WINDOW_W, 360),
		Visible = false,
		Parent = overlay,
	})
	Theme.AutoScale(stage, WINDOW_W + 20, 370)

	titleLabel = Theme.Label({
		Text = "Opening...",
		TextSize = 44,
		TextStrokeTransparency = 0,
		Size = UDim2.new(1, 0, 0, 56),
		Parent = stage,
	})

	reelWindow = Theme.new("Frame", {
		Name = "Reel",
		BackgroundColor3 = Theme.Colors.Dark,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(0, 70),
		Size = UDim2.fromOffset(WINDOW_W, ITEM_H + 30),
		Parent = stage,
	})
	Theme.Corner(reelWindow, 18)
	Theme.Stroke(reelWindow, Theme.Colors.Yellow, 5)
	strip = Theme.new("Frame", {
		Name = "Strip",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(STEP * 32, ITEM_H),
		Parent = Theme.new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, 15),
			Size = UDim2.new(1, 0, 0, ITEM_H),
			Parent = reelWindow,
		}),
	})
	-- edge fades
	for i, x in { 0, 1 } do
		local fade = Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.Dark,
			AnchorPoint = Vector2.new(x, 0),
			Position = UDim2.fromScale(x, 0),
			Size = UDim2.new(0, 140, 1, 0),
			BorderSizePixel = 0,
			ZIndex = 6,
			Parent = reelWindow,
		})
		Theme.new("UIGradient", {
			Transparency = NumberSequence.new(if i == 1 then 0 else 1, if i == 1 then 1 else 0),
			Parent = fade,
		})
	end
	-- center marker
	local marker = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Yellow,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70 - 6),
		Size = UDim2.fromOffset(6, ITEM_H + 42),
		BorderSizePixel = 0,
		ZIndex = 8,
		Parent = stage,
	})
	Theme.Corner(marker, 3)
	Theme.Label({
		Text = "▼",
		TextSize = 34,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, 74),
		Size = UDim2.fromOffset(40, 34),
		ZIndex = 9,
		Parent = stage,
	})
	Theme.Label({
		Text = "▲",
		TextSize = 34,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70 + ITEM_H + 26),
		Size = UDim2.fromOffset(40, 34),
		ZIndex = 9,
		Parent = stage,
	})

	-- layer above the reel for the winner pop-out, rays and the banner (not clipped)
	popLayer = Theme.new("Frame", {
		Name = "PopLayer",
		BackgroundTransparency = 1,
		ClipsDescendants = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Visible = false,
		Parent = stage,
	})

	skipBtn = Theme.Button({
		Text = "SKIP ⏩",
		Color = Theme.Colors.Grey,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70 + ITEM_H + 62),
		Size = UDim2.fromOffset(160, 50),
		TextSize = 22,
		Parent = stage,
		Callback = function()
			skipRequested = true
		end,
	})

	resultHolder = Theme.new("Frame", {
		Name = "Result",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(500, 490),
		Visible = false,
		Parent = overlay,
	})
	Theme.AutoScale(resultHolder, 500, 500)

	ctx.IsOpeningCrate = CrateOpening.IsBusy
end

return CrateOpening
