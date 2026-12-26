-- RoastShow: everything in the world at the ROAST PIT, drawn by each client for itself (state from RoastService, places,
-- models and texts from Shared/RoastPlan): both fighters, their lines and reactions in speech bubbles, the judge duck,
-- the ducklings on the bench, "BURNED! +4" over whoever got it.
-- Nothing exists while the camera is further than SEEN. Without a battle Toaster Tony stands around and the judge naps.
-- Settings "Effects": Off = no fire.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("RoastPlan"))
local Retinue = require(Shared:WaitForChild("Retinue"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Models = Shared:WaitForChild("Models")
local ModelLibrary = require(Models:WaitForChild("ModelLibrary"))
local ModelSpec = require(Models:WaitForChild("ModelSpec"))
local SpeechBubble = require(script.Parent.SpeechBubble)

local RoastShow = {}

local SEEN = 260 -- studs from the camera to the stage
local HIT = 1.6 -- s into a line until the victim takes it
local JUMP = 0.9 -- s of the reaction
local TAU = math.pi * 2

type Figure = { Model: Model, Root: BasePart, Height: number, Home: CFrame, From: number }

local folder: Folder
local fighters: { [string]: Figure } = {}
local drawn: { [string]: string } = {} -- side -> picture that stands there
local judge: Figure? = nil
local ducklings: { Figure } = {}
local bubbles: { [string]: SpeechBubble.Bubble } = {} -- A, B, Judge
local pop: BillboardGui
local popText: TextLabel
local popAt = -math.huge
local scene = "" -- phase + its start: the texts of a phase are shown once
local landed = false
local fire: Fire? = nil
local frame = 0

local mutationColor: { [string]: Color3 } = {}
for _, m in Config.Mutations do
	mutationColor[m.Name] = m.Color
end

local function build(spec: any, height: number, home: CFrame, name: string, tint: Color3?): Figure
	local model = ModelSpec.Build(spec, { name = name, origin = home })
	ModelSpec.Rig(model, tint)
	model.Parent = folder
	return { Model = model, Root = model.PrimaryPart :: BasePart, Height = height, Home = home, From = os.clock() }
end

-- picture = "npc:<id>" or one Retinue entry
local function buildFighter(side: string, picture: string): Figure?
	local id = string.match(picture, "^npc:(.+)$")
	local home = Plan.Spot(side)
	if id then
		local m = Plan.Models[id]
		return if m then build(m.Spec, m.Height, home, "RoastFighter") else nil
	end
	local entry = Retinue.Decode(picture, 1)[1]
	if not entry then
		return nil
	end
	local spec, height = Retinue.FigureSpec(ModelLibrary.InfluencerSpec(entry.Id, entry.Wear), Config.Roast.Scale)
	return build(spec, height, home, "RoastFighter", mutationColor[entry.Mutation])
end

local function speak(who: string, text: string)
	local fig = if who == "Judge" then judge else fighters[who]
	if fig then
		SpeechBubble.Show(bubbles[who], text, fig.Root, Vector3.new(0, fig.Height + 0.6, 0), 0)
	end
end

local function hush()
	for _, b in bubbles do
		if b.Gui.Enabled then
			SpeechBubble.Hide(b)
		end
	end
end

local function dropFire()
	if fire then
		fire:Destroy()
		fire = nil
	end
end

local function remove(side: string)
	local fig = fighters[side]
	if fig then
		SpeechBubble.Hide(bubbles[side])
		dropFire()
		pop.Enabled = false
		pop.Adornee = nil :: any
		fig.Model:Destroy()
	end
	fighters[side], drawn[side] = nil, nil
end

local function clear()
	hush()
	remove("A")
	remove("B")
	if judge then
		judge.Model:Destroy()
		judge = nil
	end
	for _, d in ducklings do
		d.Model:Destroy()
	end
	table.clear(ducklings)
	scene = ""
end

local function show(fig: Figure, text: string, color: Color3, now: number)
	popText.Text = text
	popText.TextColor3 = color
	pop.StudsOffsetWorldSpace = Vector3.new(0, fig.Height * 0.55, 0)
	pop.Adornee = fig.Root
	pop.Enabled = true
	popAt = now
end

----------------------------------------------------------------------
-- What they say
----------------------------------------------------------------------
local function enter(s: any)
	hush()
	dropFire()
	landed = false
	local seed = s.Seed + s.Round * 7
	if s.Phase == "Intro" then
		speak("Judge", Plan.Pick(Plan.JudgeLines.Start, seed))
	elseif s.Phase == "Pick" and s.Round == Config.Roast.Rounds then
		speak("Judge", Plan.Pick(Plan.JudgeLines.Last, seed))
	elseif s.Phase == "SayA" or s.Phase == "SayB" then
		local side = string.sub(s.Phase, 4)
		local line = Plan.Lines[s[side].Line]
		if line then
			speak(side, line.Text)
		end
	elseif s.Phase == "Score" then
		local a, b = s.A.Gain, s.B.Gain
		speak("Judge", Plan.Pick(if a > b then Plan.JudgeLines.A elseif b > a then Plan.JudgeLines.B else Plan.JudgeLines.Draw, seed))
	elseif s.Phase == "End" then
		speak("Judge", Plan.Pick(Plan.JudgeLines.End, seed))
		for i, side in Plan.Sides do
			local list = if s.Winner == "Draw" then Plan.DrawLines elseif s.Winner == side then Plan.WinLines else Plan.LoseLines
			speak(side, Plan.Pick(list, seed + i))
		end
	end
end

-- the line hits: reaction, points, noise
local function land(s: any, side: string, now: number)
	local victim = fighters[Plan.Other(side)]
	local kind, gain = s[side].Kind, s[side].Gain
	local label = Plan.Labels[kind]
	if not victim or not label then
		return
	end
	SpeechBubble.Hide(bubbles[side])
	speak(Plan.Other(side), Plan.Pick(Plan.Reactions[kind], s.Seed + s[side].Line))
	show(victim, `{label.Text} +{gain}`, label.Color, now)
	if kind == "Crit" then
		Sounds.PlayAt("BattleCrit", victim.Root, { Volume = 0.6 })
		Sounds.PlayAt("HornDuck", Plan.Judge.Position, { Volume = 0.35 })
		if Players.LocalPlayer:GetAttribute("FxQuality") ~= "Off" then
			local f = Instance.new("Fire")
			f.Size = 9
			f.Heat = 12
			f.Parent = victim.Root
			fire = f
		end
	elseif kind == "Ok" then
		Sounds.PlayAt("NpcBonk", victim.Root, { Volume = 0.6 })
	else
		Sounds.PlayAt("MountSqueak", victim.Root, { Volume = 0.5 })
	end
end

----------------------------------------------------------------------
-- How they move
----------------------------------------------------------------------
local function pose(side: string, s: any, now: number): CFrame
	local t = now - s.StartAt
	local idle = CFrame.new(0, math.abs(math.sin(now * 2.2 + (if side == "A" then 0 else 1.3))) * 0.12, 0)
	if s.Phase == "SayA" or s.Phase == "SayB" then
		if string.sub(s.Phase, 4) == side then
			if t < HIT then -- talking with the whole body
				return CFrame.new(0, math.abs(math.sin(t * 13)) * 0.35, -0.5) * CFrame.Angles(-0.2, math.sin(t * 6) * 0.12, math.sin(t * 9) * 0.08)
			end
			return idle
		end
		local k = math.clamp((t - HIT) / JUMP, 0, 1)
		if k <= 0 or k >= 1 then
			return idle
		end
		local kind = s[side == "A" and "B" or "A"].Kind
		local up = math.sin(k * math.pi)
		if kind == "Crit" then -- thrown up, once around
			return CFrame.new(0, up * 3.2, up * 0.8) * CFrame.Angles(0, k * TAU, up * 0.4)
		elseif kind == "Ok" then
			return CFrame.new(math.sin(t * 45) * 0.18 * (1 - k), 0, up * 0.5) * CFrame.Angles(up * 0.25, 0, 0)
		end
		return CFrame.Angles(0, 0, up * 0.3) -- a tired tilt
	elseif s.Phase == "End" then
		if s.Winner == side or s.Winner == "Draw" then
			return CFrame.new(0, math.abs(math.sin(t * 5)) * 1.8, 0) * CFrame.Angles(0, if s.Winner == side then t * 4 else math.sin(t * 5) * 0.4, 0)
		end
		-- falls over like a board, gets up again
		local down = math.clamp(t / 0.4, 0, 1) - math.clamp((t - 3.5) / 0.6, 0, 1)
		return CFrame.new(0, 0.6 * down, 0) * CFrame.Angles(1.45 * down, 0, 0)
	end
	return idle
end

local function move(now: number, s: any)
	for side, f in fighters do
		-- a new one drops out of the sky
		local age = os.clock() - f.From
		local fall = if string.sub(drawn[side], 1, 4) == "npc:" and s.Phase == "Idle" then 0 else 50 * math.max(0, 1 - age / 0.5) ^ 2
		f.Root.CFrame = f.Home * CFrame.new(0, fall, 0) * pose(side, s, now)
	end
	if judge then
		local nap = s.Phase == "Idle"
		local tilt = if nap then CFrame.Angles(-0.35 + math.sin(now * 1.2) * 0.06, 0, 0.12) else CFrame.Angles(math.sin(now * 3) * 0.05, math.sin(now * 0.9) * 0.5, 0)
		judge.Root.CFrame = judge.Home * tilt
	end
	local side = if s.Phase == "SayA" then "A" elseif s.Phase == "SayB" then "B" else nil
	local power = if s.Phase == "End" then 1.3 elseif landed and side then (if s[side].Kind == "Crit" then 1.4 elseif s[side].Kind == "Ok" then 0.6 else 0) else 0
	for i, d in ducklings do
		local hop = math.abs(math.sin(now * 8 + i * 1.1)) * power
		-- they look at whoever talks
		local turn = if side == "A" then -0.5 elseif side == "B" then 0.5 else math.sin(now * 0.7 + i) * 0.25
		d.Root.CFrame = d.Home * CFrame.new(0, hop, 0) * CFrame.Angles(0, turn, 0)
	end
	if pop.Enabled then
		local t = now - popAt
		if t > 1.8 then
			pop.Enabled = false
			pop.Adornee = nil :: any
		else
			local size = 0.6 + 0.4 * math.min(1, t / 0.15)
			pop.Size = UDim2.fromScale(9 * size, 2 * size)
			popText.TextTransparency = math.clamp((t - 1.3) / 0.5, 0, 1)
			popText.TextStrokeTransparency = popText.TextTransparency
		end
	end
end

-- every frame. s = { Phase, StartAt, Seed, Round, Winner, A = { Picture, Line, Gain, Kind }, B = { ... } }
function RoastShow.Update(now: number, s: any)
	local camera = workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - Plan.Stage.Position).Magnitude > SEEN then
		if judge then
			clear()
		end
		return
	end
	frame += 1
	if s.Phase == "Idle" and judge and frame % 4 ~= 0 then
		return -- they only breathe
	end
	if not judge then
		judge = build(Plan.Models.judge.Spec, Plan.Models.judge.Height, Plan.Judge, "RoastJudge")
		for i = 1, Plan.Ducklings do
			ducklings[i] = build(Plan.Models.duckling.Spec, Plan.Models.duckling.Height, Plan.DucklingSpot(i), "Duckling")
		end
	end
	for _, side in Plan.Sides do
		local want = s[side].Picture
		if not want and side == "B" then
			want = "npc:" .. Plan.Rivals[1].Id -- always ready for a fight
		end
		if want ~= drawn[side] then
			remove(side)
			if want then
				drawn[side] = want
				fighters[side] = buildFighter(side, want) :: Figure
			end
		end
	end
	local key = `{s.Phase}|{s.StartAt}`
	if key ~= scene then
		scene = key
		enter(s)
	end
	if (s.Phase == "SayA" or s.Phase == "SayB") and not landed and now - s.StartAt >= HIT then
		landed = true
		land(s, string.sub(s.Phase, 4), now)
	end
	move(now, s)
end

function RoastShow.Init()
	folder = Instance.new("Folder")
	folder.Name = "RoastFx"
	folder.Parent = workspace
	for _, who in { "A", "B", "Judge" } do
		bubbles[who] = SpeechBubble.new(folder)
	end
	pop = Instance.new("BillboardGui")
	pop.Name = "RoastPop"
	pop.LightInfluence = 0
	pop.MaxDistance = 120
	pop.AlwaysOnTop = true
	pop.Enabled = false
	popText = Instance.new("TextLabel")
	popText.Name = "Text"
	popText.BackgroundTransparency = 1
	popText.Size = UDim2.fromScale(1, 1)
	popText.Font = Enum.Font.LuckiestGuy
	popText.TextScaled = true
	popText.TextStrokeColor3 = Color3.fromRGB(30, 25, 50)
	popText.TextStrokeTransparency = 0
	popText.Text = ""
	popText.Parent = pop
	pop.Parent = folder
end

return RoastShow
