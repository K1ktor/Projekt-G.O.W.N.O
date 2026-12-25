-- SpeechBubble: comic speech bubble over a part in the world (InfluencerChatter.client, HubNpcs.client, UI/Drama).
-- new(parent) makes a hidden one, Show moves it to somebody and pops it up, Hide closes it. Reuse them, don't destroy.
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local WIDTH = 210
local TEXT_SIZE = 18
local FONT = Enum.Font.FredokaOne
local PAD_X, PAD_Y, TAIL = 12, 7, 9
local INK = Color3.fromRGB(30, 25, 50)

local SpeechBubble = {}

export type Bubble = { Gui: BillboardGui, Box: Frame, Text: TextLabel, Scale: UIScale }

function SpeechBubble.new(parent: Instance): Bubble
	local gui = Instance.new("BillboardGui")
	gui.Name = "ChatterBubble"
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	gui.AlwaysOnTop = true -- like the name above the head: studio ceilings would cut it off
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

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
	gui.Parent = parent
	return { Gui = gui, Box = box, Text = text, Scale = scale }
end

-- the tip of the tail points at anchor + offset (studs), lift = pixels higher (over a name plate)
function SpeechBubble.Show(b: Bubble, text: string, anchor: BasePart, offset: Vector3, lift: number)
	local size = TextService:GetTextSize(text, TEXT_SIZE, FONT, Vector2.new(WIDTH - 2 * PAD_X, 200))
	local w, h = math.ceil(size.X) + 2, math.ceil(size.Y) + 2
	local boxW, boxH = math.max(w + 2 * PAD_X, 48), h + 2 * PAD_Y
	b.Text.Size = UDim2.fromOffset(w, h)
	b.Text.Text = text
	b.Box.Size = UDim2.fromOffset(boxW, boxH)
	local guiH = boxH + TAIL + 6
	b.Gui.Size = UDim2.fromOffset(boxW + 12, guiH)
	b.Gui.StudsOffsetWorldSpace = offset
	b.Gui.SizeOffset = Vector2.new(0, lift / guiH + 0.5)
	b.Gui.Adornee = anchor
	b.Gui.Enabled = true
	b.Scale.Scale = 0.2
	TweenService:Create(b.Scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- over an influencer in a base; returns the head, nil = not streamed in yet or already gone
function SpeechBubble.ShowOver(b: Bubble, text: string, model: Model): BasePart?
	local plate = model:FindFirstChild("InfluencerBillboard")
	if not plate or not plate:IsA("BillboardGui") then
		return nil
	end
	local head = plate.Adornee
	if not head or not head:IsA("BasePart") then
		return nil
	end
	-- the name plate is centred on its point: sit right on top of it, whatever its height
	SpeechBubble.Show(b, text, head, plate.StudsOffsetWorldSpace, plate.Size.Y.Offset / 2)
	return head
end

function SpeechBubble.Hide(b: Bubble)
	b.Gui.Enabled = false
	b.Gui.Adornee = nil :: any
end

return SpeechBubble
