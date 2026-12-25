-- Weapon effects that last a moment: Bubble, Chicken, Cone, Slip, Flat (numbers: Shared/WeaponStatus).
-- The server decides who has one and for how long; every client draws it, the victim's client moves the body
-- (UI/WeaponStatus). One effect at a time per player. Any real hit ends it.
--   Status.Apply(target, attacker?, kind, { Dir?, Self? }) -> boolean     target from kit.Targets, hater dummies too
--   Status.End(player, why?) ; Status.Of(player) -> kind?
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local S = require(ReplicatedStorage.Shared.WeaponStatus)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Status = {}
local kit: any
type State = { Kind: string, Char: Model, Until: number, Taps: number, TapAt: number, Self: boolean, Ok: Vector3?, Next: number }
local states: { [Player]: State } = {}
local immuneUntil: { [Player]: number } = {}

function Status.Of(player: Player): string?
	return states[player] and states[player].Kind
end

function Status.End(player: Player, why: string?)
	local s = states[player]
	if not s then
		return
	end
	states[player] = nil
	if not s.Self then
		immuneUntil[player] = os.clock() + S.Immunity
	end
	s.Char:SetAttribute("StatusBusy", nil)
	s.Char:SetAttribute("StatusKind", nil)
	kit.Fx("Status", "Off", nil, { Char = s.Char, Why = why })
end

local function alive(player: Player, s: State): boolean
	local char, hum, root = kit.GetAlive(player)
	if s.Self and (kit.IsCarrying(player) or player:GetAttribute("CarryingSwellCrate") ~= nil) then
		return false -- loot doesn't leave in a disguise or by air
	end
	return char == s.Char and hum.SeatPart == nil and not root.Anchored and not kit.IsKnocked(player) and not kit.IsPinned(player) and not kit.InSpecialArea(char)
end

local function step(): boolean
	local now = os.clock()
	for player, s in states do
		if now >= s.Until or not alive(player, s) then
			Status.End(player)
		elseif s.Kind == "Bubble" and s.Ok and now >= s.Next then
			-- floating over a base wall or a level gate is not a way in
			s.Next = now + 0.15
			local pos = s.Char:GetPivot().Position
			if kit.MayEnter(player, pos) then
				s.Ok = pos
			else
				local back = (s.Ok :: Vector3) - pos
				Status.End(player, "Wall")
				back = Vector3.new(back.X, 0, back.Z)
				if back.Magnitude > 0.05 then
					kit.Push(player, back.Unit * 30 + Vector3.new(0, 5, 0))
				end
			end
		end
	end
	return next(states) ~= nil
end

-- dummies have no player behind them: show the effect, then they fall over
local function dummy(target: any, attacker: Player?, kind: string, dir: Vector3)
	local d = target.Dummy
	local now = os.clock()
	if d.Down or d.Giant or (d.StatusUntil or 0) > now then
		return
	end
	local seconds = S.Kinds[kind].Seconds
	d.StatusUntil = now + seconds
	if kind == "Slip" then
		kit.Hit(target, attacker, { Damage = 100, Velocity = dir * S.Kinds.Slip.Speed + Vector3.new(0, 12, 0), Power = 0.3 })
		return
	end
	kit.Fx("Status", "On", attacker, { Char = target.Char, Kind = kind, Seconds = seconds })
	local home = target.Root.CFrame
	kit.Stepper(function(): boolean
		local a = (os.clock() - now) / seconds
		if d.Down or not target.Root.Parent then
			return false
		end
		if kind == "Bubble" then
			target.Root.CFrame = home * CFrame.Angles(math.sin(a * 9) * 0.3, a * 3, 0) + Vector3.new(0, S.Kinds.Bubble.Rise * math.min(1, a * 1.6), 0)
		end
		if a >= 1 then
			kit.Hit(target, attacker, { Damage = 100, Velocity = Vector3.new(0, 10, 0), Power = 0.2 })
			return false
		end
		return true
	end, function()
		kit.Fx("Status", "Off", nil, { Char = target.Char })
	end)
end

function Status.Apply(target: any, attacker: Player?, kind: string, opts: { Dir: Vector3?, Self: boolean? }?): boolean
	local info = S.Kinds[kind]
	local dir = opts and opts.Dir or Vector3.zero
	dir = Vector3.new(dir.X, 0, dir.Z)
	dir = if dir.Magnitude > 0.05 then dir.Unit else Vector3.new(0, 0, -1)
	if target.Dummy then
		dummy(target, attacker, kind, dir)
		return true
	end
	local player: Player = target.Player
	local mine = (opts and opts.Self) == true
	local now = os.clock()
	local seconds = if target.State == "thief" then info.ThiefSeconds else info.Seconds
	local s: State = { Kind = kind, Char = target.Char, Until = now + seconds, Taps = 0, TapAt = 0, Self = mine, Ok = nil, Next = 0 }
	if seconds <= 0 or states[player] or (not mine and now < (immuneUntil[player] or 0)) or not alive(player, s) then
		return false
	end
	if kind == "Bubble" and kit.MayEnter(player, target.Root.Position) then
		s.Ok = target.Root.Position
	end
	local idle = next(states) == nil
	states[player] = s
	target.Char:SetAttribute("StatusKind", kind) -- DisguiseService: a disguise pops off
	if info.Busy then
		target.Char:SetAttribute("StatusBusy", true)
	end
	kit.Fx("Status", "On", attacker, { Char = target.Char, Kind = kind, Seconds = seconds, Dir = dir, Self = mine })
	if idle then
		kit.Stepper(step)
	end
	return true
end

function Status.Init(k: any)
	kit = k
	kit.OnBusy(function(player: Player): boolean
		local s = states[player]
		if not s then
			return false
		end
		local info = S.Kinds[s.Kind]
		if info.BreakOnUse then -- asked only when they try to use a weapon
			Status.End(player)
		end
		return info.Busy == true
	end)
	kit.OnHitFilter(function(player: Player)
		Status.End(player, "Hit")
		return nil
	end)
	-- not through OnAction: the victim holds any weapon or none
	Remotes.Event("WeaponAction").OnServerEvent:Connect(function(player: Player, id: any, action: any)
		local s = states[player]
		local now = os.clock()
		if id ~= "Status" or action ~= "Tap" or not s or now - s.TapAt < S.TapInterval then
			return
		end
		local needed = if s.Self then 1 else S.Kinds[s.Kind].Taps
		s.TapAt = now
		s.Taps += 1
		if needed and s.Taps >= needed then
			Status.End(player, "Tap")
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player], immuneUntil[player] = nil, nil
	end)
end

return Status
