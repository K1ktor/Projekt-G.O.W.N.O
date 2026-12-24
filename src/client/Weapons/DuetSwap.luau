-- Duet Swap (client): the shooter's frame, clapper and hologram start on the press. The server decides who swaps.
-- Every client draws the frames itself (the server sends only the start), so nothing in flight is replicated.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("DuetSwap"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Feel = require(UI:WaitForChild("WeaponFeel"))
local Theme = require(UI:WaitForChild("Theme"))

local DuetSwap = {}
local ctx: any
local kit: any
local me = Players.LocalPlayer
local shotReady, holoReady, returnAt, hintAt = 0, 0, 0, 0

type Frame = { Model: Model, Pos: Vector3, Dir: Vector3, Left: number, Offset: Vector3, Age: number, StopAge: number?, Params: RaycastParams }
local frames: { [Player]: Frame } = {}
local frameConn: RBXScriptConnection? = nil
type Holo = { Model: Model, Char: Model }
local holos: { [Player]: Holo } = {}

local LOST = { "WHERE AM I?!", "HUH?!", "WAIT, WHAT?", "WHO DID THAT?!" }
local WAIT_FOR_SERVER = 0.6 -- a frame that touched something hangs in the air until the server answers

local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end

function DuetSwap.Init(c: any, k: any)
	ctx, kit = c, k
	-- same format as WeaponFeel's own styles
	Feel.Styles.DuetClap = {
		{ 0.05, { RightShoulder = A(26), RightElbow = A(24), Waist = A(8, -12), LeftShoulder = A(95, 0, 20) } },
		{ 0.11, { RightShoulder = A(-8), Waist = A(-10, 10), LeftShoulder = A(70, 0, 40) } },
		{ 0.24, { RightShoulder = A(-6), Waist = A(-8, 8), LeftShoulder = A(65, 0, 35) } },
		{ 0.42, {} },
	}
	Feel.Styles.DuetDizzy = {
		{ 0.1, { Waist = A(-10, 0, 24), Neck = A(0, 40, -20), LeftShoulder = A(20, 0, -70), RightShoulder = A(0, -50) } },
		{ 0.25, { Waist = A(12, 0, -26), Neck = A(0, -40, 20), LeftShoulder = A(50, 0, -40), RightShoulder = A(20, 40) } },
		{ 0.4, { Waist = A(-8, 0, 18), Neck = A(0, 30, -15), LeftShoulder = A(20, 0, -60) } },
		{ 0.6, {} },
	}
	Feel.Styles.DuetPose = {
		{ 0.07, { LeftShoulder = A(165, 0, -25), Waist = A(6, 18, 10), Neck = A(0, -10, 12) } },
		{ 0.28, { LeftShoulder = A(165, 0, -25), Waist = A(6, 18, 10), Neck = A(0, -10, 12) } },
		{ 0.45, {} },
	}
end

local function rootOf(player: Player?): BasePart?
	local char = player and player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function far(pos: Vector3): boolean
	return (workspace.CurrentCamera.CFrame.Position - pos).Magnitude > T.SeeDistance
end

-- my bar only while the Duet Swap is in my hand
local function showCooldown(button: string, readyAt: number)
	local def = kit.Def()
	if def and def.Module == "DuetSwap" then
		kit.SetCooldown(button, math.max(0, readyAt - os.clock()))
	end
end

----------------------------------------------------------------------
-- effects
----------------------------------------------------------------------
-- three stuttering zaps
local function glitchSound(pos: Vector3)
	for i, pitch in { 1.8, 0.8, 1.4 } do
		task.delay((i - 1) * 0.06, Sounds.PlayAt, "Zap", pos, { Pitch = pitch, Volume = 0.5, Duration = 0.15 })
	end
end

-- somebody appears / disappears here: a column of flying pixels
local function pixels(pos: Vector3, colorA: Color3, colorB: Color3)
	local column = Feel.Part(Enum.PartType.Block, Vector3.new(3.4, 6, 3.4), CFrame.new(pos), Color3.new(1, 1, 1), 0.2)
	Feel.Tween(column, 0.22, { Size = Vector3.new(0.2, 12, 0.2), Transparency = 1 })
	Debris:AddItem(column, 0.3)
	for i = 1, 12 do
		local size = math.random(4, 11) / 10
		local at = CFrame.new(pos + Vector3.new(math.random(-15, 15) / 10, math.random(-25, 25) / 10, math.random(-15, 15) / 10))
		local pixel = Feel.Part(Enum.PartType.Block, Vector3.one * size, at, if i % 2 == 0 then colorA else colorB, 0)
		local slide = Vector3.new(math.random(-40, 40) / 10, math.random(0, 30) / 10, math.random(-40, 40) / 10)
		Feel.Tween(pixel, 0.3 + math.random() * 0.25, { CFrame = at + slide, Size = Vector3.one * 0.1 })
		Debris:AddItem(pixel, 0.55)
	end
end

local function caption(pos: Vector3, text: string, color: Color3)
	local anchor = Feel.Part(Enum.PartType.Block, Vector3.one * 0.1, CFrame.new(pos + Vector3.new(0, 4.5, 0)), color, 1)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(8, 2)
	gui.MaxDistance = 220
	gui.AlwaysOnTop = true
	gui.Parent = anchor
	Theme.Label({ Text = text, TextScaled = true, Font = Theme.FontTitle, TextColor3 = color, TextStrokeTransparency = 0, Size = UDim2.fromScale(1, 1), Parent = gui })
	Feel.Tween(anchor, 1, { CFrame = anchor.CFrame + Vector3.new(0, 2.5, 0) })
	Debris:AddItem(anchor, 1.1)
end

local function link(from: Vector3, to: Vector3, colorA: Color3, colorB: Color3)
	local mid = (from + to) / 2
	for _, half in { { from, colorA }, { to, colorB } } do
		local d = mid - half[1]
		if d.Magnitude > 0.5 then
			local cf = CFrame.lookAt(half[1] + d / 2, mid)
			local beam = Feel.Part(Enum.PartType.Block, Vector3.new(0.7, 0.7, d.Magnitude), cf, half[2], 0.1)
			Feel.Tween(beam, 0.5, { Size = Vector3.new(0.05, 0.05, d.Magnitude), Transparency = 0.6 })
			Debris:AddItem(beam, 0.5)
		end
	end
end

-- the screen becomes a duet for a moment: shooter on the left, victim on the right
local function splitScreen(left: string, right: string, text: string)
	local holder = Theme.new("Frame", { Name = "DuetSplit", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 88, Parent = ctx.Gui })
	for i, half in { { left, T.Teal }, { right, T.Pink } } do
		local side = i - 1
		local panel = Theme.new("Frame", {
			BackgroundColor3 = half[2],
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Position = UDim2.fromScale(side * 0.5, 0),
			Size = UDim2.fromScale(0.5, 1),
			ZIndex = 88,
			Parent = holder,
		})
		Theme.Label({ Text = half[1], TextSize = 34, TextStrokeTransparency = 0, Position = UDim2.fromScale(0, 0.68), Size = UDim2.new(1, 0, 0, 44), ZIndex = 89, Parent = panel })
		task.delay(0.12, Feel.Tween, panel, 0.35, { Position = UDim2.fromScale(side * 1.5 - 0.5, 0) })
	end
	local label = Theme.Label({
		Text = text,
		TextSize = 72,
		Font = Theme.FontTitle,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.new(1, 0, 0, 90),
		Rotation = -5,
		ZIndex = 89,
		Parent = holder,
	})
	Feel.Tween(label, 0.8, { Rotation = 4, TextTransparency = 0.2 })
	Debris:AddItem(holder, 0.85)
end

-- the open stick of the clapper snaps shut and opens again
local function clap(char: Model?)
	local tool = char and char:FindFirstChildOfClass("Tool")
	local handle = tool and tool:FindFirstChild("Handle") :: BasePart?
	if not tool or not handle then
		return
	end
	local hinge = CFrame.new(T.ClapHinge)
	for _, p in tool:GetChildren() do
		if p.Name == "ClapOpen" and p:IsA("BasePart") then
			-- setting the CFrame of a part on a WeldConstraint would drag the whole character: use a Weld and turn its C0
			local weld = p:FindFirstChildOfClass("Weld")
			if not weld then
				weld = Instance.new("Weld")
				weld.Part0, weld.Part1 = handle, p
				weld.C0 = handle.CFrame:ToObjectSpace(p.CFrame)
				local old = p:FindFirstChildOfClass("WeldConstraint")
				if old then
					old:Destroy()
				end
				weld.Parent = p
				p:SetAttribute("Open", weld.C0)
			end
			local open: CFrame = p:GetAttribute("Open")
			weld.C0 = hinge * A(0, 0, -T.ClapAngle) * hinge:Inverse() * open
			task.delay(0.22, Feel.Tween, weld, 0.15, { C0 = open })
		end
	end
end

----------------------------------------------------------------------
-- frames in flight
----------------------------------------------------------------------
local function removeFrame(owner: Player)
	local f = frames[owner]
	if f then
		frames[owner] = nil
		f.Model:Destroy()
	end
end

-- the duet falls apart: both halves drop
local function failFx(pos: Vector3)
	for i, color in { T.Teal, T.Pink } do
		local s = i * 2 - 3
		local at = CFrame.new(pos + Vector3.new(s * 0.7, 0, 0))
		local half = Feel.Part(Enum.PartType.Block, Vector3.new(1.2, 3.6, 0.3), at, color, 0.1)
		Feel.Tween(half, 0.45, { CFrame = (at + Vector3.new(s * 1.5, -3, 0)) * A(0, 0, -s * 80), Transparency = 1 })
		Debris:AddItem(half, 0.5)
	end
	caption(pos - Vector3.new(0, 3, 0), "0 VIEWS", Color3.fromRGB(205, 210, 225))
	Sounds.PlayAt("Robbed", pos, { Volume = 0.35, MaxDistance = 90 })
end

local function stepFrames(dt: number)
	for owner, f in frames do
		f.Age += dt
		if f.StopAge then
			if f.Age > f.StopAge then
				removeFrame(owner)
				if owner == me then -- no answer: the server never saw the shot
					shotReady = 0
					showCooldown("Primary", 0)
				end
				continue
			end
		else
			local len = math.min(T.FrameSpeed * dt, f.Left)
			local hit = workspace:Raycast(f.Pos, f.Dir * len, f.Params)
			f.Pos = if hit then hit.Position else f.Pos + f.Dir * len
			f.Left -= len
			if hit or f.Left <= 0 then
				f.StopAge = f.Age + WAIT_FOR_SERVER
			end
		end
		local jitter = if f.StopAge then Vector3.new(math.random(-3, 3), math.random(-3, 3), 0) / 10 else Vector3.zero
		local pos = f.Pos + f.Offset * math.max(0, 1 - f.Age / 0.2) + jitter
		f.Model.PrimaryPart.CFrame = CFrame.lookAt(pos, pos + f.Dir) * A(0, 0, math.sin(f.Age * 9) * 7)
	end
	if next(frames) == nil and frameConn then
		frameConn:Disconnect()
		frameConn = nil
	end
end

local function launch(owner: Player, origin: Vector3, dir: Vector3)
	if far(origin) then
		return
	end
	local char = owner.Character
	Feel.Play(char, "DuetClap")
	clap(char)
	Sounds.PlayAt("Camera", origin, { Volume = 0.8, Pitch = 1.2 })
	Sounds.PlayAt("DroneLaunch", origin)
	removeFrame(owner)
	local model = ModelLibrary.Weapon("duet_frame", { anchored = false, origin = CFrame.lookAt(origin, origin + dir) })
	if not model or not model.PrimaryPart then
		return
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanQuery = false
		end
	end
	model.PrimaryPart.Anchored = true -- the rest is welded to it
	model.Parent = workspace.CurrentCamera
	local hum = Sounds.Attach("SupplyHum", model.PrimaryPart, { Pitch = 1.9, Volume = 0.7, MaxDistance = 90 }) -- you can hear it coming
	if hum then
		hum:Play()
	end
	for name, color in { TealSide = T.Teal, PinkSide = T.Pink } do
		Feel.Trail(model:FindFirstChild(name), 1.6, color, 3)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char :: any, workspace.CurrentCamera }
	params.RespectCanCollide = true
	local muzzle = kit.Muzzle(char and char:FindFirstChildOfClass("Tool"))
	frames[owner] = { Model = model, Pos = origin, Dir = dir, Left = ctx.Config.Weapons.duet_swap.Range, Offset = if muzzle then muzzle - origin else Vector3.zero, Age = 0, Params = params }
	frameConn = frameConn or RunService.RenderStepped:Connect(stepFrames)
end

----------------------------------------------------------------------
-- hologram
----------------------------------------------------------------------
local ARM = { RightUpperArm = true, RightLowerArm = true, RightHand = true, ["Right Arm"] = true }

-- a frozen blue copy of the character
local function ghost(char: Model): (Model?, { BasePart })
	local archivable = char.Archivable
	char.Archivable = true
	local model = char:Clone()
	char.Archivable = archivable
	local parts = {}
	if not model then
		return nil, parts
	end
	for _, d in model:GetDescendants() do
		if d:FindFirstAncestorOfClass("Tool") or d:IsA("Tool") then
			continue
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			d.CastShadow = false
			d.Material = Enum.Material.Neon
			d.Color = T.Blue
			if d:IsA("MeshPart") then
				d.TextureID = ""
			end
			if d:FindFirstChildWhichIsA("WrapLayer") then
				d.Transparency = 1 -- layered clothes lose their shape without the wrap
			elseif d.Transparency < 1 then
				d.Transparency = 0.5
				table.insert(parts, d)
			end
		elseif d:IsA("SpecialMesh") then
			d.TextureId = ""
		elseif not d:IsA("Decal") and not d:IsA("Accoutrement") then
			d:Destroy() -- scripts, joints, humanoid, clothes, labels
		end
	end
	local tool = model:FindFirstChildOfClass("Tool")
	if tool then
		tool:Destroy()
	end
	return model, parts
end

local function endHolo(owner: Player)
	local holo = holos[owner]
	if not holo then
		return
	end
	holos[owner] = nil
	holo.Model:Destroy()
	if owner == me then
		kit.SetCharge(nil)
		showCooldown("Alt", holoReady)
	end
end

local function startHolo(owner: Player, pos: Vector3)
	endHolo(owner)
	if far(pos) then
		return
	end
	local char, root = owner.Character, rootOf(owner)
	Feel.Play(char, "DuetPose")
	Sounds.PlayAt("FreezeZap", pos)
	if not char or not root then
		return
	end
	local model, parts = ghost(char)
	if not model then
		return
	end
	local home: { [BasePart]: CFrame } = {}
	for _, p in parts do
		home[p] = p.CFrame + (pos - root.Position) -- the server's position, not where I see them
	end
	local arm = model:FindFirstChild("RightUpperArm") or model:FindFirstChild("Right Arm") :: BasePart?
	local shoulder = if arm and home[arm] then home[arm] * CFrame.new(0, arm.Size.Y / 2, 0) else nil
	local turn = root.CFrame.Rotation
	local sign = Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.2, 5, 5), CFrame.new(pos - Vector3.new(0, 2.8, 0)) * A(0, 0, 90), T.Blue, 0.5)
	sign.Parent = model
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(5, 1.4)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
	gui.MaxDistance = 150
	gui.Parent = sign
	local label = Theme.Label({ Text = "", TextScaled = true, TextColor3 = T.Blue, TextStrokeTransparency = 0, Size = UDim2.fromScale(1, 1), Parent = gui })
	model.Parent = workspace.CurrentCamera
	local holo: Holo = { Model = model, Char = char }
	holos[owner] = holo

	-- 10 frames a second on purpose: looks like bad reception and costs nothing
	task.spawn(function()
		local untilAt, tick = os.clock() + T.HoloSeconds, 0
		while holos[owner] == holo and os.clock() < untilAt and owner.Character == char do
			tick += 1
			local left = untilAt - os.clock()
			label.Text = "BRB " .. math.ceil(left)
			local glitch = math.random() < 0.3
			local shade = if left < 1.5 and tick % 2 == 0 then 0.85 else 0.5
			for p, cf in home do
				p.Transparency = shade
				if shoulder and ARM[p.Name] then
					local swing = A(0, 0, if tick % 4 < 2 then 125 else 165)
					p.CFrame = CFrame.new(shoulder.Position) * turn * swing * shoulder:ToObjectSpace(cf)
				else
					p.CFrame = if glitch and math.random() < 0.4 then cf + turn.RightVector * (math.random(-6, 6) / 10) else cf
				end
			end
			if owner == me then
				kit.SetCharge(left / T.HoloSeconds, T.Blue)
			end
			task.wait(0.1)
		end
		if holos[owner] == holo then
			pixels(pos, T.Blue, Color3.new(1, 1, 1))
			endHolo(owner)
		end
	end)
end

----------------------------------------------------------------------
-- input
----------------------------------------------------------------------
local function refusedHere(char: Model, root: BasePart): boolean
	local hint = nil
	if me:GetAttribute("CarryingInfluencer") ~= nil or me:GetAttribute("CarryingSwellCrate") ~= nil then
		hint = "No duets with loot in your hands!"
	elseif not T.Floor(root.Position, char) then
		hint = "No duets over the void!"
	else
		return false
	end
	if os.clock() > hintAt then
		hintAt = os.clock() + 1
		ctx.Toast("🔄 " .. hint, Theme.Colors.Orange)
		Sounds.Play("Error")
	end
	return true
end

function DuetSwap.Begin(button: string, aim: any)
	local char, root = me.Character, rootOf(me)
	if not char or not root then
		return
	end
	local now = os.clock()
	if button == "Alt" then
		if holos[me] then
			if now > returnAt then
				returnAt = now + 0.5
				kit.Send("Return")
				pixels(root.Position, T.Blue, Color3.new(1, 1, 1))
				glitchSound(root.Position)
			end
		elseif now >= holoReady and not refusedHere(char, root) then
			holoReady = now + T.HoloCooldown
			kit.Send("Holo")
			startHolo(me, root.Position)
		end
		return
	end
	if now < shotReady or refusedHere(char, root) then
		return
	end
	shotReady = now + kit.Def().Cooldown
	showCooldown("Primary", shotReady)
	kit.Send("Shoot", aim.Position)
	launch(me, aim.Origin, aim.Direction)
	Feel.Kick(0.2)
	Feel.Punch(5, 0.2)
end

function DuetSwap.Unequip()
	endHolo(me)
end

----------------------------------------------------------------------
-- news from the server
----------------------------------------------------------------------
local function swapFx(attacker: Player, data: any)
	local from, to, victim = data.From, data.To, data.Victim
	if far(from) and far(to) then
		return
	end
	pixels(from, T.Teal, T.Pink)
	pixels(to, T.Pink, T.Teal)
	link(from, to, T.Teal, T.Pink)
	glitchSound(from)
	glitchSound(to)
	caption(from, LOST[math.random(#LOST)], T.Pink)
	caption(to, data.Caption, T.Teal)
	if typeof(victim) == "Instance" and victim:IsA("Model") then
		Feel.Flash(victim, T.Pink, 0.5)
		Feel.Play(victim, "DuetDizzy")
	end
	Feel.Flash(attacker.Character, T.Teal, 0.5)
	local mine = attacker == me
	if mine or (victim and victim == me.Character) then
		splitScreen(attacker.DisplayName, data.Name, data.Caption)
		Sounds.Play("Announce", { Pitch = 1.4 })
		Feel.Punch(if mine then -10 else 14, 0.4)
		Feel.Kick(if mine then 0.3 else 0.8)
		-- the shooter flies on, the victim starts from a standstill (and drops, when the shooter was in the air)
		Feel.Launch(if mine then data.Velocity else Vector3.zero)
	end
end

function DuetSwap.OnFx(kind: string, attacker: Player?, data: any)
	if not attacker then
		return
	end
	if kind == "Shoot" then
		launch(attacker, data.Origin, data.Dir)
	elseif kind == "Swap" or kind == "Fizzle" then
		removeFrame(attacker)
		if attacker == me then
			shotReady = os.clock() + data.Rest
			showCooldown("Primary", shotReady)
		end
		if kind == "Swap" then
			swapFx(attacker, data)
		elseif not far(data.Pos) then
			failFx(data.Pos)
		end
	elseif kind == "Refuse" then
		local ready = os.clock() + data.Rest
		if data.Button == "Primary" then
			removeFrame(me)
			shotReady = ready
			showCooldown("Primary", ready)
		else
			holoReady = ready
			endHolo(me)
		end
		Sounds.Play("Error")
	elseif kind == "Holo" then
		startHolo(attacker, data)
	elseif kind == "HoloEnd" then
		endHolo(attacker)
	elseif kind == "Return" then
		endHolo(attacker)
		if far(data.From) and far(data.To) then
			return
		end
		if attacker ~= me then
			pixels(data.From, T.Blue, Color3.new(1, 1, 1)) -- mine started on the press
			glitchSound(data.From)
		end
		pixels(data.To, T.Blue, Color3.new(1, 1, 1))
		glitchSound(data.To)
		link(data.From, data.To, T.Blue, Color3.new(1, 1, 1))
		caption(data.To, "I'M BACK!", T.Blue)
		Feel.Flash(attacker.Character, T.Blue, 0.4)
		if attacker == me then
			Feel.Launch(Vector3.zero) -- also saves you from a fall
			Feel.Punch(-8, 0.3)
		end
	end
end

return DuetSwap
