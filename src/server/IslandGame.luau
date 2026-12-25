-- IslandGame: what every island mini-game service needs (SwampSoupService, BombRunService, BooBashService, StarHopService).
-- local g = IslandGame.new("SwampSoupService", "🍲", color)
-- g.call(service, fn, ...)      -> result or nil, never throws
-- g.notify(player, text, color) / g.nag(...) = the same, but one message per 4 s for rules checked every tick
-- g.parts(player)               -> char, humanoid, root (nil when dead)
-- g.find(zoneId)                -> bool; then g.zone, g.onIsland(at), g.visitors(), g.mayPlay(player)
-- g.travelRefusal(player) / g.travel(player, ground, lookAt) for JOIN buttons
-- g.board(partName)             -> set(text) for a sign part built by the island's decor module
-- g.prize(player, prize, count, at, fame, source, ownerSeconds) -> text of what they got
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)

local IslandGame = {}

local NAG_SECONDS = 4

function IslandGame.new(name: string, icon: string, color: Color3)
	local g: any = { zone = nil }
	local naggedAt: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

	function g.now(): number
		return workspace:GetServerTimeNow()
	end

	function g.call(svcName: string, fnName: string, ...: any): any
		local svc = Registry[svcName]
		local fn = svc and svc[fnName]
		if type(fn) ~= "function" then
			return nil
		end
		local ok, res = pcall(fn, svc, ...)
		if not ok then
			warn(("[%s] %s.%s: %s"):format(name, svcName, fnName, tostring(res)))
			return nil
		end
		return res
	end

	function g.notify(player: Player, text: string, textColor: Color3?)
		Remotes.Event("Notify"):FireClient(player, icon .. " " .. text, textColor or color, 4)
	end

	function g.nag(player: Player, text: string, textColor: Color3?)
		if g.now() - (naggedAt[player] or -NAG_SECONDS) >= NAG_SECONDS then
			naggedAt[player] = g.now()
			g.notify(player, text, textColor)
		end
	end

	function g.parts(player: Player): (Model?, Humanoid?, BasePart?)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not char or not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
			return nil, nil, nil
		end
		return char, hum, root
	end

	function g.find(zoneId: string): boolean
		for _, z in g.call("MapService", "GetZones") or {} do
			if z.Id == zoneId then
				g.zone = z
				return true
			end
		end
		warn(("[%s] no '%s' island in MapService"):format(name, zoneId))
		return false
	end

	function g.onIsland(at: Vector3): boolean
		local d = at - g.zone.Center
		return math.abs(d.X) < g.zone.HalfX and math.abs(d.Z) < g.zone.HalfZ and math.abs(d.Y) < 150
	end

	function g.mayPlay(player: Player): boolean
		return g.call("MapService", "CanEnter", player, g.zone.Id) ~= false and g.call("DataService", "Get", player) ~= nil
	end

	-- players on the island who may play there
	function g.visitors(): { Player }
		local out = {}
		for _, player in Players:GetPlayers() do
			local _, _, root = g.parts(player)
			if root and g.onIsland(root.Position) and g.mayPlay(player) then
				table.insert(out, player)
			end
		end
		return out
	end

	-- hands and head must be free to carry something
	function g.handsFull(player: Player): boolean
		return player:GetAttribute("CarryingInfluencer") ~= nil
			or player:GetAttribute("CarryingSwellCrate") ~= nil
			or g.call("CrateService", "IsCarryingOnFoot", player) == true
	end

	-- why a JOIN button may not move this player now (nil = it may)
	function g.travelRefusal(player: Player): string?
		local char, hum = g.parts(player)
		if not char or not hum then
			return "You need to be alive!"
		elseif hum.SeatPart then
			return "Get out first! Or follow the beam."
		elseif g.handsFull(player) then
			return "Bring your loot home first!"
		elseif SpecialArea(char) then
			return "Finish what you are doing first!"
		end
		return g.call("HomeService", "BusyReason", player)
	end

	-- puts a player on a ground point, looking at another one
	function g.travel(player: Player, ground: Vector3, lookAt: Vector3)
		local char, _, root = g.parts(player)
		if not char or not root then
			return
		end
		local spot = ground + Vector3.new(0, 4, 0)
		task.spawn(pcall, player.RequestStreamAroundAsync, player, spot, 5)
		char:PivotTo(CFrame.lookAt(spot, Vector3.new(lookAt.X, spot.Y, lookAt.Z)))
		root.AssemblyLinearVelocity = Vector3.zero
	end

	function g.board(partName: string): (string) -> ()
		local map = workspace:FindFirstChild("Map")
		local part = map and map:FindFirstChild(partName, true)
		if not part then
			return function() end
		end
		local labels = {}
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 15
			gui.LightInfluence = 0
			gui.MaxDistance = 600
			gui.Parent = part
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(0.94, 0.88)
			label.Position = UDim2.fromScale(0.03, 0.06)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.FredokaOne
			label.TextScaled = true
			label.TextColor3 = color
			label.Text = ""
			label.Parent = gui
			table.insert(labels, label)
		end
		return function(text: string)
			for _, label in labels do
				if label.Text ~= text then
					label.Text = text
				end
			end
		end
	end

	-- cash (or a crate that lies on the island for them only) + Fame
	function g.prize(player: Player, prize: any, count: number, at: Vector3, fame: number, source: string, ownerSeconds: number): string
		local got: string? = nil
		local _, _, root = g.parts(player)
		-- somebody who already left would never pick the crate up: cash instead
		if prize.Crate and root and g.onIsland(root.Position) then
			local crate = g.call("CrateService", "SpawnMapCrate", prize.Crate, at, { FromSky = true, Owner = player, OwnerSeconds = ownerSeconds })
			if crate then
				crate:SetAttribute("NoDrones", true)
				got = Config.Crates[prize.Crate].Name
			end
		end
		local function pay(seconds: number, min: number): string
			local cash = math.max(min, math.floor((tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0) * seconds))
			g.call("DataService", "AddCash", player, cash)
			return "$" .. Config.FormatNumber(cash)
		end
		if not got then
			got = pay(prize.CashSeconds or 120, prize.CashMin or 5_000)
		end
		if prize.BonusSeconds then -- cash on top of the crate
			got = (got :: string) .. " + " .. pay(prize.BonusSeconds, prize.BonusMin or 0)
		end
		g.call("LevelService", "AddXP", player, fame * count, source)
		return got :: string
	end

	return g
end

return IslandGame
