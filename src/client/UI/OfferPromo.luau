-- OfferPromo: opens the Battle Pass window (UI/PassPromo) and, about every 10 minutes, one Robux offer.
-- What and when: Shared.Offers. The window: UI/PromoCard. Here is the check for a calm moment: not over another window,
-- a crate scene, a run, a fight or a drive, not while carrying something, and not right after a theft or a
-- knock-out (GEMINI.md: no shop pop-ups at frustration moments).
-- ctx.ShowOffer(key?) opens an offer at once; without a key the next one on the list (dev console).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Offers = require(Shared:WaitForChild("Offers"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CrateShop = require(script.Parent.CrateShop)
local PassPromo = require(script.Parent.PassPromo)
local PromoCard = require(script.Parent.PromoCard)
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.Theme)

local OfferPromo = {}

local PEACE = 120 -- s without offers after a theft or a knock-out
local CALM_FOR = 10 -- s the moment has to stay calm before a window opens
local SECRET = Color3.fromRGB(70, 30, 110) -- its own colour is white, unreadable under white text
-- player attributes that mean "in the middle of something"
local BUSY = { "InDomainClash", "InViralRun", "InCloudClimb", "InColorCrunch", "InDinoNest", "CarryingBomb", "SoupItems", "InBooBash", "InStarHop", "InHiddenRoom", "InRoast", "RoastWaiting", "InBossFight", "AtConcert", "Fishing", "InRace", "InRocket", "RaceLobby", "OnFerry", "InHotel", "CarryingInfluencer", "CarryingSwellCrate", "CloudClimbStartAt" }

local ctx: any
local devIndex = 0

-- the real crate, turning
local function cratePicture(crateId: string)
	return function(parent: Frame, alive: () -> boolean)
		local model = require(Shared.CrateModels).Build(crateId, 4)
		local cf, ext = model:GetBoundingBox()
		local view = Instance.new("ViewportFrame")
		view.BackgroundTransparency = 1
		view.Size = UDim2.fromScale(1, 1)
		view.Ambient = Color3.fromRGB(180, 180, 190)
		view.LightColor = Color3.new(1, 1, 1)
		view.LightDirection = Vector3.new(-1, -1.5, -1)
		model.Parent = view
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		cam.Parent = view
		view.CurrentCamera = cam
		view.Parent = parent
		local dist = math.max(ext.X, ext.Y, ext.Z) * 3.5
		local a = 0
		local function aim()
			cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(math.sin(a), 0.45, -math.cos(a)).Unit * dist, cf.Position)
		end
		aim()
		local turn = RunService.RenderStepped:Connect(function(dt)
			if alive() then
				a += dt * 0.9
				aim()
			end
		end)
		view.Destroying:Connect(function()
			turn:Disconnect()
		end)
	end
end

function OfferPromo.Show(offer: any)
	local def = Offers.Def(offer)
	local crate = def.Kind == "Crate" and Config.Crates[def.Crate] or nil
	local chips = nil
	if crate then -- the real odds before buying, with the player's luck
		chips = {}
		for _, e in CrateShop.ComputeOdds(crate, tonumber(Players.LocalPlayer:GetAttribute("Luck")) or 1) do
			table.insert(chips, { Top = CrateShop.FormatPercent(e.percent), Bottom = e.rarity, Color = if e.rarity == "Secret" then SECRET else Theme.RarityColor(e.rarity) })
		end
	end
	local from, to = Offers.HeroCount(offer, ctx.Snapshot)
	PromoCard.Open({
		Name = "OfferPromo",
		Gui = ctx.Gui,
		Color = offer.Color,
		Head = offer.Head,
		Title = (string.gsub(def.Name, "%s*%b()", "")),
		Hero = if to then (string.gsub(offer.Hero, "{%w+}", "%%s")) else offer.Hero,
		Count = if to then { From = from :: number, To = to, Format = Theme.Money } else nil,
		Rows = Offers.Lines(offer, ctx.Snapshot),
		Chips = chips,
		Badge = if offer.Kind == "Pass" then "FOREVER!" else "INSTANT!",
		Image = offer.Image,
		Picture = if crate then cratePicture(crate.Id) else nil,
		Fx = offer.Fx,
		Buy = { Text = "GET IT! " .. Store.Price(offer.Kind, offer.Key, def), Callback = function()
			ctx.Fire("PromptPurchase", offer.Kind, offer.Key)
		end },
		Other = { Text = "NO THANKS" },
	})
end

local function calm(): boolean
	local player = Players.LocalPlayer
	for _, name in BUSY do
		if player:GetAttribute(name) then
			return false
		end
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum.SeatPart or char:GetAttribute("Ascending") or char:GetAttribute("Knocked") then
		return false
	end
	if UserInputService:GetFocusedTextBox() then -- writing in the chat
		return false
	end
	-- crate scenes, the Fame Tower and cutscenes hide the HUD
	local menu = ctx.Gui:FindFirstChild("Menu")
	if not ctx.Gui.Enabled or not menu or not menu.Visible or (ctx.IsOpeningCrate and ctx.IsOpeningCrate()) then
		return false
	end
	local confirm = ctx.Gui:FindFirstChild("ConfirmShade") -- always there, only shown when it asks something
	if ctx.Gui:FindFirstChild("WelcomeBack") or ctx.Gui:FindFirstChild("SponsorRing") or ctx.Gui:FindFirstChild("SponsorCall") or ctx.Gui:FindFirstChild("DramaCard") or Players.LocalPlayer:GetAttribute("DramaOn") or (confirm and confirm.Visible) then
		return false
	end
	for _, p in ctx.Panels do
		if p.IsOpen then
			return false
		end
	end
	local runWindows = ctx.Gui.Parent and ctx.Gui.Parent:FindFirstChild("ViralRunWindows") -- gate, summary, its own offer
	if runWindows then
		for _, w in runWindows:GetChildren() do
			if w:IsA("GuiObject") and w.Visible then
				return false
			end
		end
	end
	return true
end

local function state(): any
	return {
		Snapshot = ctx.Snapshot,
		Now = Theme.Now(),
		Studio = RunService:IsStudio(),
		RandomOff = Players.LocalPlayer:GetAttribute("PaidRandomOff") == true,
		LuckEventUntil = Workspace:GetAttribute("LuckEventUntil"),
		MegaLuckUntil = Workspace:GetAttribute("MegaLuckUntil"),
		PassPromo = PassPromo.CanShow(),
	}
end

function OfferPromo.Init(c: any)
	ctx = c
	ctx.IsCalm = calm -- UI/SponsorPhone and UI/Drama start only then
	ctx.ShowOffer = function(key: string?)
		if key then
			for i, o in Offers.List do
				if o.Key == key then
					devIndex = i
				end
			end
		else
			devIndex = devIndex % #Offers.List + 1
		end
		OfferPromo.Show(Offers.List[devIndex])
	end

	local joined = os.clock()
	local troubleAt = -math.huge
	for _, name in { "StealAlert", "Knocked" } do
		Remotes.Event(name).OnClientEvent:Connect(function()
			troubleAt = os.clock()
		end)
	end
	Remotes.Event("SponsorCall").OnClientEvent:Connect(function(info: any)
		if type(info) == "table" and info.Phase == "HungUp" then -- a lost deal is no moment to sell something
			troubleAt = os.clock()
		end
	end)
	task.spawn(function()
		local schedule = Offers.NewSchedule(Random.new())
		local calmSince: number? = nil
		local otherSeen: number? = nil
		while true do
			task.wait(2)
			local now = os.clock()
			local other = Players.LocalPlayer:GetAttribute("LastOfferAt")
			if other ~= otherSeen then
				otherSeen = other
				schedule.Shown(now - joined)
			end
			if PromoCard.IsOpen() then
				schedule.Shown(now - joined) -- the gap counts from closing the window
				calmSince = nil
			elseif now - joined < schedule.NextAt then
				calmSince = nil
			elseif now - troubleAt < PEACE or not calm() then
				calmSince = nil
			else
				calmSince = calmSince or now
				if now - (calmSince :: number) >= CALM_FOR then
					local what = schedule.Pick(now - joined, state())
					if what then
						schedule.Shown(now - joined, what)
						if what == "Pass" then
							PassPromo.Show()
						else
							OfferPromo.Show(what)
						end
					end
				end
			end
		end
	end)
end

return OfferPromo
