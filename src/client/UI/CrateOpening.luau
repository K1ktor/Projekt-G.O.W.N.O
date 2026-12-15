-- CrateOpening: otwieranie skrzynki W ŚWIECIE, bez zasłaniania ekranu.
-- Skrzynka (CrateModels) spada przed graczem, trzęsie się coraz mocniej, a światło przechodzi
-- przez kolory rzadkości aż do wylosowanej. Potem wieko wylatuje w powietrze, błysk, fala,
-- filar światła (Epic+), konfetti (Legendary+), a influencer wyskakuje ze skrzynki.
-- Na dole ekranu pojawia się tylko mała karta wyniku. Gracz cały czas może chodzić i klikać.
-- Model influencera: serwer kładzie szablon w ReplicatedStorage.CrateReveals[uid].
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CrateModels = require(Shared:WaitForChild("CrateModels"))
local Theme = require(script.Parent.Theme)

local CrateOpening = {}

local player = Players.LocalPlayer
local ctx: any
local card: Frame
local cardScale: UIScale?
local cardToken = 0

type Entry = { crateId: string, result: any, reelIds: { string }?, padPos: Vector3? }
local queue: { Entry } = {}
local busy = false
local worldFolder: Folder

local CRATE_SIZE = 4
local DISTANCE = 10
local PAD_REVEAL_RANGE = 50

function CrateOpening.IsBusy(): boolean
	return busy
end

----------------------------------------------------------------------
-- Pomocnicze
----------------------------------------------------------------------
local function rarityOf(result: any): (any, number)
	local inf = Config.Influencers[result.Id or ""]
	local r = inf and Config.Rarities[inf.Rarity] or Config.Rarities.Common
	return r, r.Order or 1
end

local function rarityColor(r: any): Color3
	if r.Name == "Secret" then
		return Color3.fromRGB(255, 0, 255) -- czarny byłby niewidoczny
	end
	return r.Color
end

local function placeCFrame(padPos: Vector3?): (CFrame?, boolean)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil, false
	end
	if typeof(padPos) == "Vector3" and (root.Position - padPos).Magnitude <= PAD_REVEAL_RANGE then
		local face = Vector3.new(root.Position.X, padPos.Y, root.Position.Z)
		if (face - padPos).Magnitude < 0.1 then
			return CFrame.new(padPos), true
		end
		return CFrame.lookAt(padPos, face), true
	end
	local cam = workspace.CurrentCamera
	local look = cam and cam.CFrame.LookVector or root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	flat = flat.Unit
	local pos = root.Position + flat * DISTANCE
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, worldFolder }
	local hit = workspace:Raycast(pos + Vector3.new(0, 12, 0), Vector3.new(0, -40, 0), params)
	local ground = if hit then hit.Position else pos - Vector3.new(0, 3, 0)
	local face = Vector3.new(root.Position.X, ground.Y, root.Position.Z)
	if (face - ground).Magnitude < 0.1 then
		return CFrame.new(ground), false
	end
	return CFrame.lookAt(ground, face), false
end

local function neonPart(name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Transparency = transparency
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = worldFolder
	return p
end

local function burstParticles(at: CFrame, color: Color3, count: number, speed: number)
	local holder = neonPart("Burst", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), at, color, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.6, 1.3)
	pe.Speed = NumberRange.new(speed * 0.5, speed)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Acceleration = Vector3.new(0, -18, 0)
	pe.Drag = 2
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-200, 200)
	pe.Rate = 0
	pe.Parent = holder
	pe:Emit(count)
	Debris:AddItem(holder, 2)
end

local function confetti3D(at: CFrame, count: number, colors: { Color3 })
	local holder = neonPart("Confetti", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), at, colors[1], 1)
	for _, c in colors do
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(c)
		pe.LightEmission = 0.3
		pe.Size = NumberSequence.new(0.25)
		pe.Squash = NumberSequence.new(0.6)
		pe.Lifetime = NumberRange.new(1.5, 2.5)
		pe.Speed = NumberRange.new(18, 30)
		pe.SpreadAngle = Vector2.new(35, 35)
		pe.EmissionDirection = Enum.NormalId.Top
		pe.Acceleration = Vector3.new(0, -25, 0)
		pe.Drag = 1.5
		pe.Rotation = NumberRange.new(0, 360)
		pe.RotSpeed = NumberRange.new(-400, 400)
		pe.Rate = 0
		pe.Parent = holder
		pe:Emit(math.floor(count / #colors))
	end
	Debris:AddItem(holder, 3)
end

local function shockwave(at: CFrame, color: Color3, radius: number, time: number)
	local ring = neonPart("Shockwave", Enum.PartType.Cylinder, Vector3.new(0.15, 1, 1), at * CFrame.Angles(0, 0, math.rad(90)), color, 0.2)
	TweenService:Create(ring, TweenInfo.new(time, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.15, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, time + 0.1)
end

local function setModelTransparency(model: Instance, alpha: number)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local base = d:GetAttribute("BaseT")
			if base == nil then
				base = d.Transparency
				d:SetAttribute("BaseT", base)
			end
			d.Transparency = base + (1 - base) * alpha
		elseif d:IsA("Decal") or d:IsA("Texture") then
			d.Transparency = alpha
		elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
			d.Enabled = alpha < 0.9
		elseif d:IsA("ParticleEmitter") then
			d.Enabled = alpha < 0.5
		end
	end
end

----------------------------------------------------------------------
-- Prawdziwe szanse ("1 in 1,234,567") z Config, tak jak losuje CrateService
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
		if crate.NoNormalMutation and m.Name == "Normal" then
			continue
		end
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

local function playRevealSound(order: number, volume: number)
	-- keys from Shared.Sounds (Bindziarz)
	local key = if order >= 5 then "WinLegendary" elseif order == 4 then "WinEpic" elseif order == 3 then "WinRare" else "Ping"
	Theme.PlaySound(key, volume)
end

local fovToken = 0
local fovBase: number? = nil
local fovTweens: { Tween } = {}

local function fovPunch(amount: number, time: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	fovToken += 1
	local token = fovToken
	for _, tw in fovTweens do
		tw:Cancel()
	end
	table.clear(fovTweens)
	local base = fovBase or cam.FieldOfView
	fovBase = base
	table.insert(fovTweens, Theme.Tween(cam, 0.12, { FieldOfView = base - amount }, Enum.EasingStyle.Quad))
	task.delay(0.14, function()
		if fovToken ~= token or not cam.Parent then
			return
		end
		local restore = Theme.Tween(cam, time, { FieldOfView = base }, Enum.EasingStyle.Elastic)
		table.insert(fovTweens, restore)
		restore.Completed:Connect(function()
			if fovToken == token then
				fovBase = nil
			end
		end)
	end)
end

----------------------------------------------------------------------
-- Karta wyniku (mała, na dole, nie blokuje)
----------------------------------------------------------------------
local function showCard(crate: any, result: any, isNew: boolean)
	local chance = if crate then CrateOpening.Chance(crate, result.Id or "", result.Mutation) else 0
	cardToken += 1
	local token = cardToken
	for _, ch in card:GetChildren() do
		if not ch:IsA("UICorner") and not ch:IsA("UIStroke") and not ch:IsA("UIScale") then
			ch:Destroy()
		end
	end
	local inf = Config.Influencers[result.Id or ""]
	local r = rarityOf(result)
	local rc = rarityColor(r)
	local mut = Theme.Mutation(result.Mutation)
	local stroke = card:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = rc
	end
	card.BackgroundColor3 = Theme.Darken(rc, 0.25)

	local avatarOk = pcall(function()
		local av = Theme.Avatar(card, result.Id, UDim2.fromOffset(64, 64), result.Mutation)
		av.Position = UDim2.fromOffset(10, 10)
	end)
	local textX = if avatarOk then 84 else 14
	local top = string.upper(r.Name) .. (if mut.Name ~= "Normal" then "  •  " .. string.upper(mut.Name) else "")
	Theme.Label({
		Text = top,
		TextSize = 15,
		TextColor3 = if mut.Name ~= "Normal" and mut.Color then mut.Color else rc,
		TextStrokeTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(textX, 8),
		Size = UDim2.new(1, -textX - 10, 0, 18),
		Parent = card,
	})
	Theme.Label({
		Text = inf and inf.Name or tostring(result.Id),
		TextSize = 24,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(textX, 26),
		Size = UDim2.new(1, -textX - 10, 0, 28),
		Parent = card,
	})
	local odds = if chance > 0 and chance < 0.01 then "   " .. CrateOpening.OddsText(chance) else ""
	Theme.Label({
		Text = "+" .. Theme.Money(Theme.RecordIncome(result)) .. "/s" .. odds,
		TextSize = 14,
		TextColor3 = Theme.Colors.Green,
		TextStrokeTransparency = 0.3,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(textX, 56),
		Size = UDim2.new(1, -textX - 10, 0, 18),
		Parent = card,
	})
	if isNew then
		local badge = Theme.Label({
			Text = "NEW!",
			TextSize = 16,
			TextColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0,
			BackgroundColor3 = Theme.Colors.Yellow,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 8, 0, -10),
			Size = UDim2.fromOffset(56, 24),
			Rotation = 8,
			Parent = card,
		})
		Theme.Corner(badge, 8)
	end

	card.Visible = true
	card.Position = UDim2.new(0.5, 0, 1, 120)
	Theme.Tween(card, 0.35, { Position = UDim2.new(0.5, 0, 1, -112) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	task.delay(3.2, function()
		if cardToken ~= token then
			return
		end
		Theme.Tween(card, 0.3, { Position = UDim2.new(0.5, 0, 1, 120) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.32, function()
			if cardToken == token then
				card.Visible = false
			end
		end)
	end)
end

----------------------------------------------------------------------
-- Animacja w świecie
----------------------------------------------------------------------
local function play(entry: Entry)
	busy = true
	local model: Model? = nil
	local figure: Model? = nil
	local pillar: Part? = nil
	local tweens: { Tween } = {}
	local conns: { RBXScriptConnection } = {}
	local cancelled = false
	local cardShown = false

	local function cleanup()
		cancelled = true
		for _, conn in conns do
			conn:Disconnect()
		end
		table.clear(conns)
		for _, tw in tweens do
			tw:Cancel()
		end
		table.clear(tweens)
		if model and model.Parent then
			model:Destroy()
		end
		model = nil
		if figure and figure.Parent then
			figure:Destroy()
		end
		figure = nil
		if pillar and pillar.Parent then
			pillar:Destroy()
		end
		pillar = nil
	end

	local ok, err = pcall(function()
		local crate = Config.Crates[entry.crateId] or Config.CrateList[1]
		local result = entry.result or {}
		local style = CrateModels.Style(crate.Id)
		local tier = style.Tier
		local r, order = rarityOf(result)
		local rc = rarityColor(r)
		local accent = CrateModels.AccentColor(crate.Id)
		local fast = #queue >= 2
		local snap = ctx.Snapshot
		local isNew = if result.IsNew ~= nil
			then result.IsNew == true
			else not (snap and type(snap.Discovered) == "table" and snap.Discovered[result.Id])

		local base, onPad = placeCFrame(entry.padPos)
		if not base then
			cardShown = true
			showCard(crate, result, isNew)
			return
		end

		table.insert(
			conns,
			player.CharacterRemoving:Connect(function()
				cancelled = true
			end)
		)

		local size = if tier >= 4 then CRATE_SIZE * 1.15 else CRATE_SIZE
		local built = CrateModels.Build(crate.Id, size)
		model = built
		local lid = built:FindFirstChild("Lid") :: Model?
		local orbit = built:FindFirstChild("Orbit") :: Model?
		local lidRel = lid and lid:GetPivot() or CFrame.new()
		local orbitRel = orbit and orbit:GetPivot() or CFrame.new()
		local height = built:GetExtentsSize().Y
		local lidAngle = 0
		local glow = built.PrimaryPart and built.PrimaryPart:FindFirstChild("Glow") :: PointLight?
		built.Parent = worldFolder

		local dropTime = if fast then 0.25 else 0.4
		local chargeTime = if fast then 0.45 else (0.7 + tier * 0.3 + order * 0.12)
		local revealTime = if fast then 1.4 else 2.6

		-- 1) zrzut (pomijany na padzie w bazie: skrzynka już stoi na padzie i od razu pęka)
		local t0 = os.clock()
		local spinAngle = 0
		if onPad then
			built:PivotTo(base)
			if orbit and orbit.Parent then
				orbit:PivotTo(base * orbitRel)
			end
			shockwave(base * CFrame.new(0, 0.1, 0), accent, 4 + tier, 0.4)
			Theme.PlaySound("Hit", 0.35, 0.9)
		else
			while not cancelled and built.Parent do
				local a = math.min((os.clock() - t0) / dropTime, 1)
				local h = 18 * (1 - a) ^ 2
				built:PivotTo(base * CFrame.new(0, h, 0) * CFrame.Angles(0, (1 - a) * math.pi, 0))
				if orbit and orbit.Parent then
					orbit:PivotTo(built:GetPivot() * orbitRel)
				end
				if a >= 1 then
					break
				end
				RunService.RenderStepped:Wait()
			end
			if cancelled or not built.Parent then
				return
			end
			shockwave(base * CFrame.new(0, 0.1, 0), accent, 5 + tier, 0.5)
			burstParticles(base * CFrame.new(0, 0.3, 0), Color3.fromRGB(200, 190, 170), 12, 10)
			Theme.PlaySound("Hit", 0.5, 0.8)
			if tier >= 3 and ctx.Effects then
				ctx.Effects.Shake(0.25, 0.6)
			end
		end

		-- 2) napięcie: trzęsienie, światło przechodzi przez kolory rzadkości
		if not fast then
			pillar = neonPart("Pillar", Enum.PartType.Cylinder, Vector3.new(60, 0.2, 0.2), base * CFrame.new(0, 30, 0) * CFrame.Angles(0, 0, math.rad(90)), accent, 0.6)
		end
		local lastStep = 0
		t0 = os.clock()
		while not cancelled and built.Parent do
			local u = math.min((os.clock() - t0) / chargeTime, 1)
			local amp = (u ^ 2) * (0.25 + tier * 0.08)
			local jitter = CFrame.new((math.random() - 0.5) * amp, 0, (math.random() - 0.5) * amp)
				* CFrame.Angles((math.random() - 0.5) * amp * 0.3, 0, (math.random() - 0.5) * amp * 0.3)
			local hop = if u > 0.6 then math.abs(math.sin(u * 40)) * amp * 0.6 else 0
			local cf = base * CFrame.new(0, hop, 0) * jitter
			built:PivotTo(cf)
			spinAngle += 0.02 + u * 0.08
			if orbit and orbit.Parent then
				orbit:PivotTo(cf * orbitRel * CFrame.new(0, math.sin(spinAngle * 2) * 0.2, 0) * CFrame.Angles(0, spinAngle, 0))
			end
			if lid and lid.Parent then
				-- wieko podskakuje coraz wyżej
				lidAngle = math.max(0, math.sin(u * 30)) * u * math.rad(14)
				lid:PivotTo(cf * lidRel * CFrame.Angles(lidAngle, 0, 0))
			end
			-- kolory rzadkości od Common w górę, aż do wylosowanej
			local step = math.clamp(math.floor(u * order) + 1, 1, order)
			if step ~= lastStep then
				lastStep = step
				local rname = Config.RarityList[step]
				local c = rarityColor(Config.Rarities[rname] or r)
				if glow then
					glow.Color = c
				end
				if pillar and pillar.Parent then
					pillar.Color = c
				end
				Theme.PlaySound("Tick", 0.35, 0.9 + step * 0.12)
			end
			if glow then
				glow.Brightness = 1 + u * (2 + tier)
				glow.Range = size * (3 + u * 3)
			end
			if pillar and pillar.Parent then
				pillar.Size = Vector3.new(60, 0.2 + u * (0.8 + order * 0.25), 0.2 + u * (0.8 + order * 0.25))
				pillar.Transparency = 0.6 - u * 0.3
			end
			if u >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
		if cancelled or not built.Parent then
			return
		end
		built:PivotTo(base)

		-- 3) wybuch
		local topCF = base * CFrame.new(0, height * 0.85, 0)
		CrateModels.ShowInner(built)
		local flash = neonPart("Flash", Enum.PartType.Ball, Vector3.new(1, 1, 1), topCF, rc, 0.1)
		local flashTw = TweenService:Create(flash, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(1, 1, 1) * (6 + order * 1.5),
			Transparency = 1,
		})
		table.insert(tweens, flashTw)
		flashTw:Play()
		Debris:AddItem(flash, 0.5)
		shockwave(base * CFrame.new(0, 0.2, 0), rc, 10 + order * 2, 0.7)
		if order >= 6 then
			task.delay(0.15, function()
				if not cancelled and worldFolder.Parent then
					shockwave(base * CFrame.new(0, 0.4, 0), Color3.new(1, 1, 1), 16 + order * 2, 0.9)
				end
			end)
		end
		burstParticles(topCF, rc, 25 + order * 12, 22 + order * 2)
		if order >= 5 then
			confetti3D(topCF, 60 + order * 15, { rc, Theme.Colors.Yellow, Color3.new(1, 1, 1), Theme.Colors.Pink })
		end
		if pillar and pillar.Parent then
			local p = pillar
			pillar = nil -- Debris owns its lifetime from here
			p.Color = rc
			local w = 1.5 + order * 0.5
			p.Size = Vector3.new(80, w, w)
			p.CFrame = base * CFrame.new(0, 40, 0) * CFrame.Angles(0, 0, math.rad(90))
			p.Transparency = if order >= 4 then 0.15 else 0.5
			local pTw = TweenService:Create(p, TweenInfo.new(revealTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Transparency = 1,
				Size = Vector3.new(80, 0.2, 0.2),
			})
			table.insert(tweens, pTw)
			pTw:Play()
			Debris:AddItem(p, revealTime + 0.2)
		end
		if glow then
			glow.Color = rc
		end
		playRevealSound(order, 0.6)
		if order >= 5 then
			fovPunch(6 + (order - 5) * 3, 0.8)
		end
		if ctx.Effects then
			if order >= 5 then
				ctx.Effects.Shake(0.5 + (order - 5) * 0.2, 1 + (order - 5) * 0.5)
				ctx.Effects.Flash(rc, 0.25, 0.4)
			end
		end

		-- wieko odskakuje na zawiasie (z odbiciem), premium mocniej
		if lid and lid.Parent then
			local openTo = math.rad(if tier >= 3 then 125 else 105)
			local from = lidAngle
			local lt0 = os.clock()
			task.spawn(function()
				while not cancelled and lid.Parent do
					local a = math.min((os.clock() - lt0) / 0.35, 1)
					-- easeOutBack
					local c1 = 1.70158
					local e = 1 + (c1 + 1) * (a - 1) ^ 3 + c1 * (a - 1) ^ 2
					lid:PivotTo(base * lidRel * CFrame.Angles(from + (openTo - from) * e, 0, 0))
					if a >= 1 then
						break
					end
					RunService.RenderStepped:Wait()
				end
			end)
		end

		-- 4) influencer wyskakuje
		local folder = ReplicatedStorage:FindFirstChild("CrateReveals") or ReplicatedStorage:WaitForChild("CrateReveals", 0.5)
		local template = folder and folder:FindFirstChild(tostring(result.Uid))
		if not template and folder then
			template = folder:WaitForChild(tostring(result.Uid), 1.5)
		end
		if cancelled or not built.Parent then
			return
		end
		if template and template:IsA("Model") then
			local cloned = template:Clone()
			for _, d in cloned:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
				end
			end
			cloned.Parent = worldFolder
			figure = cloned
		end
		cardShown = true
		showCard(crate, result, isNew)

		local riseTo = height * 0.8 + 0.5
		t0 = os.clock()
		while not cancelled and built.Parent and os.clock() - t0 < revealTime do
			local tt = os.clock() - t0
			local a = math.min(tt / 0.7, 1)
			local ease = 1 - (1 - a) ^ 3
			if figure and figure.Parent then
				local bob = math.sin(tt * 4) * 0.25 * a
				local spin = (1 - ease) * math.pi * 2 + math.pi -- kończy przodem do gracza
				figure:PivotTo(base * CFrame.new(0, height * 0.3 + (riseTo - height * 0.3) * ease + bob, 0) * CFrame.Angles(0, spin, 0))
			end
			spinAngle += 0.03
			if orbit and orbit.Parent then
				orbit:PivotTo(base * orbitRel * CFrame.new(0, math.sin(spinAngle * 2) * 0.2, 0) * CFrame.Angles(0, spinAngle, 0))
			end
			RunService.RenderStepped:Wait()
		end
		if cancelled or not built.Parent then
			return
		end

		-- 5) sprzątanie: zanik
		t0 = os.clock()
		local fade = if fast then 0.25 else 0.45
		while not cancelled and built.Parent do
			local a = math.min((os.clock() - t0) / fade, 1)
			setModelTransparency(built, a)
			if figure and figure.Parent then
				setModelTransparency(figure, a)
				figure:PivotTo(figure:GetPivot() * CFrame.new(0, 0.15, 0))
			end
			if a >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
	end)
	cleanup()
	if not ok then
		warn("[CrateOpening] " .. tostring(err))
	end
	if not cardShown then
		local crate = Config.Crates[entry.crateId] or Config.CrateList[1]
		local snap = ctx and ctx.Snapshot
		local res = entry.result or {}
		local isNew = if res.IsNew ~= nil
			then res.IsNew == true
			else not (snap and type(snap.Discovered) == "table" and snap.Discovered[res.Id])
		pcall(showCard, crate, res, isNew)
	end
	busy = false
	local nextEntry = table.remove(queue, 1)
	if nextEntry then
		task.spawn(play, nextEntry)
	end
end

function CrateOpening.Play(crateId: string, result: any, reelIds: { string }?, padPos: Vector3?)
	local entry: Entry = {
		crateId = crateId,
		result = result,
		reelIds = reelIds,
		padPos = if typeof(padPos) == "Vector3" then padPos else nil,
	}
	if busy then
		table.insert(queue, entry)
		return
	end
	task.spawn(play, entry)
end

----------------------------------------------------------------------
function CrateOpening.Init(c: any)
	ctx = c
	local f = workspace:FindFirstChild("LocalCrateReveal")
	if not f then
		f = Instance.new("Folder")
		f.Name = "LocalCrateReveal"
		f.Parent = workspace
	end
	worldFolder = f :: Folder

	card = Theme.new("Frame", {
		Name = "CrateResultCard",
		BackgroundColor3 = Theme.Colors.Dark,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 120),
		Size = UDim2.fromOffset(360, 84),
		Visible = false,
		Active = false,
		ZIndex = 30,
		Parent = ctx.Gui,
	})
	Theme.Corner(card, 14)
	Theme.Stroke(card, Theme.Colors.Yellow, 3)
	cardScale = Theme.AutoScale(card, 380, 100)

	-- panele nie są blokowane podczas otwierania
	ctx.IsOpeningCrate = function()
		return false
	end
end

return CrateOpening
