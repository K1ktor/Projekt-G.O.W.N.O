-- InfluencerChatter.client: influencers standing in a base say short funny lines in speech bubbles when the
-- local player is near, sometimes answering each other. Purely local: every player sees their own chatter,
-- nothing goes to the server. Lines and rules: Shared/InfluencerChatter.
--   * Cheap: one look around every SCAN seconds, at most three reused bubbles, nothing per frame.
--   * Follows Settings "Effects" (local attribute FxQuality): Low = one bubble at a time and longer breaks,
--     Off = nobody talks.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Chatter = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("InfluencerChatter"))

local SCAN = 0.5
local HEAR = 38 -- studs from the player's character to a talking influencer
local LEAVE = 48 -- a bubble closes when the player gets this far away
local PLOT_RANGE = 130 -- bases further than this are not looked through
local NEIGHBOUR = 32 -- studs between two influencers in a dialog
local REMEMBER = 24 -- the last talks that are not repeated
local BREAK = { Full = { 2.5, 6 }, Low = { 6, 11 } } -- s of silence between talks
local ANSWER_GAP = 0.35 -- s between a bubble closing on one side and the answer
local BUBBLES = 3

local WIDTH = 210
local TEXT_SIZE = 18
local FONT = Enum.Font.FredokaOne
local PAD_X, PAD_Y, TAIL = 12, 7, 9

local localPlayer = Players.LocalPlayer
local rng = Random.new()

----------------------------------------------------------------------
-- Bubbles
----------------------------------------------------------------------
type Bubble = { Gui: BillboardGui, Box: Frame, Text: TextLabel, Scale: UIScale, Model: Model?, Anchor: BasePart?, Until: number }

local holder = Instance.new("Folder")
holder.Name = "ChatterFX"
holder.Parent = Workspace

local bubbles: { Bubble } = {}

local function newBubble(): Bubble
	local gui = Instance.new("BillboardGui")
	gui.Name = "ChatterBubble"
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	gui.AlwaysOnTop = true -- like the name above the head: studio ceilings would cut it off
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

	local INK = Color3.fromRGB(30, 25, 50)
	local body = Instance.new("Frame") -- grows out of the tail's tip
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 1)
	body.Position = UDim2.fromScale(0.5, 1)
	body.Size = UDim2.fromScale(1, 1)
	body.BackgroundTransparency = 1
	body.Parent = gui

	local box = Instance.new("Frame")
	box.Name = "Box"
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Position = UDim2.new(0.5, 0, 1, -TAIL)
	box.BackgroundColor3 = Color3.new(1, 1, 1)
	box.BorderSizePixel = 0
	box.ZIndex = 2
	box.Parent = body
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = box
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = INK
	stroke.Parent = box

	local tail = Instance.new("Frame")
	tail.Name = "Tail"
	tail.AnchorPoint = Vector2.new(0.5, 0.5)
	tail.Position = UDim2.new(0.5, 0, 1, -TAIL - 1)
	tail.Size = UDim2.fromOffset(11, 11)
	tail.Rotation = 45
	tail.BackgroundColor3 = Color3.new(1, 1, 1)
	tail.BorderSizePixel = 0
	tail.ZIndex = 1
	tail.Parent = body
	stroke:Clone().Parent = tail
	local seam = Instance.new("Frame") -- hides the box outline where the tail starts
	seam.Name = "Seam"
	seam.AnchorPoint = Vector2.new(0.5, 0.5)
	seam.Position = UDim2.new(0.5, 0, 1, -TAIL + 1)
	seam.Size = UDim2.fromOffset(10, 3)
	seam.BackgroundColor3 = Color3.new(1, 1, 1)
	seam.BorderSizePixel = 0
	seam.ZIndex = 3
	seam.Parent = body

	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.BackgroundTransparency = 1
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.fromScale(0.5, 0.5)
	text.Font = FONT
	text.TextSize = TEXT_SIZE
	text.TextWrapped = true
	text.TextColor3 = INK
	text.Parent = box

	local scale = Instance.new("UIScale")
	scale.Parent = body
	gui.Parent = holder
	return { Gui = gui, Box = box, Text = text, Scale = scale, Model = nil, Anchor = nil, Until = 0 }
end

for i = 1, BUBBLES do
	bubbles[i] = newBubble()
end

local function close(b: Bubble)
	b.Model, b.Anchor = nil, nil
	b.Gui.Enabled = false
	b.Gui.Adornee = nil :: any
end

local function closeAll()
	for _, b in bubbles do
		close(b)
	end
end

local function say(model: Model, text: string, seconds: number, slot: number): boolean
	local plate = model:FindFirstChild("InfluencerBillboard")
	local head = if plate and plate:IsA("BillboardGui") then plate.Adornee else nil
	if not plate or not plate:IsA("BillboardGui") or not head or not head:IsA("BasePart") then
		return false -- not streamed in yet, or already gone
	end
	for _, other in bubbles do
		if other.Model == model then
			close(other)
		end
	end
	local b = bubbles[slot]
	local size = TextService:GetTextSize(text, TEXT_SIZE, FONT, Vector2.new(WIDTH - 2 * PAD_X, 200))
	local w, h = math.ceil(size.X) + 2, math.ceil(size.Y) + 2
	local boxW, boxH = math.max(w + 2 * PAD_X, 48), h + 2 * PAD_Y
	b.Text.Size = UDim2.fromOffset(w, h)
	b.Text.Text = text
	b.Box.Size = UDim2.fromOffset(boxW, boxH)
	-- the name plate is centred on its point: sit right on top of it, whatever its height
	local guiH = boxH + TAIL + 6
	b.Gui.Size = UDim2.fromOffset(boxW + 12, guiH)
	b.Gui.StudsOffsetWorldSpace = plate.StudsOffsetWorldSpace
	b.Gui.SizeOffset = Vector2.new(0, (plate.Size.Y.Offset / 2) / guiH + 0.5)
	b.Gui.Adornee = head
	b.Gui.Enabled = true
	b.Model, b.Anchor, b.Until = model, head, os.clock() + seconds
	b.Scale.Scale = 0.2
	TweenService:Create(b.Scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	return true
end

----------------------------------------------------------------------
-- Who is around
----------------------------------------------------------------------
type Near = { Model: Model, Pos: Vector3, Id: string, Mood: string? }

local function listener(): Vector3?
	local cam = Workspace.CurrentCamera
	if not cam or cam.CameraType == Enum.CameraType.Scriptable then -- crate opening and other scenes
		return nil
	end
	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function look(pos: Vector3): { Near }
	local out: { Near } = {}
	local plots = Workspace:FindFirstChild("Plots")
	for _, plot in if plots then plots:GetChildren() else {} do
		local base = plot:FindFirstChild("Base")
		if not base or not base:IsA("BasePart") or (base.Position - pos).Magnitude > PLOT_RANGE then
			continue
		end
		local ownerId = plot:GetAttribute("OwnerUserId")
		local home = ownerId == localPlayer.UserId or (ownerId ~= nil and ownerId == localPlayer:GetAttribute("CrewId"))
		local tycoon = plot:FindFirstChild("Tycoon")
		local crewStage = tycoon and tycoon:FindFirstChild("CrewStage") -- crew mates' influencers
		local influencers = plot:FindFirstChild("Influencers")
		for _, list in { if influencers then influencers:GetChildren() else {}, if crewStage then crewStage:GetChildren() else {} } do
			for _, m in list do
				local id = m:GetAttribute("InfluencerId")
				if not m:IsA("Model") or type(id) ~= "string" then
					continue
				end
				local at = m:GetPivot().Position
				if (at - pos).Magnitude <= HEAR then
					local own = m:GetAttribute("OwnerUserId") == localPlayer.UserId
					table.insert(out, { Model = m, Pos = at, Id = id, Mood = if own then "Owner" elseif home then nil else "Visitor" })
				end
			end
		end
	end
	return out
end

----------------------------------------------------------------------
-- Talking
----------------------------------------------------------------------
type Turn = { Model: Model, Text: string }

local queue: { Turn } = {} -- the rest of the current talk
local nextAt = 0 -- when the next bubble may open
local wasNear = false
local slot = 0
local used: { [string]: any } = {}
local order: { string } = {}

local function remember(key: string)
	used[key] = true
	table.insert(order, key)
	if #order > REMEMBER then
		used[table.remove(order, 1) :: string] = nil
	end
end

local function plan(near: { Near })
	local lines, key = Chatter.Next(rng, near :: { any }, function(i: number): number?
		local best, bestDist = nil :: number?, NEIGHBOUR
		for j, n in near do
			local d = (n.Pos - near[i].Pos).Magnitude
			if j ~= i and d <= bestDist and n.Id ~= near[i].Id then
				best, bestDist = j, d
			end
		end
		return best
	end, used)
	if lines and key then
		remember(key)
		for i, line in lines do
			queue[i] = { Model = near[line.Who].Model, Text = line.Text }
		end
	end
end

local function step()
	local now = os.clock()
	local quality = localPlayer:GetAttribute("FxQuality")
	local pos = if quality == "Off" then nil else listener()
	if not pos then
		table.clear(queue)
		closeAll()
		wasNear = false
		return
	end
	for _, b in bubbles do
		local model, anchor = b.Model, b.Anchor
		if model and (now >= b.Until or not anchor or not anchor:IsDescendantOf(Workspace) or (anchor.Position - pos).Magnitude > LEAVE) then
			close(b)
		end
	end
	if now < nextAt then
		return
	end
	local pause = if quality == "Low" then BREAK.Low else BREAK.Full
	if #queue == 0 then
		local near = look(pos)
		if #near == 0 then
			wasNear = false
			return
		end
		if not wasNear then -- just walked in: a short moment before the first word
			wasNear = true
			nextAt = now + 1
			return
		end
		plan(near)
		if #queue == 0 then
			nextAt = now + 2
			return
		end
	end
	local turn = table.remove(queue, 1) :: Turn
	local read = 1.6 + #turn.Text * 0.045
	slot = if quality == "Low" then 1 else slot % BUBBLES + 1
	if turn.Model:IsDescendantOf(Workspace) and (turn.Model:GetPivot().Position - pos).Magnitude <= LEAVE and say(turn.Model, turn.Text, read + (if #queue > 0 and quality ~= "Low" then 1 else 0), slot) then
		nextAt = now + read + (if #queue > 0 then ANSWER_GAP else rng:NextNumber(pause[1], pause[2]))
	else
		table.clear(queue) -- somebody left (stolen, sold, moved): the talk is over
		nextAt = now + 1
	end
end

while true do
	task.wait(SCAN)
	step()
end
