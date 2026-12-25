-- HiddenRooms: client side of the hidden rooms (server: HiddenRoomService, places: Shared/HiddenRoomPlan).
-- * fade to black around the teleport, always gone again after FADE_LIMIT seconds
-- * the card after a first visit (how many are left, never where)
-- * while you are inside: the ones who live there hop when somebody presses the button, wheels and fans turn
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("HiddenRoomPlan"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)
local MiniGameHud = require(script.Parent.MiniGameHud)

local HiddenRooms = {}

local FADE = 0.25
local FADE_LIMIT = 5
local CARD_SECONDS = 7
local HOP_SECONDS = 1.3
local SPIN_SPEED = 5

type Figure = { Model: Model, Home: CFrame, Spin: boolean, Phase: number }

local player = Players.LocalPlayer
local ctx: any
local card: any
local black: Frame
local caption: TextLabel
local fadeToken, cardToken = 0, 0
local figures: { Figure } = {}
local room: Instance? = nil
local pokes = 0
local pokedAt = -math.huge
local lookedAt = 0
local angle = 0
local loop: RBXScriptConnection? = nil

local function fade(on: boolean, text: string?)
	fadeToken += 1
	local token = fadeToken
	if text then
		caption.Text = text
	end
	Theme.Tween(black, FADE, { BackgroundTransparency = if on then 0 else 1 })
	Theme.Tween(caption, FADE, { TextTransparency = if on then 0 else 1 })
	if on then
		task.delay(FADE_LIMIT, function()
			if fadeToken == token then
				fade(false)
			end
		end)
	end
end

local function showCard(id: string, cash: number)
	local def = Plan.ById[id]
	local s = ctx.Snapshot
	local found = table.clone(s and type(s.HiddenRooms) == "table" and s.HiddenRooms or {})
	found[id] = true -- the snapshot may be older than the visit
	cardToken += 1
	local token = cardToken
	card.Show({
		Title = ("%s HIDDEN ROOM %d/%d"):format(def.Emoji, Plan.Count(found), Plan.Total),
		Text = ("%s   +$%s"):format(def.Name, Config.FormatNumber(cash)),
		Color = def.Color,
	})
	Theme.PlaySound("WinRare", 0.6)
	Theme.PlaySound("Coins", 0.5)
	task.delay(CARD_SECONDS, function()
		if cardToken == token then
			card.Hide()
		end
	end)
end

----------------------------------------------------------------------
-- Life in the room
----------------------------------------------------------------------
-- parts stream in after the teleport, so look again now and then
local function look()
	local known: { [Model]: boolean } = {}
	for i = #figures, 1, -1 do
		if figures[i].Model:IsDescendantOf(workspace) then
			known[figures[i].Model] = true
		else
			table.remove(figures, i)
		end
	end
	for _, tag in { Plan.StarTag, Plan.SpinTag } do
		for _, m in CollectionService:GetTagged(tag) do
			if room and m:IsA("Model") and not known[m] and m:IsDescendantOf(room) then
				table.insert(figures, { Model = m, Home = m:GetPivot(), Spin = tag == Plan.SpinTag, Phase = #figures * 0.7 })
			end
		end
	end
end

local function animate(dt: number)
	local id = player:GetAttribute("InHiddenRoom")
	local t = os.clock()
	if not room or not room.Parent then
		local folder = workspace:FindFirstChild("HiddenRooms")
		room = folder and folder:FindFirstChild("Room_" .. tostring(id))
		pokes = room and room:GetAttribute("Poke") or 0
	end
	if t - lookedAt > 0.5 then
		lookedAt = t
		look()
	end
	local n = room and room:GetAttribute("Poke") or 0
	if n ~= pokes then
		pokes = n
		pokedAt = t
	end
	local age = t - pokedAt
	local hopping = age < HOP_SECONDS
	if not (hopping and id == "cloud") then -- no power, no wheel
		angle += dt * SPIN_SPEED
	end
	for _, f in figures do
		if f.Spin then
			f.Model:PivotTo(f.Home * CFrame.Angles(angle, 0, 0))
		else
			local up = if hopping then math.abs(math.sin((age / HOP_SECONDS) * math.pi * 3)) * 1.5 * (1 - age / HOP_SECONDS) else 0
			f.Model:PivotTo(f.Home * CFrame.new(0, up, 0) * CFrame.Angles(0, 0, math.sin(t * 2 + f.Phase) * 0.03))
		end
	end
end

local function onRoom()
	if loop then
		loop:Disconnect()
		loop = nil
	end
	for _, f in figures do
		f.Model:PivotTo(f.Home)
	end
	table.clear(figures)
	room = nil
	lookedAt = 0
	pokedAt = -math.huge
	if player:GetAttribute("InHiddenRoom") then
		loop = RunService.RenderStepped:Connect(animate)
	end
end

function HiddenRooms.Init(c: any)
	ctx = c
	if not Config.HiddenRooms.Enabled then
		return
	end
	card = MiniGameHud.Card(ctx, "HiddenRoomCard")
	local gui = Theme.new("ScreenGui", {
		Name = "HiddenRoomFade",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 90,
		Parent = player:WaitForChild("PlayerGui"),
	})
	black = Theme.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(8, 8, 14),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = gui,
	})
	caption = Theme.Label({
		Text = "",
		TextSize = 34,
		TextTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -40, 0, 60),
		Parent = black,
	})
	Remotes.Event("HiddenRoom").OnClientEvent:Connect(function(kind: any, id: any, cash: any)
		if not Plan.ById[id] then
			return
		end
		if kind == "Go" then
			fade(true, if player:GetAttribute("InHiddenRoom") then "..." else "Wait, what?!")
		else
			fade(false)
			if kind == "In" and type(cash) == "number" then
				showCard(id, cash)
			end
		end
	end)
	player:GetAttributeChangedSignal("InHiddenRoom"):Connect(onRoom)
	onRoom()
end

return HiddenRooms
