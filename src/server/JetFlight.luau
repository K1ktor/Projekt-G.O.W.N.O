-- JetFlight: the server's rules for a car that really flies (Config.VehicleAbilities[...].Climb, the Grounded Jet).
-- The flight itself is physics in Shared/VehicleDrive, run by the driver's client. The jet steers in the air, so a check at
-- take-off is not enough: VehicleService calls Step for as long as the flight lasts.
--   * Other players' bases: the jet is kept above them (model attribute "KeepUp" = lowest height) and never lands there.
--   * Billionaire Bay (yacht ticket only) and the empty sky far from the islands: no flying at all.
--   * Islands locked by level: MapService.zoneStep pushes back from any height, nothing to do here.
-- Who breaks a rule goes back to where the jet took off. Jumping out in the air does not help: Falling watches the
-- player until they stand somewhere legal.
local Registry = require(script.Parent.Registry)

local JetFlight = {}

export type Flight = { Home: CFrame, Since: number, SafeSince: number? }

local OVER_BASE = 45 -- studs above the hub: the jet stays this high over someone's base (gate and walls end at 21)
local WALL = 24 -- lower than this inside someone's base = inside, not above
local LOOK_AHEAD = { 0, 0.3, 0.6, 0.9 } -- s of flight
local LANDED_AFTER = 0.8 -- s: the ground right after take-off is not a landing
local STAND = 0.3 -- s on the ground before the flight is over

local falling: { [Player]: Flight } = {}

local function foreignBase(player: Player, pos: Vector3): boolean
	local _, owner = Registry.PlotService.GetPlotAt(pos)
	return owner ~= nil and owner ~= player and not (Registry.CoopService and Registry.CoopService.AreCrew(owner, player))
end

-- Why the player may not be here (text for them) or nil. All bases stand on the hub, its ground is at Y = 0.
local function refusal(player: Player, pos: Vector3, onGround: boolean): string?
	local block = Registry.MapService and Registry.MapService.FlightBlock(pos)
	if block == "vip" then
		return "🛥️ Billionaire Bay has no runway! Only the yacht goes there."
	elseif block == "edge" then
		return "🛫 Nothing out there but clouds. The tower called you back!"
	elseif (onGround or pos.Y < WALL) and foreignBase(player, pos) then
		return "🧱 No landing in other players' bases!"
	end
	return nil
end

function JetFlight.Begin(home: CFrame, now: number): Flight
	return { Home = home, Since = now }
end

-- The lowest height the jet may have here and a moment ahead; nil = land wherever you like.
function JetFlight.KeepUp(player: Player, pos: Vector3, vel: Vector3): number?
	local flat = Vector3.new(vel.X, 0, vel.Z)
	for _, t in LOOK_AHEAD do
		if foreignBase(player, pos + flat * t) then
			return OVER_BASE
		end
	end
	return nil
end

-- "flying", "landed", or "home" + the text: the car has to go back to flight.Home
function JetFlight.Step(flight: Flight, player: Player, pos: Vector3, grounded: boolean, now: number): (string, string?)
	local onGround = grounded and now - flight.Since > LANDED_AFTER
	local why = refusal(player, pos, onGround)
	if why then
		return "home", why
	end
	if not onGround then
		flight.SafeSince = nil
		return "flying"
	end
	flight.SafeSince = flight.SafeSince or now
	return if now - (flight.SafeSince :: number) >= STAND then "landed" else "flying"
end

-- The driver left the jet in the air (or it was taken away from under them).
function JetFlight.Drop(player: Player, flight: Flight)
	falling[player] = JetFlight.Begin(flight.Home, flight.Since) -- a copy: the empty jet still finishes its own flight
end

-- Back at the wheel of the same or a new car before landing: the car goes on with this flight.
function JetFlight.Take(player: Player): Flight?
	local flight = falling[player]
	falling[player] = nil
	return flight
end

function JetFlight.Forget(player: Player)
	falling[player] = nil
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local function standing(char: Model, root: BasePart): boolean
	rayParams.FilterDescendantsInstances = { char }
	return workspace:Raycast(root.Position, Vector3.new(0, -4.5, 0), rayParams) ~= nil
end

function JetFlight.Falling(now: number, notify: (Player, string) -> ())
	for player, flight in falling do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not char or not hum or not root or hum.Health <= 0 then
			falling[player] = nil -- respawns at home anyway
			continue
		end
		local state, why = JetFlight.Step(flight, player, root.Position, standing(char, root), now)
		if state == "home" then
			char:PivotTo(flight.Home + Vector3.new(0, 4, 0))
			root.AssemblyLinearVelocity = Vector3.zero
			notify(player, why :: string)
		end
		if state ~= "flying" then
			falling[player] = nil
		end
	end
end

return JetFlight
