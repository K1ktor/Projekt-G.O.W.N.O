-- HomeService: the BASE button. Takes a lost player back to their own plot.
--
-- Flow: client fires GoHome() -> Config.HomeTeleport.CastSeconds of standing still -> teleport to the
-- plot's spawn. Moving, taking damage or any state from `refusal` cancels it. The cast is as long as a
-- respawn on purpose: resetting the character already brings you home, so the button gives no extra edge
-- to an owner chasing a thief.
--
-- Loot has to travel by itself, so with loot (stolen influencer, map crates) or behind
-- the wheel there is no teleport: the server answers GoHome("Guide", basePos) and the client draws a path to the base.
--
-- GoHome("Fishing") = the same teleport to the fishing hut (UI/FishingBook), same cast and cooldown. Stricter: no path,
-- nothing at all with loot, in any mini-game or with the police behind you. From a car it works when the car stands still.
--
-- Player attributes (workspace:GetServerTimeNow() timestamps, nil = none): HomeCastEnds, HomeReadyAt.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Mounts = require(ReplicatedStorage.Shared.Mounts)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)

local HomeService = {}

local H = Config.HomeTeleport
local POLL = 0.1

local ORANGE = Color3.fromRGB(255, 170, 60)
local GREEN = Color3.fromRGB(90, 230, 110)

local casting: { [Player]: boolean } = {}
local lastRequest: { [Player]: number } = {}

local function call(svcName: string, fnName: string, ...: any): any
	local svc = Registry[svcName]
	local fn = svc and svc[fnName]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, res = pcall(fn, svc, ...)
	if not ok then
		warn(("[HomeService] %s.%s: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, text, color or ORANGE, 4)
end

local function parts(player: Player): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return char, hum, root
end

-- no way home right now, not even a guided one
local function refusal(player: Player, char: Model): string?
	if char:GetAttribute("Knocked") or call("CombatService", "IsKnocked", player) == true then
		return "You're knocked down!"
	end
	if call("CombatService", "IsPinned", player) == true then
		return "You're stuck in a trap!"
	end
	if char:GetAttribute("Ascending") then
		return "You're rebirthing!"
	end
	if player:GetAttribute("InDomainClash") == true then
		return "Finish the Domain Clash first!"
	end
	if player:GetAttribute("InViralRun") then
		return "Not during a Viral Run! Leave through an EXIT portal."
	end
	if player:GetAttribute("InRocket") then
		return "Enjoy the flight! You land at home anyway."
	end
	if player:GetAttribute("InRace") then
		return "Finish your race first!"
	end
	local vip = call("VipFerryService", "HomeRefusal", player) or call("VipHotelService", "Refusal", player)
	if type(vip) == "string" then
		return vip
	end
	if call("TowerService", "IsClimbing", player) == true then
		return "Finish the tower fight first!"
	end
	return nil
end

-- loot has to travel the normal way
local function lootReason(player: Player): string?
	if player:GetAttribute("CarryingInfluencer") ~= nil or #(call("VehicleService", "GetCargo", player) or {}) > 0 then
		return "You can't teleport with a stolen influencer! Follow the path to your base."
	end
	if player:GetAttribute("CarryingSwellCrate") ~= nil then
		return "You can't teleport with the Swelling Crate! Follow the path to your base."
	end
	-- a parked trunk counts too: respawning the car at home would bring its crates along
	if call("CrateService", "IsCarryingOnFoot", player) == true or #(call("VehicleService", "GetCrateTrunk", player) or {}) > 0 then
		return "You can't teleport with crates! Follow the path to your base."
	end
	return nil
end

-- reasons to get a path instead of a teleport home
local function mustTravel(player: Player, hum: Humanoid): string?
	local loot = lootReason(player)
	if loot then
		return loot
	end
	if hum.SeatPart then
		return "Follow the path to your base, or get out of the car to teleport."
	end
	return nil
end

-- the fishing hut is for fun, so it must never help anybody get away with something
local function hutRefusal(player: Player, char: Model): string?
	local why = refusal(player, char)
	if why then
		return why
	end
	if player:GetAttribute("CarryingOwn") ~= nil or lootReason(player) then
		return "Take your loot home first!"
	end
	if call("PoliceService", "IsChased", player) == true then
		return "Lose the police first!"
	end
	local busy = SpecialArea(char)
	for _, name in Mounts.Busy do -- on Billionaire Bay `refusal` knows better when you may leave
		busy = busy or (name ~= "Fishing" and name ~= "VipTrip" and player:GetAttribute(name) ~= nil and player:GetAttribute(name) ~= false)
	end
	return if busy then "Finish what you're doing first!" else nil
end

-- out of the car (or any seat): moving a seated character would drag the seat along
local function standUp(hum: Humanoid): boolean
	hum.Sit = false
	for _ = 1, 10 do
		if not hum.SeatPart then
			return true
		end
		task.wait(POLL)
	end
	return hum.SeatPart == nil
end

type Trip = { Icon: string, Welcome: string, Why: (Player, Model, Humanoid) -> string? }

local function cast(player: Player, char: Model, hum: Humanoid, root: BasePart, target: CFrame, trip: Trip)
	local endsAt = os.clock() + H.CastSeconds
	local startPos, health = root.Position, hum.Health
	player:SetAttribute("HomeCastEnds", workspace:GetServerTimeNow() + H.CastSeconds)
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(target.Position, H.CastSeconds)
		end)
	end)

	while os.clock() < endsAt do
		task.wait(POLL)
		if player.Parent ~= Players then
			return
		end
		local c, h, r = parts(player)
		if c ~= char or not h or not r then
			return -- died: the respawn brings them home anyway
		end
		local why = trip.Why(player, char, h)
		if not why and h.Health < health - 0.5 then
			why = "You got hit! Teleport cancelled."
		elseif not why and (r.Position - startPos).Magnitude > H.MoveTolerance then
			why = "You moved! Stand still to teleport."
		end
		if why then
			notify(player, trip.Icon .. why)
			return
		end
		health = h.Health
	end
	if hum.SeatPart then
		local why = if standUp(hum) then trip.Why(player, char, hum) else "Get out of your seat first!"
		if why then
			notify(player, trip.Icon .. why)
			return
		end
	end
	call("MountService", "Dismount", player, true)

	Sounds.PlayAt("Whoosh", root.Position)
	char:PivotTo(target)
	root.AssemblyLinearVelocity = Vector3.zero
	player:SetAttribute("HomeReadyAt", workspace:GetServerTimeNow() + H.Cooldown)
	notify(player, trip.Welcome, GREEN)
end

local function homeRefusal(player: Player, char: Model, hum: Humanoid): string?
	return refusal(player, char) or mustTravel(player, hum)
end
local HOME: Trip = { Icon = "🏠 ", Welcome = "🏠 Home sweet home!", Why = homeRefusal }
local CREW: Trip = { Icon = "🏠 ", Welcome = "👥 Welcome to your crew's base!", Why = homeRefusal }
local HUT: Trip = { Icon = "🎣 ", Welcome = "🎣 Captain Nimbus says hi! Press FISH and cast.", Why = hutRefusal }

local function start(player: Player, char: Model, hum: Humanoid, root: BasePart, target: CFrame, trip: Trip)
	local why = trip.Why(player, char, hum)
	if why then
		notify(player, trip.Icon .. why)
		return
	end
	local left = (tonumber(player:GetAttribute("HomeReadyAt")) or 0) - workspace:GetServerTimeNow()
	if left > 0 then
		notify(player, ("%sReady again in %ds"):format(trip.Icon, math.ceil(left)))
		return
	end
	if trip == HUT then
		notify(player, ("🎣 Off to the fishing hut in %d s. Stand still!"):format(H.CastSeconds), GREEN)
	end

	casting[player] = true
	local ok, err = pcall(cast, player, char, hum, root, target, trip)
	casting[player] = nil
	player:SetAttribute("HomeCastEnds", nil)
	if not ok then
		warn("[HomeService] cast: " .. tostring(err))
	end
end

local function onGoHome(player: Player, where: any)
	local now = os.clock()
	if casting[player] or now - (lastRequest[player] or -math.huge) < 0.5 then
		return
	end
	lastRequest[player] = now

	local char, hum, root = parts(player)
	if not char or not hum or not root then
		return
	end
	if where == "Fishing" then
		local stand = call("CloudFishingService", "GetHutStand")
		if stand then
			start(player, char, hum, root, stand, HUT)
		end
		return
	end
	local host = if where == "Crew" then call("CoopService", "GetHost", player) else nil
	if where == "Crew" and not host then
		return
	end
	local target = call("PlotService", "GetSpawnCFrame", host or player)
	if not target then
		notify(player, "🏠 You don't have a base on this server yet!")
		return
	end
	if call("PlotService", "IsInPlot", host or player, root.Position) == true then
		notify(player, if host then "👥 You're already at your crew's base!" else "🏠 You're already at your base!", GREEN)
		return
	end
	local why = if refusal(player, char) then nil else mustTravel(player, hum)
	if why then
		notify(player, "🏠 " .. why)
		Remotes.Event("GoHome"):FireClient(player, "Guide", target.Position)
		return
	end
	start(player, char, hum, root, target, if host then CREW else HOME)
end

-- Why the player is stuck in some activity right now (nil = free). Also used by RebirthService.
function HomeService.BusyReason(...: any): string?
	local args = { ... }
	local player = if args[1] == HomeService then args[2] else args[1]
	local char = player.Character
	return if char then refusal(player, char) else "You need to be alive!"
end

function HomeService:Init()
	Remotes.Event("GoHome").OnServerEvent:Connect(onGoHome)
	Players.PlayerRemoving:Connect(function(player)
		casting[player] = nil
		lastRequest[player] = nil
	end)
end

return HomeService
