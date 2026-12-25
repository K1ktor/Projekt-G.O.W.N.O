-- Clickbait Trap (server): Place = a FREE CASH button on the ground. Whoever steps on it is held by the jaws until all
-- the ads on their screen are closed (CloseAd, sent by the victim) or the time is up.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local T = require(ReplicatedStorage.Shared.Weapons.ClickbaitTrap)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local ClickbaitTrap = {}
local kit: any
type Trap = { Owner: Player, Weapon: any, Position: Vector3, Model: Model, ArmedAt: number, ExpiresAt: number }
local traps: { Trap } = {} -- oldest first
local ads: { [Player]: { Left: number, At: number } } = {}
local running = false
local UP = Vector3.new(0, 1, 0)

local function remove(trap: Trap)
	local i = table.find(traps, trap)
	if i then
		table.remove(traps, i)
	end
	trap.Model:Destroy()
end

local function trigger(trap: Trap, target: any): boolean
	local w, victim = trap.Weapon, target.Player
	if victim and (kit.IsPinned(victim) or kit.InSpecialArea(target.Char)) then
		return false
	end
	local thief = target.State == "thief"
	local seconds = if thief then T.ThiefSeconds else T.Seconds
	if victim then
		-- pinned first: somebody who can't be held right now doesn't use the trap up
		if not kit.Pin(target, trap.Owner, seconds, "CLICKBAITED!", T.Color) then
			return false
		end
		local count = if thief then T.ThiefAds else T.Ads
		ads[victim] = { Left = count, At = 0 }
		kit.FxTo(victim, w.Id, "Ads", trap.Owner, { Count = count, Seconds = seconds })
		kit.Notify(victim, "🪤 You fell for " .. trap.Owner.DisplayName .. "'s clickbait!", Color3.fromRGB(255, 90, 90))
		kit.Notify(trap.Owner, "🪤 " .. victim.DisplayName .. " clicked your bait!", Color3.fromRGB(255, 230, 60))
	end
	kit.Tap(target, trap.Owner, { Weapon = w, Damage = w.Damage, Power = 0.4, Unblockable = true })
	local i = table.find(traps, trap)
	if i then
		table.remove(traps, i)
	end
	kit.Fx(w.Id, "Snap", trap.Owner, { Model = trap.Model, Pos = trap.Position })
	if target.Dummy then
		seconds = 1.5
		task.delay(0.6, kit.Hit, target, trap.Owner, { Weapon = w, Damage = 100, Power = 0.3, Velocity = UP * 35 })
	end
	local model = trap.Model
	local started = os.clock()
	kit.Stepper(function(): boolean -- the jaws let go together with the pin
		return os.clock() - started < seconds and (victim == nil or kit.IsPinned(victim))
	end, function()
		if victim then
			ads[victim] = nil
			if victim.Parent then
				kit.FxTo(victim, w.Id, "Free", nil)
			end
		end
		model:Destroy()
	end)
	return true
end

local function watch()
	if running then
		return
	end
	running = true
	local wait = 0
	kit.Stepper(function(dt: number): boolean
		wait += dt
		if wait < 0.1 then
			return true
		end
		wait = 0
		local now = os.clock()
		for _, trap in table.clone(traps) do
			if now >= trap.ExpiresAt or not trap.Model.Parent then
				remove(trap)
			elseif now >= trap.ArmedAt then
				for _, target in kit.Targets(trap.Owner, trap.Position + UP * 2.5, 5) do
					local d = target.Root.Position - trap.Position
					local hum = target.Char:FindFirstChildOfClass("Humanoid")
					if d.Y > -1 and d.Y < 6 and Vector3.new(d.X, 0, d.Z).Magnitude <= T.Reach and not (hum and hum.SeatPart) and trigger(trap, target) then
						break
					end
				end
			end
		end
		return #traps > 0
	end, function()
		running = false
	end)
end

local function place(who: any, aim: Vector3)
	local player, w, root = who.Player, who.Weapon, who.Root
	local head = who.Char:FindFirstChild("Head") :: BasePart?
	local function refuse(text: string)
		kit.Notify(player, text, Color3.fromRGB(255, 90, 90))
		kit.FxTo(player, w.Id, "Refuse", player)
	end
	if not head or kit.VehicleOf(who.Humanoid) or kit.InSpecialArea(who.Char) then
		return refuse("You can't put a trap here!")
	end
	-- aim point, at most Range away on the flat, and never behind a wall
	local flat = Vector3.new(aim.X - root.Position.X, 0, aim.Z - root.Position.Z)
	if flat.Magnitude > w.Range then
		flat = flat.Unit * w.Range
	end
	local spot = Vector3.new(root.Position.X + flat.X, math.clamp(aim.Y, root.Position.Y - 8, root.Position.Y + 6), root.Position.Z + flat.Z)
	local params = kit.RayParams(who.Char)
	params.RespectCanCollide = true
	local exclude = params.FilterDescendantsInstances
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	local seen = workspace:Raycast(head.Position, spot - head.Position, params)
	local above = if seen then seen.Position + seen.Normal * 0.4 else spot
	local ground = workspace:Raycast(above + UP * 0.5, UP * -14, params)
	if not ground or ground.Normal.Y < 0.8 or not ground.Instance.Anchored or kit.GetBarrel(ground.Instance) or kit.VehicleFromPart(ground.Instance) then
		return refuse("Place the trap on flat ground!")
	elseif not kit.MayEnter(player, ground.Position) then
		return refuse("You can't put traps in someone else's base!")
	elseif not kit.Cooldown(player, "trap", w.Cooldown) then
		return
	end
	local look = if flat.Magnitude > 0.1 then flat.Unit else root.CFrame.LookVector
	local model = kit.BuildModel("clickbait_trap_placed", true, CFrame.lookAt(ground.Position, ground.Position + Vector3.new(look.X, 0, look.Z)))
	if not model then
		return
	end
	model.Name = "ClickbaitTrap"
	local mine = {}
	for _, trap in traps do
		if trap.Owner == player then
			table.insert(mine, trap)
		end
	end
	if #mine >= T.MaxPlaced then
		remove(mine[1])
	end
	local now = os.clock()
	table.insert(traps, { Owner = player, Weapon = w, Position = ground.Position, Model = model, ArmedAt = now + T.ArmSeconds, ExpiresAt = now + T.Lifetime })
	kit.Fx(w.Id, "Placed", player, { Pos = ground.Position })
	watch()
end

function ClickbaitTrap.OnAction(who: any, action: string, payload: any)
	if action == "Place" and kit.IsVector(payload) then
		place(who, payload)
	end
end

function ClickbaitTrap.OnLeave(player: Player)
	ads[player] = nil
	for _, trap in table.clone(traps) do
		if trap.Owner == player then
			remove(trap)
		end
	end
end

function ClickbaitTrap.Init(k: any)
	kit = k
	-- not through OnAction: the victim is stuck and holds anything or nothing
	Remotes.Event("WeaponAction").OnServerEvent:Connect(function(player: Player, id: any, action: any)
		local mine = ads[player]
		local now = os.clock()
		if id ~= "clickbait_trap" or action ~= "CloseAd" or not mine or now - mine.At < T.AdInterval then
			return
		end
		mine.At = now
		mine.Left -= 1
		if mine.Left <= 0 then
			ads[player] = nil
			kit.Unpin(player)
		end
	end)
end

return ClickbaitTrap
