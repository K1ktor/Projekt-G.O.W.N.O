-- Draws the weapon effects of server/WeaponStatus on everybody (bubble, chicken, traffic cone, pancake, slide, lag...) and
-- moves MY body while I have one. Sent as WeaponFx "Status": "On" { Char, Kind, Seconds, Dir, Self }, "Off" { Char, Why }.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local S = require(Shared:WaitForChild("WeaponStatus"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))
local Feel = require(script.Parent:WaitForChild("WeaponFeel"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local Status = {}
local ctx: any
local me = Players.LocalPlayer
local UP = Vector3.new(0, 1, 0)
local ICE = Color3.fromRGB(120, 230, 255)
local PINK = Color3.fromRGB(255, 120, 200)

type Effect = {
	Char: Model, Root: BasePart, Kind: string, Age: number, Seconds: number, Model: any?, Hidden: { any }, HiddenAt: number,
	Mine: boolean, Self: boolean, Dir: Vector3, Feet: number, StartY: number, Hint: any?, EggAt: number, Rising: boolean,
	Spinner: any?, SnapAt: number, LagAt: number, Trail: { { At: number, CFrame: CFrame } },
}
local effects: { [Model]: Effect } = {}
local mine: Effect? = nil
local renderConn: RBXScriptConnection? = nil
local moveConn: RBXScriptConnection? = nil

local HINTS = {
	Bubble = "TAP FAST TO POP IT!",
	Ride = "BUBBLE RIDE! TAP = POP",
	Chicken = "YOU ARE A CHICKEN NOW. JUMP = EGG",
	Cone = "YOU ARE A TRAFFIC CONE. ACT NATURAL",
	Slip = "WHOOPS!",
	Flat = "PANCAKE'D!",
	Lag = "YOUR CONNECTION IS TERRIBLE",
	Cancelled = "CANCELLED! YOU ARE A NOBODY NOW",
}

local function setHidden(e: Effect, value: number)
	for _, d in e.Hidden do
		d.LocalTransparencyModifier = value
	end
end

local function collect(e: Effect)
	table.clear(e.Hidden)
	for _, d in e.Char:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			table.insert(e.Hidden, d)
		end
	end
	e.HiddenAt = e.Age
end

local function bubble(): Part
	local ball = Feel.Part(Enum.PartType.Ball, Vector3.one, CFrame.new(), PINK, 0.6)
	ball.Material = Enum.Material.Glass
	return ball
end

-- a loading wheel over the head, with a percentage that gets nowhere
local function spinner(e: Effect): any
	local gui = Instance.new("BillboardGui")
	gui.Name = "LagSpinner"
	gui.Size = UDim2.fromScale(5, 4)
	gui.StudsOffset = Vector3.new(0, 4.2, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 250
	local ring = Instance.new("Frame")
	ring.BackgroundTransparency = 1
	ring.AnchorPoint = Vector2.new(0.5, 0)
	ring.Position = UDim2.fromScale(0.5, 0)
	ring.Size = UDim2.fromScale(0.52, 0.65)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(0.5 + math.cos(a) * 0.4, 0.5 + math.sin(a) * 0.4)
		dot.Size = UDim2.fromScale(0.18, 0.18)
		dot.BorderSizePixel = 0
		dot.BackgroundColor3 = Color3.new(1, 1, 1)
		dot.BackgroundTransparency = 0.85 - i * 0.12
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = dot
		dot.Parent = ring
	end
	ring.Parent = gui
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.fromScale(0.5, 1)
	label.Size = UDim2.fromScale(1, 0.32)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = ICE
	label.TextStrokeTransparency = 0
	label.Parent = gui
	gui.Adornee = e.Root
	gui.Parent = workspace.CurrentCamera
	return { Gui = gui, Ring = ring, Label = label }
end

-- a see-through copy that stays where somebody was a moment ago
local function afterimage(at: CFrame)
	local ghost = Feel.Part(Enum.PartType.Block, Vector3.new(2, 5, 1), at, ICE, 0.45)
	Feel.Tween(ghost, 0.4, { Transparency = 1, Size = Vector3.new(3, 5.4, 0.1) })
	Debris:AddItem(ghost, 0.45)
end

-- the pancake wears the victim's colours
local function recolor(e: Effect)
	local skin = e.Char:FindFirstChild("Head") :: BasePart?
	local shirt = (e.Char:FindFirstChild("UpperTorso") or e.Char:FindFirstChild("Torso")) :: BasePart?
	for _, p in e.Model:GetDescendants() do
		local source = if p:GetAttribute("Group") == "skin" then skin elseif p:GetAttribute("Group") == "shirt" then shirt else nil
		if source then
			p.Color = source.Color
		end
	end
end

local function popFx(pos: Vector3)
	Sounds.PlayAt("Notify", pos, { Pitch = 0.8, Volume = 1 })
	Sounds.PlayAt("ToyBoing", pos, { Pitch = 1.5, Volume = 0.6 })
	Feel.Impact(pos, 0.5, PINK)
	Feel.Word(pos, "POP!", PINK)
end

local function off(e: Effect, why: string?)
	effects[e.Char] = nil
	if e.Hint then
		e.Hint:Destroy()
	end
	if e.Model then
		e.Model:Destroy()
	end
	if e.Spinner then
		e.Spinner.Gui:Destroy()
	end
	if S.Kinds[e.Kind].Hide then
		-- in first person the camera script keeps my body hidden and wouldn't notice that I showed it
		local head = e.Char:FindFirstChild("Head") :: BasePart?
		local inside = e == mine and head ~= nil and (workspace.CurrentCamera.CFrame.Position - head.Position).Magnitude < 1.2
		setHidden(e, if inside then 1 else 0)
	end
	if e.Root.Parent then
		local pos = e.Root.Position
		if e.Kind == "Bubble" then
			popFx(pos)
		elseif e.Kind == "Chicken" or e.Kind == "Cone" then
			Feel.Impact(pos, 0.45, Color3.new(1, 1, 1))
			Sounds.PlayAt("Whoosh", pos, { Pitch = 1.4 })
			if why == "Hit" and e.Kind == "Chicken" then
				Feel.Word(pos, "CLUCK!", Color3.new(1, 1, 1))
			end
		elseif e.Kind == "Cancelled" then
			Feel.Impact(pos, 0.45, Color3.new(1, 1, 1))
			Feel.Word(pos, "I'M BACK!", Color3.new(1, 1, 1))
		elseif e.Kind == "Lag" then
			Feel.Word(pos, "100%", ICE)
		elseif e.Kind == "Flat" then
			Sounds.PlayAt("ToyBoing", pos, { Pitch = 1.2 })
			Feel.Word(pos, "BOING!")
		end
	end
	if e ~= mine then
		return
	end
	mine = nil
	if moveConn then
		moveConn:Disconnect()
		moveConn = nil
	end
	local hum = e.Char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		if hum.Health > 0 and e.Root.Parent and not e.Char:GetAttribute("Knocked") then
			if e.Kind == "Bubble" or e.Kind == "Slip" then
				Feel.StandUp(hum, e.Root)
			end
		end
	end
end

local function egg(e: Effect)
	local at = e.Root.Position - UP * (e.Feet - 0.6)
	local shell = Feel.Part(Enum.PartType.Ball, Vector3.one * 1.1, CFrame.new(at), Color3.fromRGB(255, 248, 225), 0)
	shell.Material = Enum.Material.SmoothPlastic
	Sounds.PlayAt("HornDuck", at, { Pitch = 1.9, Volume = 0.5, MaxDistance = 70 })
	task.delay(1.6, function()
		Feel.Tween(shell, 0.3, { Transparency = 1, Size = Vector3.one * 0.2 })
		task.wait(0.3)
		shell:Destroy()
	end)
end

local function render(dt: number)
	local any = false
	for char, e in effects do
		any = true
		e.Age += dt
		if not char.Parent or not e.Root.Parent or e.Age > e.Seconds + 1 then -- +1: the server's Off got lost
			off(e)
			continue
		end
		local info = S.Kinds[e.Kind]
		if info.Hide then
			if e.Age - e.HiddenAt > 0.3 then
				collect(e) -- a tool may have come into the hand
			end
			setHidden(e, 1) -- every frame: the camera script writes the same property on my body
		end
		if e.Spinner then
			e.Spinner.Ring.Rotation = math.floor(e.Age * 8) * 45 -- it stutters, of course
			local a = (e.Age % 1.7) / 1.7
			e.Spinner.Label.Text = "BUFFERING " .. math.floor(math.min(99, a * 160)) .. "%"
			if e.Age >= e.SnapAt then
				e.SnapAt += info.Every
				afterimage(e.Root.CFrame)
			end
		end
		local model = e.Model
		if not model then
			continue
		end
		local pos = e.Root.Position
		if e.Kind == "Bubble" then
			local grow = math.min(1, e.Age / 0.2)
			local wobble = math.sin(e.Age * 11) * 0.25
			local late = math.max(0, e.Age - e.Seconds + 0.6) * 3 -- it shivers before it bursts
			model.Size = Vector3.one * (8 * grow + wobble + math.sin(e.Age * 50) * late * 0.2)
			model.CFrame = CFrame.new(pos)
		else
			local v = e.Root.AssemblyLinearVelocity
			local speed = Vector3.new(v.X, 0, v.Z).Magnitude
			local look = e.Root.CFrame.LookVector
			look = Vector3.new(look.X, 0, look.Z)
			look = if look.Magnitude > 0.05 then look.Unit else Vector3.new(0, 0, -1)
			local feet = pos - UP * e.Feet
			local at = CFrame.lookAt(feet, feet + look)
			if e.Kind == "Flat" then
				at *= CFrame.Angles(0, 0, math.sin(e.Age * 30) * 0.12 * math.max(0, 1 - e.Age * 2)) -- it flaps after the splat
			elseif speed > 2 then
				local waddle = math.sin(e.Age * 16)
				at *= CFrame.new(0, math.abs(waddle) * 0.5, 0) * CFrame.Angles(0, 0, waddle * 0.22)
			end
			model.PrimaryPart.CFrame = at
			local rising = v.Y > 25
			if e.Kind == "Chicken" and rising and not e.Rising and e.Age > e.EggAt then
				e.EggAt = e.Age + 0.4
				egg(e)
			end
			e.Rising = rising
		end
	end
	if not any and renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
end

-- my body: velocities every physics step, so nothing has to be anchored and the server keeps out of it
local function move()
	local e = mine
	if not e or not e.Root.Parent then
		return
	end
	local root, info = e.Root, S.Kinds[e.Kind]
	local hum = e.Char:FindFirstChildOfClass("Humanoid")
	if not hum or root.Anchored or e.Char:GetAttribute("Knocked") then
		return
	end
	local v = root.AssemblyLinearVelocity
	if e.Kind == "Bubble" then
		local left = info.Rise + (if e.Self then 6 else 0) - (root.Position.Y - e.StartY)
		local up = math.clamp(left * 2, -6, 13) + math.sin(e.Age * 4) * 1.5
		local flat = if e.Self then hum.MoveDirection * info.Ride else e.Dir * info.Drift
		root.AssemblyLinearVelocity = Vector3.new(flat.X, up, flat.Z)
		root.AssemblyAngularVelocity = if e.Self then Vector3.zero else Vector3.new(math.sin(e.Age * 2) * 1.5, 1.2, math.cos(e.Age * 2.3) * 1.5)
	elseif e.Kind == "Slip" then
		local a = math.clamp(e.Age / e.Seconds, 0, 1)
		local flat = e.Dir * info.Speed * (1 - a * a)
		root.AssemblyLinearVelocity = Vector3.new(flat.X, math.min(v.Y, 20), flat.Z)
		root.AssemblyAngularVelocity = Vector3.new(0, 14 * (1 - a), 0)
	elseif e.Kind == "Lag" then
		local trail = e.Trail
		table.insert(trail, { At = e.Age, CFrame = root.CFrame })
		while #trail > 1 and trail[2].At <= e.Age - info.Back do
			table.remove(trail, 1)
		end
		if e.Age >= e.LagAt then
			e.LagAt += info.Every
			local old = trail[1].CFrame
			if (old.Position - root.Position).Magnitude < 40 then -- further = they were teleported meanwhile
				root.CFrame = CFrame.new(old.Position) * root.CFrame.Rotation
				root.AssemblyLinearVelocity = Vector3.new(0, math.min(v.Y, 0), 0)
			end
			table.clear(trail)
			Sounds.PlayAt("Tick", root.Position, { Pitch = 0.6, Volume = 0.8 })
			Feel.Punch(3, 0.12)
		end
	elseif e.Kind == "Flat" then
		root.AssemblyLinearVelocity = Vector3.new(0, math.min(v.Y, 0), 0)
	end
end

local function begin(e: Effect)
	mine = e
	local hum = e.Char:FindFirstChildOfClass("Humanoid") :: Humanoid
	local text = HINTS[if e.Kind == "Bubble" and e.Self then "Ride" else e.Kind]
	e.Hint = Theme.Label({
		Name = "StatusHint",
		Text = text,
		Font = Theme.FontTitle,
		TextSize = 34,
		TextStrokeTransparency = 0,
		TextColor3 = Theme.Colors.Yellow,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.new(0.9, 0, 0, 80),
		ZIndex = 60,
		Parent = ctx.Gui,
	})
	if e.Kind == "Bubble" or e.Kind == "Slip" then
		hum.PlatformStand = true
	end
	if e.Kind == "Slip" then
		-- feet up, on the back
		local pos = e.Root.Position
		e.Root.CFrame = CFrame.lookAt(pos, pos + e.Dir) * CFrame.Angles(math.rad(80), 0, 0)
	elseif e.Kind == "Flat" then
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end
	if not e.Self and e.Kind ~= "Lag" then
		Feel.Kick(if e.Kind == "Flat" then 1 else 0.4)
	end
	moveConn = moveConn or RunService.Stepped:Connect(move)
end

local function on(data: any)
	local char = data.Char
	local info = S.Kinds[data.Kind]
	if typeof(char) ~= "Instance" or not char.Parent or not info then
		return
	end
	local root = (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Root")) :: BasePart?
	if not root then
		return
	end
	if effects[char] then
		off(effects[char])
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local e: Effect = {
		Char = char, Root = root, Kind = data.Kind, Age = 0, Seconds = data.Seconds, Model = nil, Hidden = {}, HiddenAt = 0,
		Mine = char == me.Character, Self = data.Self == true, Dir = data.Dir or Vector3.zero,
		Feet = if hum and hum.RigType == Enum.HumanoidRigType.R15 then hum.HipHeight + root.Size.Y / 2 elseif hum then 3 else 2.8,
		StartY = root.Position.Y, Hint = nil, EggAt = 0, Rising = false,
		Spinner = nil, SnapAt = 0, LagAt = info.Every or 0, Trail = {},
	}
	effects[char] = e
	if data.Kind == "Bubble" then
		e.Model = bubble()
		Sounds.PlayAt("ToyBoing", root.Position, { Pitch = 0.8, Volume = 0.7 })
	elseif info.Hide then
		local model = ModelLibrary.Weapon("status_" .. string.lower(data.Kind), { anchored = false, origin = root.CFrame })
		if model and model.PrimaryPart then
			for _, p in model:GetDescendants() do
				if p:IsA("BasePart") then
					p.CanQuery = false
				end
			end
			model.PrimaryPart.Anchored = true -- the rest is welded to it
			model.Parent = workspace.CurrentCamera
			e.Model = model
		end
		collect(e)
		if data.Kind == "Flat" then
			recolor(e)
			Feel.Word(root.Position, "SPLAT!")
		elseif data.Kind == "Cancelled" then
			Feel.Impact(root.Position, 0.9, Color3.fromRGB(255, 42, 85))
			Feel.Word(root.Position + UP * 2, "CANCELLED!", Color3.fromRGB(255, 60, 95), 3)
			Sounds.PlayAt("Denied", root.Position, { Pitch = 0.7, Volume = 1 })
		else
			Feel.Impact(root.Position, 0.5, Color3.new(1, 1, 1))
			Sounds.PlayAt("Whoosh", root.Position, { Pitch = 0.8 })
			if data.Kind == "Chicken" then
				Sounds.PlayAt("HornDuck", root.Position, { Pitch = 1.6 })
			end
		end
	elseif data.Kind == "Lag" then
		e.Spinner = spinner(e)
		Sounds.PlayAt("Error", root.Position, { Volume = 0.6 })
	elseif data.Kind == "Slip" then
		Sounds.PlayAt("Skid", root.Position, { Pitch = 1.6, Volume = 0.6, Duration = 0.8 })
		Sounds.PlayAt("HornClown", root.Position, { Volume = 0.4, Pitch = 1.3 })
		Feel.Word(root.Position, "WHOOPS!")
	end
	if e.Mine and hum then
		begin(e)
	end
	renderConn = renderConn or RunService.RenderStepped:Connect(render)
end

function Status.OnFx(kind: string, _attacker: Player?, data: any)
	if type(data) ~= "table" then
		return
	end
	if kind == "On" then
		on(data)
	elseif kind == "Off" and data.Char and effects[data.Char] then
		off(effects[data.Char], data.Why)
	end
end

function Status.Init(c: any)
	ctx = c
	local lastTap = 0
	local function tap()
		if mine and mine.Kind == "Bubble" and mine.Age > 0.25 and os.clock() - lastTap >= S.TapInterval then
			lastTap = os.clock()
			ctx.Fire("WeaponAction", "Status", "Tap")
			if mine.Model then
				Sounds.PlayAt("Tick", mine.Root.Position, { Pitch = 1.4 })
			end
		end
	end
	UserInputService.InputBegan:Connect(function(input)
		if mine and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.ButtonR2) then
			tap()
		end
	end)
end

return Status
