-- Clapback Glove (client): press = slap at once, keep holding = the glove grows, let go = charged slap. Alt = parry.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("ClapbackGlove"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local ClapbackGlove = {}
local kit: any
local me = Players.LocalPlayer
local FULL = T.Levels[3].At
local CYAN = Color3.fromRGB(120, 235, 255)
local GOLD = Color3.fromRGB(255, 220, 70)

local swingReady, lockUntil = 0, 0
local press = 0 -- token: a new press, release or cancel makes older timers do nothing
local chargeFrom: number? = nil -- when the button went down, while charging
local slowed: { Humanoid: Humanoid, From: number, To: number }? = nil

local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end
-- same format as the styles in WeaponFeel
Feel.Styles.ClapbackBack = {
	{ 0.06, { RightShoulder = A(0, 70), Waist = A(-4, 30) } },
	{ 0.13, { RightShoulder = A(10, -75), Waist = A(0, -30) } },
	{ 0.2, { RightShoulder = A(12, -85), Waist = A(0, -34) } },
	{ 0.36, {} },
}
Feel.Styles.ClapbackUp = {
	{ 0.06, { RightShoulder = A(-65, -20), Waist = A(-25, -20) } },
	{ 0.14, { RightShoulder = A(85, 15), Waist = A(16, 20), LeftShoulder = A(-25, 0, -30) } },
	{ 0.26, { RightShoulder = A(95, 15), Waist = A(18, 22), LeftShoulder = A(-25, 0, -30) } },
	{ 0.45, {} },
}
Feel.Styles.ClapbackMiss = { -- arms hang, head down: hit me now
	{ 0.12, { RightShoulder = A(-70), LeftShoulder = A(-10, 0, -10), Waist = A(-24), Neck = A(-25) } },
	{ 0.8, { RightShoulder = A(-75), LeftShoulder = A(-10, 0, -10), Waist = A(-28), Neck = A(-28) } },
	{ 1, {} },
}
local SLAPS = { "SlapLight", "ClapbackBack", "ClapbackUp" }

local function rootOf(char: Model?): BasePart?
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function gloveOf(char: Model?): Tool?
	local tool = char and char:FindFirstChildOfClass("Tool")
	return if tool and tool:GetAttribute("WeaponId") == "clapback_glove" then tool else nil
end

----------------------------------------------------------------------
-- charging: a growing copy of the glove welded over the real one
----------------------------------------------------------------------
type Piece = { Part: BasePart, Real: BasePart, Weld: Weld, Size: Vector3, Offset: CFrame }
type Ghost = { Model: Model, Glow: Highlight, Pieces: { Piece }, Pivot: Vector3, Scale: number, Conn: RBXScriptConnection? }
local charges: { [Model]: Ghost } = {}

local function deflate(ghost: Ghost)
	if ghost.Conn then
		ghost.Conn:Disconnect()
		ghost.Conn = nil
		for _, p in ghost.Pieces do
			p.Real.LocalTransparencyModifier = 0
		end
		ghost.Model:Destroy()
	end
end

local function inflate(tool: Tool): Ghost?
	local handle = tool:FindFirstChild("Handle") :: BasePart?
	if not handle then
		return nil
	end
	local model = Instance.new("Model")
	local cuff = tool:FindFirstChild("CuffRoll") :: BasePart?
	local pieces: { Piece } = {}
	for _, real in tool:GetChildren() do
		local group = real:GetAttribute("Group")
		if real:IsA("BasePart") and (group == "body" or group == "glow") then
			local part = real:Clone()
			for _, c in part:GetChildren() do
				if c:IsA("WeldConstraint") then
					c:Destroy()
				end
			end
			local offset = handle.CFrame:ToObjectSpace(real.CFrame)
			local weld = Instance.new("Weld")
			weld.Part0, weld.Part1, weld.C0 = handle, part, offset
			weld.Parent = part
			part.LocalTransparencyModifier = 0
			real.LocalTransparencyModifier = 1
			part.Parent = model
			table.insert(pieces, { Part = part, Real = real, Weld = weld, Size = real.Size, Offset = offset })
		end
	end
	local glow = Instance.new("Highlight")
	glow.FillTransparency = 1
	glow.OutlineColor = Color3.new(1, 1, 1)
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = model
	model.Parent = workspace.CurrentCamera
	local ghost: Ghost = { Model = model, Glow = glow, Pieces = pieces, Pivot = if cuff then handle.CFrame:PointToObjectSpace(cuff.Position) else Vector3.zero, Scale = 1 }
	-- put away, dropped or destroyed: nothing holds the copy any more
	ghost.Conn = tool.AncestryChanged:Connect(function()
		deflate(ghost)
	end)
	return ghost
end

local function resize(ghost: Ghost, scale: number)
	if math.abs(scale - ghost.Scale) < 0.03 then
		return
	end
	ghost.Scale = scale
	for _, p in ghost.Pieces do
		p.Part.Size = p.Size * scale
		p.Weld.C0 = p.Offset.Rotation + ghost.Pivot + (p.Offset.Position - ghost.Pivot) * scale
	end
end

local function endCharge(char: Model?, keep: number?)
	local ghost = char and charges[char]
	if not char or not ghost then
		return
	end
	charges[char] = nil
	Feel.Hold(char, nil)
	if keep then
		task.delay(keep, deflate, ghost)
	else
		deflate(ghost)
	end
end

local function levelUp(char: Model, ghost: Ghost, level: number, pos: Vector3)
	local color = T.Levels[level].Color
	ghost.Glow.FillColor, ghost.Glow.OutlineColor = color, color
	ghost.Glow.FillTransparency = 0.8 - level * 0.18
	Feel.Impact(pos, 0.1 + level * 0.12, color)
	Sounds.PlayAt("Notify", pos, { Pitch = 0.8 + level * 0.3, NoJitter = true })
	if level == 3 then
		Sounds.PlayAt("WinRare", pos, { Pitch = 1.4, Volume = 0.6 })
	end
	if char == me.Character then
		Feel.Kick(0.1 * level)
	end
end

-- onBar (own glove only) gets the charge every frame; onFizzle when it was held too long
local function startCharge(char: Model, onBar: ((number, Color3) -> ())?, onFizzle: (() -> ())?)
	endCharge(char)
	local tool, root = gloveOf(char), rootOf(char)
	local ghost = tool and inflate(tool)
	if not tool or not root or not ghost then
		return
	end
	charges[char] = ghost
	local pressed = os.clock() - T.HoldDelay
	local limit = if onFizzle then T.MaxHold else T.MaxHold + 1 -- others wait for the server's "Uncharge"
	local level, levelAt, tickAt = 0, 0, 0
	task.spawn(function()
		while charges[char] == ghost and char.Parent and tool.Parent == char do
			local now = os.clock()
			local t = now - pressed
			if t > limit then
				break
			end
			local alpha = math.min(t / FULL, 1)
			local hand = tool:FindFirstChild("Palm") :: BasePart? or root
			if T.LevelAt(t) > level then
				level = T.LevelAt(t)
				levelAt = now
				levelUp(char, ghost, level, hand.Position)
			elseif level < 3 and now > tickAt then
				tickAt = now + 0.13
				Sounds.PlayAt("Tick", hand.Position, { Pitch = 0.8 + alpha * 1.4, NoJitter = true })
			end
			local pop = math.max(0, 1 - (now - levelAt) / 0.15) * 0.25
			local shake = if level == 3 then math.sin(now * 45) * 0.05 else 0
			resize(ghost, 1 + alpha * 0.7 + pop + shake)
			if t > 0.34 then -- the slap animation of the same press is over
				Feel.Hold(char, "WindUp", 0.45 + alpha * 0.55)
			end
			if onBar then
				onBar(alpha, if level > 0 and not T.IsPerfect(t) then T.Levels[level].Color else Color3.new(1, 1, 1))
			end
			task.wait()
		end
		if charges[char] == ghost then
			endCharge(char)
			if onFizzle then
				onFizzle()
			end
		end
	end)
end

----------------------------------------------------------------------
-- effects
----------------------------------------------------------------------
local function label(pos: Vector3, text: string, color: Color3, height: number): (Part, TextLabel)
	local holder = Feel.Part(Enum.PartType.Ball, Vector3.one * 0.1, CFrame.new(pos), color, 1)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(320, height)
	gui.AlwaysOnTop = true
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = color
	t.TextStrokeTransparency = 0
	t.Text = text
	t.Parent = gui
	gui.Parent = holder
	return holder, t
end

-- a word that floats up and fades
local function shout(pos: Vector3, text: string, color: Color3, height: number)
	local holder, t = label(pos, text, color, height)
	Feel.Tween(holder, 0.9, { CFrame = holder.CFrame + Vector3.new(0, 3, 0) })
	Feel.Tween(t, 0.9, { TextTransparency = 1, TextStrokeTransparency = 1 })
	Debris:AddItem(holder, 1)
end

local slaps: { [Model]: { At: number, N: number } } = setmetatable({}, { __mode = "k" }) :: any
local function slapFx(char: Model?)
	local root = rootOf(char)
	if not char or not root then
		return
	end
	local s = slaps[char] or { At = 0, N = 0 }
	slaps[char] = s
	s.N = if os.clock() - s.At < T.ComboWindow then s.N % 3 + 1 else 1
	s.At = os.clock()
	Feel.Play(char, SLAPS[s.N])
	local tool = gloveOf(char)
	Feel.Trail(tool and tool:FindFirstChild("Palm") :: BasePart?, 0.2, T.Color, 2.6)
	Sounds.PlayAt("Swing", root.Position, { Pitch = 0.95 + s.N * 0.12 })
end

local function swingFx(char: Model?, level: number)
	local root = rootOf(char)
	if not char or not root then
		return
	end
	local ghost = charges[char]
	local L = T.Levels[level]
	endCharge(char, 0.4) -- the big glove stays for the swing
	Feel.Play(char, "SlapHeavy")
	local palm = ghost and ghost.Model:FindFirstChild("Palm") :: BasePart?
	Feel.Trail(palm, 0.3, L.Color, 3 + level * 1.5)
	Sounds.PlayAt("Swing", root.Position, { Pitch = 0.95 - level * 0.12, Volume = 0.6 + level * 0.12 })
	if level == 3 then
		Sounds.PlayAt("JumpLaunch", root.Position)
	end
end

local parries: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local parryCount = 0
local function parryFx(char: Model?)
	local root = rootOf(char)
	if not char or not root then
		return
	end
	endCharge(char)
	parryCount += 1
	local token = parryCount
	parries[char] = token
	Feel.Hold(char, "Guard", 1)
	Feel.Flash(char, CYAN, T.ParryWindow)
	local front = root.CFrame * CFrame.new(0, 0.5, -2.4) * CFrame.Angles(0, math.rad(90), 0)
	local shield = Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.15, 3, 3), front, CYAN, 0.35)
	Feel.Tween(shield, T.ParryWindow, { Size = Vector3.new(0.05, 6.5, 6.5), Transparency = 1 })
	Debris:AddItem(shield, T.ParryWindow + 0.05)
	Sounds.PlayAt("Select", root.Position, { Pitch = 1.6 })
	task.delay(T.ParryWindow, function()
		if parries[char] == token then
			parries[char] = nil
			Feel.Hold(char, nil)
			Feel.Play(char, "ClapbackMiss")
		end
	end)
end

local function clapFx(char: Model?, pos: Vector3)
	if char then
		parries[char] = nil
		Feel.Hold(char, nil)
		Feel.Play(char, "SlapHeavy")
	end
	Feel.Impact(pos, 0.8, CYAN)
	Sounds.PlayAt("HeavyHit", pos, { Pitch = 1.7 })
	Sounds.PlayAt("Zap", pos, { Pitch = 1.3, Volume = 0.4 })
	shout(pos + Vector3.new(0, 4, 0), "CLAPBACK!", CYAN, 60)
	if char and char == me.Character then
		lockUntil = 0
		kit.SetCooldown("Alt", 0)
		Feel.HitStop(char, 0.12)
		Feel.Kick(0.5)
		Feel.Punch(-8, 0.3)
	end
end

local flying: { [number]: { Holder: Part, Text: TextLabel } } = {}
local function homeRunFx(attacker: Player?, data: any)
	local root = rootOf(data.Char)
	local from: Vector3 = data.From
	Sounds.PlayAt("HeavyHit", from, { Pitch = 1.8, MaxDistance = 260 }) -- crack of the bat
	Sounds.PlayAt("Boom", from, { Pitch = 1.6, MaxDistance = 260 })
	Feel.Impact(from, 1, T.Levels[3].Color)
	if data.Perfect then
		shout(from + Vector3.new(0, 2, 0), "PERFECT!", GOLD, 54)
		Sounds.PlayAt("Camera", from)
	end
	if attacker == me then
		Feel.HitStop(me.Character, 0.2)
		Feel.Punch(-15, 0.6)
		Feel.Kick(1)
	elseif data.Char and data.Char == me.Character then
		Feel.Punch(15, 1)
	end
	if not root then
		return
	end
	Feel.Trail(root, 1.6, GOLD, 3)
	local holder, text = label(from, "", Color3.new(1, 1, 1), 46)
	local mine = { Holder = holder, Text = text }
	flying[data.Id] = mine
	Debris:AddItem(holder, 6)
	task.spawn(function()
		local started = os.clock()
		while flying[data.Id] == mine and root.Parent and os.clock() - started < 4 do
			local d = root.Position - from
			holder.CFrame = CFrame.new(root.Position + Vector3.new(0, 4.5, 0))
			text.Text = math.floor(Vector3.new(d.X, 0, d.Z).Magnitude * T.MetersPerStud) .. " m"
			task.wait()
		end
	end)
end

local function landedFx(data: any)
	local mine = flying[data.Id]
	flying[data.Id] = nil
	if mine then
		mine.Holder:Destroy()
	end
	local far = data.Meters >= T.HomeRunMeters
	local splat = data.Meters < T.SplatMeters
	local text = if far then "⭐ HOME RUN! " .. data.Meters .. " m ⭐" elseif splat then "SPLAT!" else data.Meters .. " m!"
	local height = if far then 84 else 56
	local holder, words = label(data.Pos + Vector3.new(0, 5, 0), text, if far then GOLD else Color3.new(1, 1, 1), height)
	local gui = words.Parent :: BillboardGui
	gui.Size = UDim2.fromOffset(120, height * 0.4)
	Feel.Tween(gui, 0.18, { Size = UDim2.fromOffset(if far then 420 else 320, height) })
	Debris:AddItem(holder, 2.5)
	Sounds.PlayAt("Land", data.Pos, if splat then { Pitch = 1.8 } else nil)
	if far then
		Feel.Impact(data.Pos, 0.9, GOLD)
		Sounds.PlayAt("WinEpic", data.Pos, { MaxDistance = 300 })
	end
end

----------------------------------------------------------------------
-- own input
----------------------------------------------------------------------
local function freeRoot(): (Model?, BasePart?)
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = rootOf(char)
	if not char or not root or not hum or hum.SeatPart or root.Anchored then
		return nil, nil
	end
	for _, name in { "InViralRun", "InCloudClimb", "OnFerry", "Ascending" } do
		if char:GetAttribute(name) then
			return nil, nil
		end
	end
	return char, root
end

-- Phone and gamepad aim with the middle of the screen, where somebody behind you may stand: slap where the camera looks.
local function slapPoint(root: BasePart, aim: any): Vector3
	if UserInputService.MouseEnabled and not aim.Touch then
		return aim.Position
	end
	return root.Position + workspace.CurrentCamera.CFrame.LookVector * 20
end

-- turn to the target and step into the slap
local function lunge(root: BasePart, target: Vector3, speed: number)
	local flat = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
	if flat.Magnitude < 0.1 then
		return
	end
	root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
	if not me:GetAttribute("CarryingInfluencer") then -- no speed boost for thieves
		Feel.Launch(flat.Unit * speed + Vector3.new(0, root.AssemblyLinearVelocity.Y, 0))
	end
end

local function walkNormal()
	local s = slowed
	slowed = nil
	if s and s.Humanoid.WalkSpeed == s.To then -- somebody else changed it meanwhile: leave it
		s.Humanoid.WalkSpeed = s.From
	end
end

local function stopOwn()
	press += 1
	endCharge(me.Character)
	kit.SetCharge(nil)
	walkNormal()
	chargeFrom = nil
end

local function dropOwn()
	if chargeFrom then
		kit.Send("Drop")
	end
	stopOwn()
end

local function slap(aim: any)
	local _, root = freeRoot()
	if not root then
		return
	end
	swingReady = os.clock() + kit.Def().Cooldown
	local target = slapPoint(root, aim)
	kit.Send("Slap", target)
	slapFx(me.Character)
	lunge(root, target, 42)
end

local function beginCharge()
	local char, root = freeRoot()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or not hum then
		return
	end
	kit.Send("Charge")
	chargeFrom = os.clock() - T.HoldDelay
	local from = hum.WalkSpeed
	hum.WalkSpeed = from * T.WalkMult
	slowed = { Humanoid = hum, From = from, To = hum.WalkSpeed } -- read back: the property is a 32-bit float
	startCharge(char, kit.SetCharge, function()
		dropOwn()
		swingReady = os.clock() + T.Recover
		kit.SetCooldown("Primary", T.Recover)
		Feel.Play(char, "Flinch")
		Sounds.PlayAt("Robbed", root.Position, { Pitch = 1.5 })
		shout(root.Position + Vector3.new(0, 4, 0), "pfff...", Color3.new(1, 1, 1), 40)
	end)
end

function ClapbackGlove.Init(_ctx: any, k: any)
	kit = k
end

function ClapbackGlove.Begin(button: string, aim: any)
	local now = os.clock()
	if now < lockUntil then
		return
	end
	local char = freeRoot()
	if button == "Alt" then
		if char then
			stopOwn()
			lockUntil = now + T.ParryWindow + T.ParryMiss
			kit.SetCooldown("Alt", T.ParryWindow + T.ParryMiss)
			kit.Send("Parry", aim.Position)
			parryFx(char)
		end
		return
	end
	press += 1
	local token = press
	local tool = kit.Tool()
	local wait = swingReady - now
	if wait <= 0 then
		slap(aim)
	elseif wait < T.HoldDelay - 0.03 then -- pressed a bit early: slap as soon as possible
		task.delay(wait, function()
			if kit.CanUse() and kit.Tool() == tool and os.clock() >= swingReady and os.clock() >= lockUntil then
				slap(aim)
			end
		end)
	end
	task.delay(math.max(T.HoldDelay, wait), function()
		if token == press and kit.CanUse() then
			beginCharge()
		end
	end)
end

function ClapbackGlove.End(button: string, aim: any)
	if button ~= "Primary" then
		return
	end
	local char, root = freeRoot()
	local level = if chargeFrom then T.LevelAt(os.clock() - chargeFrom) else 0
	if level > 0 and char and root then
		swingFx(char, level)
		stopOwn()
		local target = slapPoint(root, aim)
		kit.Send("Release", target)
		lunge(root, target, T.Levels[level].Lunge)
		swingReady = os.clock() + T.Recover
		kit.SetCooldown("Primary", T.Recover)
	else
		dropOwn()
	end
end

function ClapbackGlove.Cancel(button: string)
	if button == "Primary" then
		dropOwn()
	end
end

function ClapbackGlove.Unequip()
	stopOwn()
end

-- what the other players do, and the results that only the server knows
function ClapbackGlove.OnFx(kind: string, attacker: Player?, data: any)
	local char = attacker and attacker.Character
	if kind == "Slap" then
		slapFx(char)
	elseif kind == "Charge" and char then
		startCharge(char)
	elseif kind == "Uncharge" then
		endCharge(char)
	elseif kind == "Swing" and T.Levels[data] then
		swingFx(char, data)
	elseif kind == "Parry" then
		parryFx(char)
	elseif kind == "Clap" then
		clapFx(char, data.Pos)
	elseif kind == "HomeRun" then
		homeRunFx(attacker, data)
	elseif kind == "Landed" then
		landedFx(data)
	end
end

return ClapbackGlove
