-- Clout Vacuum (client): swirling cone, things flying into the nozzle, shots that bounce, recoil.
-- Everything that moves (cones, fly-ins, shots) runs in one Heartbeat that exists only while there is something to move.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("CloutVacuum"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local CloutVacuum = {}
local kit: any
local me = Players.LocalPlayer
local WHITE = Color3.new(1, 1, 1)
local STREAKS = 14
local SEE = 250 -- studs from the camera

type Cone = { Char: Model, Tool: Tool, Parts: { BasePart }, T: number, Hum: Sound? }
type FlyIn = { Model: Model, From: Vector3, Tool: Tool, Kind: string, T: number }
type Shot = { Owner: Player?, Model: Model, Kind: string, Pos: Vector3, Velocity: Vector3, Offset: Vector3, T: number, Bounces: number, Dropped: boolean, Params: RaycastParams }
local cones: { [Model]: Cone } = {}
local flyIns: { FlyIn } = {}
local shots: { Shot } = {}
local stepConn: RBXScriptConnection? = nil

local items: { string } = {} -- my tank
local sucking = false
local aimDir = Vector3.new(0, 0, -1)
local sendAt, rumbleAt = 0, 0
local shotReady, dropReady, pluggedUntil = 0, 0, 0
local pressed = 0
local tankConn: RBXScriptConnection? = nil
local slowed: { Humanoid: Humanoid, Normal: number, Mine: number }? = nil

function CloutVacuum.Init(_ctx: any, k: any)
	kit = k
end

local function near(pos: Vector3): boolean
	return (workspace.CurrentCamera.CFrame.Position - pos).Magnitude < SEE
end

local function toolOf(char: Model?): Tool?
	local tool = char and char:FindFirstChildOfClass("Tool")
	return if tool and tool:GetAttribute("WeaponId") == "clout_vacuum" then tool else nil
end

local function rootOf(char: Model?): BasePart?
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function blocked(char: Model): boolean
	for _, name in { "InViralRun", "InCloudClimb", "OnFerry", "Ascending", "Pinned" } do
		if char:GetAttribute(name) then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- models
----------------------------------------------------------------------
local function ghost(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
		end
	end
	model.Parent = workspace.CurrentCamera
end

local function itemModel(kind: string, at: Vector3): Model?
	local model = ModelLibrary.Weapon(T.Items[kind].Model, { origin = CFrame.new(at) })
	if model then
		ghost(model)
	end
	return model
end

-- a copy of the real barrel / tree / lamp that is being swallowed
local function copyProp(prop: any): Model?
	if typeof(prop) ~= "Instance" or not prop.Parent then
		return nil
	end
	local model = Instance.new("Model")
	local copy = prop:Clone()
	if not copy then
		return nil
	end
	copy.Parent = model
	ghost(model)
	return model
end

----------------------------------------------------------------------
-- the shared step
----------------------------------------------------------------------
local function stopCone(char: Model)
	local cone = cones[char]
	if not cone then
		return
	end
	cones[char] = nil
	for _, p in cone.Parts do
		p:Destroy()
	end
	if cone.Hum then
		cone.Hum:Destroy()
	end
end

local function stepCone(cone: Cone, dt: number)
	local root, nozzle = rootOf(cone.Char), kit.Muzzle(cone.Tool)
	if not root or not nozzle or not cone.Char.Parent or cone.Tool.Parent ~= cone.Char then
		stopCone(cone.Char)
		return
	end
	cone.T += dt
	local dir = if cone.Char == me.Character then aimDir else root.CFrame.LookVector
	local grow = math.min(1, cone.T / 0.15)
	local axis = CFrame.lookAt(nozzle, nozzle + dir)
	for i, p in cone.Parts do
		local phase = (cone.T * 1.7 + i / STREAKS) % 1 -- 0 = far end, 1 = in the nozzle
		local dist = T.Range * grow * (1 - phase)
		local a = i * 2.4 + phase * 7
		local r = 0.4 + dist * T.ConeTan * 0.8
		p.Size = Vector3.new(0.12, 0.12 + dist * 0.012, 1 + dist * 0.12)
		p.CFrame = axis * CFrame.new(math.cos(a) * r, math.sin(a) * r, -dist) * CFrame.Angles(0, 0, a) * CFrame.Angles(0, -0.45, 0)
		p.Transparency = 0.25 + 0.7 * (1 - phase)
	end
	local _, commas = string.gsub(cone.Tool:GetAttribute("Tank") or "", ",", "")
	if cone.Hum then
		-- a full tank chokes
		cone.Hum.PlaybackSpeed = if commas + 1 >= T.TankSize then 0.9 + math.sin(cone.T * 30) * 0.25 else 1.5 + math.min(cone.T, 1.2)
	end
	-- somebody is sucking at me: feel it even when they are behind me
	local mine = rootOf(me.Character)
	if mine and cone.Char ~= me.Character and os.clock() >= rumbleAt and T.InCone(root.Position, dir, mine.Position) then
		rumbleAt = os.clock() + 0.4
		Feel.Kick(0.35)
		Sounds.PlayAt("Whoosh", mine.Position, { Volume = 0.35, Pitch = 0.7 })
	end
end

local function stepFlyIn(f: FlyIn, dt: number): boolean
	f.T += dt / 0.28
	local nozzle = kit.Muzzle(f.Tool)
	if f.T >= 1 or not nozzle or not f.Tool.Parent then
		f.Model:Destroy()
		if nozzle then
			Sounds.PlayAt("Notify", nozzle, { Pitch = 0.8 + 0.25 * #string.split(f.Tool:GetAttribute("Tank") or "", ",") })
			Feel.Impact(nozzle, 0.12, T.Items[f.Kind].Color)
			if f.Tool == kit.Tool() then
				Feel.Kick(0.35)
			end
		end
		return false
	end
	local a = f.T * f.T -- faster and faster
	f.Model:ScaleTo(1 - 0.85 * a)
	f.Model:PivotTo(CFrame.new(f.From:Lerp(nozzle, a) + Vector3.new(0, math.sin(f.T * math.pi) * 2, 0)) * CFrame.Angles(f.T * 6, f.T * 9, 0))
	return true
end

local function stepShot(s: Shot, dt: number): boolean
	s.T += dt
	if s.T > T.ShotLife or s.Bounces > 3 then
		Feel.Impact(s.Pos, 0.1, WHITE)
		return false
	end
	s.Velocity -= Vector3.new(0, T.ShotGravity * dt, 0)
	local move = s.Velocity * dt
	local hit = workspace:Raycast(s.Pos, move, s.Params)
	if hit then
		if s.Kind == "barrel" and not s.Dropped then
			return false -- the server's explosion takes over
		end
		s.Bounces += 1
		s.Pos = hit.Position + hit.Normal * 0.3
		s.Velocity = (s.Velocity - hit.Normal * 2 * s.Velocity:Dot(hit.Normal)) * 0.5
		s.Offset = Vector3.zero
		Sounds.PlayAt(if s.Kind == "duck" then "Notify" else "Hit", s.Pos, { Volume = 0.4, Pitch = if s.Kind == "duck" then 1.9 else 1.3 })
		Feel.Impact(s.Pos, 0.1, T.Items[s.Kind].Color)
	else
		s.Pos += move
	end
	-- starts at the nozzle, slides onto the server's line (from the head)
	s.Model:PivotTo(CFrame.new(s.Pos + s.Offset * math.max(0, 1 - s.T / 0.2)) * CFrame.Angles(s.T * -11, s.T * 5, 0))
	return true
end

local function stopSucking()
	sucking = false
	local char = me.Character
	if char and cones[char] then
		stopCone(char)
		Feel.Hold(char, nil)
	end
end

local function step(dt: number)
	local myHum = sucking and me.Character and me.Character:FindFirstChildOfClass("Humanoid")
	if myHum and (myHum.SeatPart or blocked(me.Character :: Model)) then
		stopSucking()
	end
	for _, cone in cones do
		stepCone(cone, dt)
	end
	for i = #flyIns, 1, -1 do
		if not stepFlyIn(flyIns[i], dt) then
			table.remove(flyIns, i)
		end
	end
	for i = #shots, 1, -1 do
		if not stepShot(shots[i], dt) then
			shots[i].Model:Destroy()
			table.remove(shots, i)
		end
	end
	if sucking then
		local aim = kit.Aim(T.Range)
		aimDir = T.SuckDir(aim.Direction)
		local now = os.clock()
		if now >= sendAt then
			sendAt = now + T.SendEvery
			kit.Send("Suck", aim.Position)
		end
		if now >= rumbleAt then
			rumbleAt = now + 0.15
			Feel.Kick(0.28)
		end
	end
	if stepConn and not sucking and not next(cones) and #flyIns == 0 and #shots == 0 then
		stepConn:Disconnect()
		stepConn = nil
	end
end

local function wake()
	stepConn = stepConn or RunService.Heartbeat:Connect(step)
end

----------------------------------------------------------------------
-- effects, the same for me and the others
----------------------------------------------------------------------
local function suckFx(char: Model?)
	local tool = toolOf(char)
	if not char or not tool then
		return
	end
	stopCone(char)
	local parts = {}
	for i = 1, STREAKS do
		parts[i] = Feel.Part(Enum.PartType.Block, Vector3.one * 0.1, CFrame.new(0, -500, 0), if i % 3 == 0 then T.Color else Color3.fromRGB(190, 245, 255), 1)
	end
	local handle = tool:FindFirstChild("Handle")
	local hum = handle and Sounds.Attach("Engine", handle, { Volume = 0.3, Pitch = 1.5 })
	if hum then
		hum:Play()
	end
	cones[char] = { Char = char, Tool = tool, Parts = parts, T = 0, Hum = hum }
	Feel.Hold(char, "Brace", 1)
	wake()
end

local function suckEndFx(char: Model?)
	if char and cones[char] then
		stopCone(char)
		Feel.Hold(char, nil)
	end
end

local function throwModel(owner: Player?, char: Model, kind: string, origin: Vector3, velocity: Vector3, offset: Vector3, dropped: boolean)
	local model = itemModel(kind, origin + offset)
	if not model then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, workspace.CurrentCamera, workspace:FindFirstChild("CombatFX") }
	params.RespectCanCollide = true
	Feel.Trail(model.PrimaryPart, 1, T.Items[kind].Color, 2)
	table.insert(shots, { Owner = owner, Model = model, Kind = kind, Pos = origin, Velocity = velocity, Offset = offset, T = if dropped then T.ShotLife - 0.9 else 0, Bounces = 0, Dropped = dropped, Params = params })
	wake()
end

local function shotFx(owner: Player?, char: Model?, kind: string, origin: Vector3, dir: Vector3)
	if not char or not near(origin) then
		return
	end
	local muzzle = kit.Muzzle(toolOf(char)) or origin
	Feel.Play(char, "RecoilHeavy")
	Feel.Impact(muzzle, 0.3, T.Items[kind].Color)
	Sounds.PlayAt("ConfettiShot", muzzle, { Pitch = T.Items[kind].Pitch })
	if kind ~= "rocket" then -- the rocket itself comes from the server
		throwModel(owner, char, kind, origin, T.ShotVelocity(dir), muzzle - origin, false)
	end
end

local function puffFx(char: Model?, dir: Vector3)
	local muzzle = kit.Muzzle(toolOf(char))
	if not muzzle or not near(muzzle) then
		return
	end
	Feel.Play(char, "Recoil")
	Sounds.PlayAt("StealGrab", muzzle)
	for i = 1, 3 do
		local ring = Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.3, 1, 1), CFrame.lookAt(muzzle, muzzle + dir) * CFrame.Angles(0, math.rad(90), 0), WHITE, 0.3)
		Feel.Tween(ring, 0.18 + i * 0.07, { CFrame = ring.CFrame + dir * i * 3.5, Size = Vector3.new(0.1, 2 + i * 2, 2 + i * 2), Transparency = 1 })
		Debris:AddItem(ring, 0.6)
	end
end

local function dropFx(owner: Player?, char: Model?, kinds: { string })
	local muzzle = kit.Muzzle(toolOf(char))
	local root = rootOf(char)
	if not char or not root or not muzzle or not near(muzzle) then
		return
	end
	Sounds.PlayAt("StealGrab", muzzle, { Pitch = 0.7 })
	for i, kind in kinds do
		local dir = root.CFrame.LookVector * 14 + root.CFrame.RightVector * (i - 2) * 9 + Vector3.new(0, 16, 0)
		throwModel(owner, char, kind, muzzle, dir, Vector3.zero, true)
	end
end

----------------------------------------------------------------------
-- my own vacuum
----------------------------------------------------------------------
-- WalkSpeed is changed here and not on the server: base bonuses, stealing, the crown... write it there,
-- and whatever they write wins over this.
local function setSlow(on: boolean)
	if slowed and (not on or slowed.Humanoid.WalkSpeed ~= slowed.Mine) then
		if slowed.Humanoid.WalkSpeed == slowed.Mine then
			slowed.Humanoid.WalkSpeed = slowed.Normal
		end
		slowed = nil
	end
	local hum = me.Character and me.Character:FindFirstChildOfClass("Humanoid")
	if on and not slowed and hum then
		slowed = { Humanoid = hum, Normal = hum.WalkSpeed, Mine = hum.WalkSpeed * T.FullSlow }
		hum.WalkSpeed = hum.WalkSpeed * T.FullSlow
		slowed.Mine = hum.WalkSpeed -- as the property rounds it
	end
end

local function showItems()
	local last = T.Items[items[#items]]
	kit.SetCharge(if last then #items / T.TankSize else nil, last and last.Color)
	setSlow(#items >= T.TankSize)
end

local function syncItems()
	if not tankConn then
		return -- put away since
	end
	local tool = kit.Tool()
	local tank = tool and tool:GetAttribute("Tank") or ""
	items = if tank == "" then {} else string.split(tank, ",")
	showItems()
end

local function recoil(dir: Vector3, strength: number)
	local char = me.Character
	local root = rootOf(char)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.SeatPart then
		return
	end
	local v = root.AssemblyLinearVelocity
	Feel.Launch(Vector3.new(v.X, math.max(v.Y, 0), v.Z) + Vector3.new(-dir.X * T.Recoil, 8 + math.max(0, -dir.Y) * T.RecoilUp, -dir.Z * T.Recoil) * strength)
end

local function shoot(aim: any)
	shotReady = os.clock() + kit.Def().Cooldown
	kit.SetCooldown("Primary", kit.Def().Cooldown)
	kit.Send("Fire", aim.Position)
	local kind = table.remove(items)
	if kind then
		shotFx(me, me.Character, kind, aim.Origin, aim.Direction)
		showItems()
		Feel.Kick(0.7)
		Feel.Punch(6, 0.25)
		recoil(aim.Direction, 1)
		task.delay(0.7, syncItems) -- in case the server refused
	else
		puffFx(me.Character, aim.Direction)
		Feel.Kick(0.2)
		recoil(aim.Direction, 0.35)
	end
end

function CloutVacuum.Begin(button: string, _aim: any)
	local char = me.Character
	if not char or blocked(char) then
		return
	end
	if button == "Alt" then
		if #items > 0 and os.clock() >= dropReady then
			dropReady = os.clock() + 0.5
			kit.Send("Drop")
			dropFx(me, char, items)
			items = {}
			showItems()
		end
		return
	end
	pressed += 1
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum and not hum.SeatPart then
		sucking, sendAt = true, 0
		suckFx(char)
		Feel.Punch(-4, 0.3)
	end
end

function CloutVacuum.End(button: string, aim: any)
	local char = me.Character
	if button ~= "Primary" then
		return
	end
	stopSucking()
	if not char or blocked(char) then
		return
	end
	local wait = shotReady - os.clock()
	if os.clock() < pluggedUntil then
		kit.Send("Fire", aim.Position) -- somebody is in the nozzle: this only aims the spit
	elseif wait <= 0 then
		shoot(aim)
	elseif wait < 0.35 then -- a bit early: goes off as soon as it can
		kit.Send("Stop")
		local press = pressed
		task.delay(wait, function()
			if press == pressed and kit.CanUse() and kit.Def().Id == "clout_vacuum" then
				shoot(kit.Aim(T.Range))
			end
		end)
	else
		kit.Send("Stop")
	end
end

function CloutVacuum.Cancel(button: string)
	if button == "Primary" then
		pressed += 1
		stopSucking()
		kit.Send("Stop")
	end
end

function CloutVacuum.Equip(tool: Tool)
	tankConn = tool:GetAttributeChangedSignal("Tank"):Connect(syncItems)
	syncItems()
end

function CloutVacuum.Unequip()
	pressed += 1
	stopSucking()
	if tankConn then
		tankConn:Disconnect()
		tankConn = nil
	end
	items = {}
	showItems()
end

----------------------------------------------------------------------
-- from the server
----------------------------------------------------------------------
function CloutVacuum.OnFx(kind: string, attacker: Player?, data: any)
	local char = attacker and attacker.Character
	local root = rootOf(char)
	if kind == "End" then
		-- the server's shot is over: remove the closest one of this shooter
		local best, bestDistance = nil, 40
		for i, s in shots do
			local d = (s.Pos - data.At).Magnitude
			if s.Owner == attacker and d < bestDistance then
				best, bestDistance = i, d
			end
		end
		local shot = best and shots[best]
		if shot and data.Hit and shot.Kind ~= "barrel" then
			-- bonk: junk hops off their head
			shot.Pos, shot.Offset, shot.Bounces = data.At, Vector3.zero, 2
			shot.Velocity = Vector3.new(-shot.Velocity.X * 0.12, 38, -shot.Velocity.Z * 0.12)
		elseif shot then
			shot.Model:Destroy()
			table.remove(shots, best)
		end
		return
	end
	if not char or not root or not near(root.Position) then
		return
	end
	if kind == "Suck" then
		suckFx(char)
	elseif kind == "SuckEnd" then
		suckEndFx(char)
	elseif kind == "Grab" then
		local tool = toolOf(char)
		local model = copyProp(data.Prop) or itemModel(data.Kind, data.From)
		if tool and model then
			table.insert(flyIns, { Model = model, From = data.From, Tool = tool, Kind = data.Kind, T = 0 })
			wake()
		end
	elseif kind == "Shot" then
		shotFx(attacker, char, data.Kind, data.Origin, data.Dir)
	elseif kind == "Puff" then
		puffFx(char, root.CFrame.LookVector)
	elseif kind == "Drop" then
		dropFx(attacker, char, data)
	elseif kind == "Swallow" then
		Sounds.PlayAt("Whoosh", root.Position, { Pitch = 0.6, Volume = 0.8 })
		if attacker == me then
			pluggedUntil = os.clock() + T.HoldTime + 0.2
			Feel.Kick(0.5)
		elseif data == me.Character then
			Feel.Kick(0.6)
			Feel.Punch(12, T.HoldTime)
		end
	elseif kind == "Spit" then
		Feel.Play(char, "RecoilHeavy")
		Sounds.PlayAt("MegaphoneBlast", root.Position, { Pitch = 0.75 }) -- a burp
		local muzzle = kit.Muzzle(toolOf(char))
		if muzzle then
			Feel.Impact(muzzle, 0.7, T.Color)
		end
		if attacker == me then
			pluggedUntil = 0
			Feel.Punch(8, 0.3)
			recoil(data, 1)
		end
	end
end

return CloutVacuum
