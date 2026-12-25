-- Duet Swap (server): Shoot = a slow phone frame, whoever it hits swaps places with the shooter.
-- Holo -> Return = leave a hologram and jump back to it within HoloSeconds.
-- Both teleport players, so everything that must travel by itself (loot, gifts, level gates, bases) is refused here.
local Players = game:GetService("Players")
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.DuetSwap)
local Registry = require(script.Parent.Parent.Registry)

local DuetSwap = {}
local kit: any
type Holo = { Char: Model, Position: Vector3, Until: number, Trip: any, Conn: RBXScriptConnection }
local holos: { [Player]: Holo } = {}
local dizzyUntil: { [Player]: number } = {}

local ID = "duet_swap"
local RETRY = 0.4
local ORANGE = Color3.fromRGB(255, 170, 60)

function DuetSwap.Init(k: any)
	kit = k
end

local function call(service: string, fn: string, ...: any): any
	local s = Registry[service]
	if not s or not s[fn] then
		return nil
	end
	local ok, res = pcall(s[fn], ...)
	return if ok then res else true -- a broken check refuses
end

-- the client already shows the shot / hologram: take it back and let it try again after rest seconds
local function refuse(player: Player, button: string, reason: string?, rest: number)
	if reason then
		kit.Notify(player, "🔄 " .. reason, ORANGE)
	end
	kit.FxTo(player, ID, "Refuse", player, { Button = button, Rest = rest })
end

local function hasLoot(player: Player): boolean
	return kit.IsCarrying(player) or player:GetAttribute("CarryingSwellCrate") ~= nil or call("CrateService", "IsCarryingOnFoot", player) == true
end

-- why this player can't be teleported at the moment
local function stuck(player: Player): string?
	local char, hum, root = kit.GetAlive(player)
	if not char then
		return "Not now!"
	elseif hum.SeatPart then
		return "Stand up first!"
	elseif root.Anchored or kit.InSpecialArea(char) then
		return "Not here!"
	end
	local busy = call("HomeService", "BusyReason", player) -- arena battle, tower, yacht, viral run...
	return if type(busy) == "string" then busy elseif busy then "Not now!" else nil
end

local function ownRefusal(player: Player, char: Model, position: Vector3): string?
	if hasLoot(player) then
		return "No duets with loot in your hands!"
	elseif not T.Floor(position, char) then
		return "No duets over the void!"
	end
	return stuck(player)
end

local function moveTo(model: Model, root: BasePart, position: Vector3)
	model:PivotTo(model:GetPivot() + (position - root.Position)) -- only moves: the look direction stays
end

local function rootHeight(char: Model): number
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if hum and root then hum.HipHeight + root.Size.Y / 2 else 2.8 -- dummy
end

local function swapRefusal(player: Player, target: any, mine: Vector3, theirs: Vector3): string?
	local other = target.Player
	if other then
		if (dizzyUntil[other] or 0) > os.clock() then
			return other.DisplayName .. " is still dizzy from the last duet!"
		elseif stuck(other) or player:GetAttribute("VipTrip") ~= other:GetAttribute("VipTrip") or not kit.MayEnter(other, mine) then
			return other.DisplayName .. " can't duet right now!"
		end
	end
	return if kit.MayEnter(player, theirs) then nil else "You can't go there!"
end

local function restartCooldown(player: Player, rest: number)
	kit.ClearCooldown(player, "shoot")
	kit.Cooldown(player, "shoot", rest)
end

-- returns the reason when nothing was swapped
local function land(player: Player, char: Model, weapon: any, target: any, rest: number): string?
	local now, _, root = kit.GetAlive(player)
	if now ~= char or kit.IsKnocked(player) or kit.IsPinned(player) then
		return ""
	end
	local mine, theirs = root.Position, target.Root.Position
	local hit = { Weapon = weapon, Damage = weapon.Damage, Seconds = 1, Power = 0.3, Fling = 0.6 }
	if target.Player and hasLoot(target.Player) then
		kit.Hit(target, player, hit)
		return "No duets with loot, but that hurt!"
	end
	if target.Dummy and target.Dummy.Giant then
		kit.Hit(target, player, hit)
		return "Too big for a duet, but that hurt!"
	end
	local refusal = ownRefusal(player, char, mine) or swapRefusal(player, target, mine, theirs)
	if refusal then
		return refusal
	end
	if target.Player and not kit.Tap(target, player, hit) then
		return "Blocked!"
	end
	local velocity = root.AssemblyLinearVelocity
	local myHeight, theirHeight = rootHeight(char), rootHeight(target.Char)
	local high = (T.Floor(mine, char) or 0) - myHeight >= T.AirHeight
	local long = (theirs - mine).Magnitude >= T.LongRange
	moveTo(char, root, theirs + Vector3.new(0, myHeight - theirHeight, 0))
	moveTo(target.Char, target.Root, mine + Vector3.new(0, theirHeight - myHeight, 0))
	if target.Player then
		dizzyUntil[target.Player] = os.clock() + T.DizzySeconds
	else
		-- the hater pops out of the frame and falls over (and never ends up standing around far from home)
		kit.Hit(target, player, { Weapon = weapon, Damage = 100, Velocity = Vector3.new(0, 50, 0), Power = 0.5 })
	end
	if high or long then
		rest = math.max(0, rest - T.TrickRefund)
		restartCooldown(player, rest)
	end
	kit.Fx(ID, "Swap", player, {
		From = mine,
		To = theirs,
		Victim = target.Char,
		Name = if target.Player then target.Player.DisplayName else "Hater",
		Velocity = velocity,
		Caption = if high then "AIR DUET!" elseif long then "LONG DUET!" else "DUET!",
		Rest = rest,
	})
	return nil
end

local function shoot(who: any, aim: any)
	local player, char, weapon = who.Player, who.Char, who.Weapon
	local head = char:FindFirstChild("Head") :: BasePart?
	if not kit.IsVector(aim) or not head then
		return
	end
	local reason = ownRefusal(player, char, who.Root.Position)
	if reason then
		refuse(player, "Primary", reason, 1)
		return
	end
	if not kit.Cooldown(player, "shoot", weapon.Cooldown) then
		refuse(player, "Primary", nil, RETRY)
		return
	end
	local firedAt = os.clock()
	local pos = head.Position
	local dir = if (aim - pos).Magnitude > 0.5 then (aim - pos).Unit else who.Root.CFrame.LookVector
	local travelled, caught = 0, false
	local params = kit.RayParams(char)
	params.RespectCanCollide = true
	kit.Fx(ID, "Shoot", player, { Origin = pos, Dir = dir }, player)

	local function fizzle(why: string)
		local rest = math.max(0, firedAt + weapon.Cooldown / 2 - os.clock())
		restartCooldown(player, rest)
		if why ~= "" then
			kit.Notify(player, "🔄 " .. why, ORANGE)
		end
		kit.Fx(ID, "Fizzle", player, { Pos = pos, Rest = rest })
	end
	local function hitTarget(target: any)
		local why = land(player, char, weapon, target, firedAt + weapon.Cooldown - os.clock())
		if why then
			fizzle(why)
		end
	end
	local forget = kit.AddProjectile({
		Kind = "duet_frame",
		Owner = player,
		Position = function()
			return pos
		end,
		Remove = function()
			caught = true
		end,
	})
	kit.Stepper(function(dt: number): boolean
		if player.Parent ~= Players then
			return false
		elseif caught then
			fizzle("Somebody caught your duet!")
			return false
		end
		local left = math.min(T.FrameSpeed * dt, weapon.Range - travelled)
		while left > 0 do
			local len = math.min(left, T.HitRadius / 2) -- small steps, so a server hiccup can't jump over anybody
			left -= len
			travelled += len
			local wall = workspace:Raycast(pos, dir * len, params)
			pos = if wall then wall.Position - dir * 0.2 else pos + dir * len
			for _, target in kit.Targets(player, pos, T.HitRadius) do
				if kit.Sees(pos, target) then
					hitTarget(target)
					return false
				end
			end
			if wall then
				local target = kit.TargetFromPart(wall.Instance, player)
				if target then
					hitTarget(target)
				else
					fizzle("")
				end
				return false
			end
		end
		if travelled >= weapon.Range - 0.01 then
			fizzle("")
			return false
		end
		return true
	end, forget)
end

local function dropHolo(player: Player)
	local holo = holos[player]
	if holo then
		holos[player] = nil
		holo.Conn:Disconnect()
	end
end

local function placeHolo(who: any)
	local player, position = who.Player, who.Root.Position
	local reason = ownRefusal(player, who.Char, position)
	if not reason and not kit.MayEnter(player, position) then
		reason = "No holograms in somebody else's base!"
	end
	if reason then
		refuse(player, "Alt", reason, 1)
		return
	end
	if not kit.Cooldown(player, "holo", T.HoloCooldown) then
		refuse(player, "Alt", nil, RETRY)
		return
	end
	dropHolo(player)
	local holo: Holo = {
		Char = who.Char,
		Position = position,
		Until = os.clock() + T.HoloSeconds + 0.3, -- latency slack
		Trip = player:GetAttribute("VipTrip"),
		Conn = who.Tool.Unequipped:Connect(function()
			dropHolo(player)
			kit.Fx(ID, "HoloEnd", player, nil, player)
		end),
	}
	holos[player] = holo
	kit.Fx(ID, "Holo", player, position, player)
	task.delay(T.HoloSeconds + 0.5, function()
		if holos[player] == holo then
			dropHolo(player)
		end
	end)
end

local function returnToHolo(who: any)
	local player, holo = who.Player, holos[who.Player]
	if not holo or holo.Char ~= who.Char or os.clock() > holo.Until then
		kit.FxTo(player, ID, "HoloEnd", player)
		return
	end
	local from = who.Root.Position
	local reason = if hasLoot(player) then "You can't teleport with loot!" else stuck(player)
	if not reason and ((holo.Position - from).Magnitude > T.HoloReach or player:GetAttribute("VipTrip") ~= holo.Trip or not kit.MayEnter(player, holo.Position)) then
		reason = "The hologram is out of reach!"
	end
	if reason then
		kit.Notify(player, "🔄 " .. reason, ORANGE)
		return
	end
	dropHolo(player)
	moveTo(who.Char, who.Root, holo.Position)
	kit.Fx(ID, "Return", player, { From = from, To = holo.Position })
end

function DuetSwap.OnAction(who: any, action: string, payload: any)
	if action == "Shoot" then
		shoot(who, payload)
	elseif action == "Holo" then
		placeHolo(who)
	elseif action == "Return" then
		returnToHolo(who)
	end
end

function DuetSwap.OnLeave(player: Player)
	dropHolo(player)
	dizzyUntil[player] = nil
end

return DuetSwap
