-- Mounts: RIDE button (key Z) and the stable (Menu -> Mounts) where mounts are bought and picked. List and numbers:
-- Shared/Mounts, server: MountService, drawing and steering: client/Mounts.client.
-- The button hops on the mount ridden last and off again; with an empty stable it opens the window.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("Mounts"))
local Keys = require(script.Parent.Keys)
local MountModel = require(script.Parent.MountModel)
local Theme = require(script.Parent.Theme)

local Mounts = {}

local me = Players.LocalPlayer
local GREEN = Color3.fromRGB(90, 185, 95)
local FOV = 30

local ctx: any
local panel: any
local open: TextButton
local caption: TextLabel
local cards: { [string]: { Button: TextButton, Def: Plan.Mount } } = {}

local function riding(): string?
	local char = me.Character
	local id = char and char:GetAttribute("Mount")
	return if type(id) == "string" then id else nil
end

local function lastOne(): string?
	local s = ctx.Snapshot
	local m = s and s.Mounts
	local last = type(m) == "table" and m.Last
	if type(last) == "string" and Plan.Owns(s, last) then
		return last
	end
	for _, def in Plan.List do
		if Plan.Owns(s, def.Id) then
			return def.Id
		end
	end
	return nil
end

local function toggle()
	if riding() then
		ctx.Fire("MountAction", "Off")
		return
	end
	local id = lastOne()
	if id then
		ctx.Fire("MountAction", "Ride", id)
	elseif not panel.IsOpen then
		ctx.OpenPanel("Mounts")
	end
end

local function refresh()
	local now = riding()
	open.Visible = not ctx.IsNewcomer() -- the first minutes have enough buttons
	caption.Text = (if now then "HOP OFF" else "RIDE") .. (if Theme.IsTouch() then "" else " [" .. Keys.Label("Mount") .. "]")
	if not panel.IsOpen then
		return
	end
	local s = ctx.Snapshot
	local cash = s and tonumber(s.Cash) or 0
	for id, c in cards do
		if Plan.Owns(s, id) then
			c.Button.Text = if now == id then "HOP OFF" else "RIDE"
			Theme.SetButtonColor(c.Button, if now == id then Theme.Colors.Orange else Theme.Colors.Green)
		elseif c.Def.Price then
			c.Button.Text = Theme.Money(c.Def.Price)
			Theme.SetButtonColor(c.Button, if cash >= c.Def.Price then Theme.Colors.Green else Theme.Colors.Grey)
		else
			c.Button.Text = if id == "llama" then ("%.1f / %d km"):format(math.floor(Plan.Meters(s) / 100) / 10, Plan.LlamaMeters / 1000) else "FIND IT"
			Theme.SetButtonColor(c.Button, Theme.Colors.Grey)
		end
	end
end

local function press(def: Plan.Mount)
	if Plan.Owns(ctx.Snapshot, def.Id) then
		if riding() == def.Id then
			ctx.Fire("MountAction", "Off")
		else
			ctx.Fire("MountAction", "Ride", def.Id)
		end
		panel:Close()
	elseif def.Price then
		ctx.Fire("MountAction", "Buy", def.Id)
	else
		ctx.Toast(def.Emoji .. " " .. (def.How :: string) .. "!", Theme.Colors.Orange)
	end
end

local function picture(parent: Instance, id: string)
	local v = Theme.new("ViewportFrame", {
		Name = "Picture", BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 0, 108), Parent = parent,
		Ambient = Color3.fromRGB(175, 172, 188), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(0.4, -1, 1),
	})
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	local model = MountModel.Still(id)
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p ~= model.PrimaryPart then
			local r = Vector3.one * math.min(p.Size.X, p.Size.Y, p.Size.Z) / 2
			lo, hi = lo:Min(p.CFrame.Position - r), hi:Max(p.CFrame.Position + r)
		end
	end
	local size, middle = hi - lo, (lo + hi) / 2
	local cam = Instance.new("Camera")
	cam.FieldOfView = FOV
	local dir = Vector3.new(-0.75, 0.35, -1).Unit
	cam.CFrame = CFrame.lookAt(middle + dir * (math.max(size.X, size.Y, size.Z * 0.8) * 0.62 / math.tan(math.rad(FOV / 2)) + 2), middle)
	cam.Parent = v
	v.CurrentCamera = cam
	model.Parent = v
end

local function buildCards(scroller: ScrollingFrame)
	for i, def in Plan.List do
		local card = Theme.new("Frame", { Name = "Item_" .. def.Id, BackgroundColor3 = Color3.new(1, 1, 1), LayoutOrder = i, Parent = scroller })
		Theme.Corner(card, 16)
		Theme.Stroke(card, Theme.Colors.Dark, 3)
		Theme.Gradient(card, Theme.Lighten(def.Color, 0.05), Theme.Darken(def.Color, 0.6), 90)
		picture(card, def.Id)
		local function line(name: string, value: string, size: number, y: number, h: number, font: any?, color: Color3?)
			local l = Theme.Label({ Name = name, Text = value, TextSize = size, Font = font or Theme.FontTitle, Position = UDim2.fromOffset(8, y), Size = UDim2.new(1, -16, 0, h), ZIndex = 2, Parent = card })
			if color then
				l.TextColor3 = color
			end
			return l
		end
		Theme.Outline(line("Title", def.Name, 18, 114, 24), 2)
		line("Text", def.Text, 15, 139, 34, Theme.FontBody)
		line("Quirk", def.Quirk, 15, 174, 34, Theme.FontBody, Color3.fromRGB(255, 226, 120))
		cards[def.Id] = {
			Def = def,
			Button = Theme.Button({
				Name = "Go", Text = "", TextSize = 20, Radius = 12, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -16, 0, 44),
				Color = Theme.Colors.Grey, Parent = card, Callback = function()
					press(def)
				end,
			} :: any),
		}
	end
end

function Mounts.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "🐴 MOUNTS", Color = GREEN, Width = 960, Height = 620, ShowCash = true })
	ctx.RegisterPanel("Mounts", panel)
	local scroller = Theme.Scroller(panel.Content)
	Theme.new("UIGridLayout", {
		CellSize = UDim2.new(1 / 4, -10, 0, 268), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = scroller,
	})

	-- under PRANK, left of DOMAIN; hidden in scenes and on seats together with them
	open = Theme.new("TextButton", {
		Name = "MountButton", Text = "", AutoButtonColor = true, BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, -80, 1, -40), Size = UDim2.fromOffset(68, 68), ZIndex = 3,
		Parent = ctx.Gui:WaitForChild("SideActions"):WaitForChild("Inner"),
	})
	Theme.Corner(open, 68)
	Theme.Stroke(open, Color3.new(1, 1, 1), 3, 0)
	Theme.Gradient(open, Theme.Lighten(GREEN, 0.2), Theme.Darken(GREEN, 0.25), 90)
	local function text(value: string, size: number, y: number, h: number): TextLabel
		local l = Theme.Label({ Text = value, Font = Theme.FontTitle, TextSize = size, TextScaled = true, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y), Size = UDim2.fromScale(0.96, h), ZIndex = 4, Parent = open })
		Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = size, Parent = l })
		Theme.Outline(l, 2)
		return l
	end
	text("🐴", 30, 0.38, 0.5)
	caption = text("RIDE", 13, 0.8, 0.26)
	open.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		toggle()
	end)
	Keys.OnPress("Mount", toggle)

	local built = false
	table.insert(panel.OnOpen, function()
		if not built then
			built = true
			buildCards(scroller)
		end
		refresh()
	end)
	ctx.SnapshotChanged:Connect(refresh)
	local function onChar(char: Model)
		char:GetAttributeChangedSignal("Mount"):Connect(refresh)
		refresh()
	end
	me.CharacterAdded:Connect(onChar)
	if me.Character then
		onChar(me.Character)
	else
		refresh()
	end
	task.spawn(function()
		while true do -- the end of the first minutes has no signal
			task.wait(5)
			refresh()
		end
	end)
end

return Mounts
