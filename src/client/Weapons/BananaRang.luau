-- Banana-rang (client): every client flies its own banana with the shared maths; the thrower catches it with a click.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("BananaRang"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local BananaRang = {}
local ctx: any
local kit: any
local me = Players.LocalPlayer
local readyAt, streak = 0, 0
local tried = false

type Banana = { Model: Model, Flight: any, Cast: (Vector3, Vector3) -> any, Whoosh: number, Home: number, Tool: Instance? }
local bananas: { [Player]: Banana } = {}
local conn: RBXScriptConnection? = nil

function BananaRang.Init(c: any, k: any)
	ctx, kit = c, k
end

-- the banana is in the air, so not in the hand
local function showHeld(tool: Instance?, visible: boolean)
	for _, p in if tool then tool:GetDescendants() else {} do
		if p:IsA("BasePart") then
			p.LocalTransparencyModifier = if visible then 0 else 1
		end
	end
end

local function remove(owner: Player)
	local b = bananas[owner]
	if b then
		bananas[owner] = nil
		b.Model:Destroy()
		showHeld(b.Tool, true)
	end
end

local function step(dt: number)
	for owner, b in bananas do
		local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local f = b.Flight
		if not root or b.Home > 0.6 then -- home for a while and no word from the server: it never flew there
			remove(owner)
			continue
		end
		local pos = T.Step(f, dt, root.Position, b.Cast)
		if f.Back and (pos - root.Position).Magnitude <= T.HandRadius or f.Age > T.MaxFlight then
			b.Home += dt
		end
		b.Model.PrimaryPart.CFrame = CFrame.new(pos) * CFrame.Angles(0.35, -f.Age * 24, 0)
		if f.Age > b.Whoosh then
			b.Whoosh = f.Age + 0.22
			Sounds.PlayAt("Swing", pos, { Pitch = 1.5, Volume = 0.35, MaxDistance = 70 })
		end
		-- my own coming back: the bar fills, click when it is yellow
		local def = kit.Def()
		if owner == me and def and def.Id == "banana_rang" then
			local d = (pos - root.Position).Magnitude
			if f.Back and not tried then
				kit.SetCharge(1 - d / 50, if d <= T.CatchRadius then T.Color else Color3.new(1, 1, 1))
			else
				kit.SetCharge(nil)
			end
		end
	end
	if next(bananas) == nil and conn then
		conn:Disconnect()
		conn = nil
	end
end

local function fly(owner: Player, target: Vector3, thrown: number)
	local char = owner.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not root or (target - root.Position).Magnitude < 1 or Feel.Far(root.Position) then
		return
	end
	remove(owner)
	Feel.Play(char, "Throw", 1.5)
	Sounds.PlayAt("Swing", root.Position, { Pitch = 1.2 + thrown * 0.06 })
	local model = ModelLibrary.Weapon("banana_flying", { anchored = false, origin = root.CFrame })
	if not model or not model.PrimaryPart then
		return
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanQuery = false
		end
	end
	model.PrimaryPart.Anchored = true
	model.Parent = workspace.CurrentCamera
	Feel.Trail(model.PrimaryPart, 2.5, if thrown >= 3 then Color3.fromRGB(255, 90, 60) else T.Color, 2.4)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char :: any, workspace.CurrentCamera }
	params.RespectCanCollide = true
	local function cast(from: Vector3, delta: Vector3): any
		local hit = workspace:Raycast(from, delta, params)
		local body = hit and hit.Instance:FindFirstAncestorOfClass("Model")
		return if hit and not (body and (body:FindFirstChildOfClass("Humanoid") or body.Name == "HaterDummy")) then hit else nil
	end
	local tool = char:FindFirstChildOfClass("Tool")
	showHeld(tool, false)
	bananas[owner] = { Model = model, Flight = T.New(root.Position, target, ctx.Config.Weapons.banana_rang.Range, thrown), Cast = cast, Whoosh = 0.2, Home = 0, Tool = tool }
	conn = conn or RunService.RenderStepped:Connect(step)
end

function BananaRang.Begin(button: string, aim: any)
	local char = me.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if button ~= "Primary" or not char or not root or SpecialArea(char) then
		return
	end
	local b = bananas[me]
	if b then
		if not tried and b.Flight.Back then
			tried = true
			kit.Send("Catch")
			if (b.Flight.Pos - root.Position).Magnitude > T.CatchRadius then
				Feel.Word(root.Position + Vector3.new(0, 3, 0), "TOO EARLY!", Color3.fromRGB(255, 120, 110), 1.6)
			end
		end
		return
	end
	local cooldown = kit.Def().Cooldown
	if os.clock() < readyAt then
		return
	end
	readyAt = os.clock() + cooldown
	kit.SetCooldown("Primary", cooldown)
	tried = false
	kit.Send("Throw", aim.Position)
	fly(me, aim.Position, streak)
end

local function dropStreak()
	streak = 0
	local def = kit.Def()
	if def and def.Id == "banana_rang" then
		kit.SetCharge(nil)
	end
end

function BananaRang.Unequip()
	kit.SetCharge(nil)
end

function BananaRang.OnFx(kind: string, attacker: Player?, data: any)
	if not attacker then
		return
	end
	local root = attacker.Character and attacker.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if kind == "Throw" then
		fly(attacker, data.Target, data.Streak)
	elseif kind == "Catch" then
		remove(attacker)
		Feel.Play(attacker.Character, "Recoil")
		if root then
			Sounds.PlayAt("Coins", root.Position, { Pitch = 0.9 + data.Streak * 0.12, Volume = 0.6 })
			Feel.Word(root.Position + Vector3.new(0, 3, 0), "CATCH x" .. data.Streak .. "!", T.Color, 1.6 + data.Streak * 0.15)
		end
		if attacker == me then
			dropStreak()
			streak = data.Streak
			readyAt = os.clock() + T.CatchCooldown
			kit.SetCooldown("Primary", 0)
			Feel.Punch(4, 0.2)
		end
	elseif kind == "End" then
		remove(attacker)
		if data.Taken then
			Feel.Impact(data.Pos, 0.3, T.Color)
		elseif root then
			Sounds.PlayAt("Hit", root.Position, { Pitch = 1.6, Volume = 0.4 }) -- bonk, it hits your own head
		end
		if attacker == me then
			dropStreak()
		end
	end
end

return BananaRang
