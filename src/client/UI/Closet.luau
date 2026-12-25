-- Closet: dress up influencers (items and rules: Shared/Closet, server: ClosetService).
-- Left = the influencer in 3D wearing the outfit, right = items. A tap on an owned item puts it on / takes it off at
-- once; a tap on a locked one is a free try-on in the preview, with a BUY button under it.
-- ctx.OpenCloset(uid?) opens it on that influencer (Inventory rows, Menu -> Closet).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("Closet"))
local Models = Shared:WaitForChild("Models")
local Accessories = require(Models:WaitForChild("Accessories"))
local ModelLibrary = require(Models:WaitForChild("ModelLibrary"))
local ModelSpec = require(Models:WaitForChild("ModelSpec"))
local Inventory = require(script.Parent.Inventory)
local Theme = require(script.Parent.Theme)

local Closet = {}

local SLOT_TEXT = { Hat = "HATS", Face = "FACE", Buddy = "BUDDIES" }
local FOV = 25

local ctx: any
local panel: any
local uid: string? = nil
local slot = "Hat"
local trying: string? = nil -- a locked item on the preview
local shownKey = ""
local tilesKey = ""
local turn = 0

local view: ViewportFrame
local camera: Camera
local figure: Model? = nil
local figureCenter, figureDistance = Vector3.zero, 20
local nameLabel: TextLabel
local countLabel: TextLabel
local action: TextButton
local hint: TextLabel
local empty: TextLabel
local tabs: { [string]: TextButton } = {}
local scroller: ScrollingFrame
local grid: Frame
local tiles: { [string]: { Button: TextButton, State: TextLabel } } = {}

local function people(): { any }
	local out = {}
	for _, e in Inventory.GetSorted(ctx.Snapshot) do
		if Config.Influencers[e.record.Id] then
			table.insert(out, e.record)
		end
	end
	return out
end

local function current(): (any, number, number)
	local list = people()
	for i, rec in list do
		if rec.Uid == uid then
			return rec, i, #list
		end
	end
	uid = if list[1] then list[1].Uid else nil
	return list[1], 1, #list
end

----------------------------------------------------------------------
-- 3D pictures
----------------------------------------------------------------------
local function lit(props: { [string]: any }): ViewportFrame
	local v = Theme.new("ViewportFrame", props)
	v.Ambient = Color3.fromRGB(175, 172, 188)
	v.LightColor = Color3.new(1, 1, 1)
	v.LightDirection = Vector3.new(0.4, -1, 1)
	v.BackgroundTransparency = 1
	return v
end

-- middle and size of a spec's parts (good enough for a camera)
local function bounds(parts: { any }): (Vector3, Vector3)
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, p in parts do
		local at = Vector3.new(p.p[1], p.p[2], p.p[3])
		local r = math.min(math.sqrt(p.size[1] ^ 2 + p.size[2] ^ 2 + p.size[3] ^ 2), math.max(p.size[1], p.size[2], p.size[3]) * 1.15) / 2
		lo = Vector3.new(math.min(lo.X, at.X - r), math.min(lo.Y, at.Y - r), math.min(lo.Z, at.Z - r))
		hi = Vector3.new(math.max(hi.X, at.X + r), math.max(hi.Y, at.Y + r), math.max(hi.Z, at.Z + r))
	end
	return (lo + hi) / 2, hi - lo
end

local function look(cam: Camera, center: Vector3, distance: number, yaw: number, pitch: number)
	local dir = Vector3.new(math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))
	cam.CFrame = CFrame.lookAt(center + dir * distance, center)
end

local function itemPicture(parent: Instance, id: string)
	local v = lit({ Name = "Picture", Position = UDim2.fromOffset(6, 4), Size = UDim2.new(1, -12, 1, -58), Parent = parent })
	local spec = Accessories.ItemSpec(id)
	local center, size = bounds(spec.parts)
	local cam = Instance.new("Camera")
	cam.FieldOfView = FOV
	look(cam, center, math.max(size.X, size.Y) * 0.56 / math.tan(math.rad(FOV / 2)) + size.Z / 2, -0.45, 0.18)
	cam.Parent = v
	v.CurrentCamera = cam
	ModelSpec.Build(spec).Parent = v
end

local function showFigure(rec: any, wear: any)
	if figure then
		figure:Destroy()
		figure = nil
	end
	if not rec then
		return
	end
	local spec = ModelLibrary.InfluencerSpec(rec.Id, wear)
	local parts = {}
	for _, p in spec.parts do
		if p.g ~= "set" then
			table.insert(parts, p)
		end
	end
	local center, size = bounds(parts)
	figureCenter = center
	-- the box of the picture is about as wide as it is high
	figureDistance = math.max(size.X, size.Y) * 0.5 / math.tan(math.rad(FOV / 2)) + size.Z / 2
	figure = ModelSpec.Build({ id = rec.Id, parts = parts });
	(figure :: Model).Parent = view
end

----------------------------------------------------------------------
-- Refresh
----------------------------------------------------------------------
local refresh: () -> ()

local function onTile(item: any)
	local rec = current()
	if not rec then
		return
	end
	if Rules.Owns(ctx.Snapshot, item.Id) then
		trying = nil
		local wear = Rules.WearOf(ctx.Snapshot, rec.Uid)
		local on = wear and wear[item.Slot] == item.Id
		ctx.Fire("ClosetAction", "Wear", rec.Uid, item.Slot, if on then nil else item.Id)
		Theme.PlaySound("Swoosh", 0.35, if on then 0.9 else 1.3)
	else
		trying = if trying == item.Id then nil else item.Id
	end
	refresh()
end

local function buildTiles()
	for _, c in grid:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	table.clear(tiles)
	for i, item in Rules.List do
		if item.Slot ~= slot then
			continue
		end
		local b = Theme.Button({
			Name = "Item_" .. item.Id,
			Text = "",
			Color = Theme.Colors.Card,
			Radius = 14,
			LayoutOrder = i,
			Parent = grid,
			Callback = function()
				onTile(item)
			end,
		})
		itemPicture(b, item.Id)
		Theme.Label({
			Text = item.Name,
			TextSize = 15,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 4, 1, -28),
			Size = UDim2.new(1, -8, 0, 22),
			Parent = b,
		})
		local state = Theme.Label({
			Name = "State",
			Text = "",
			TextSize = 17,
			TextWrapped = false,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 4, 1, -6),
			Size = UDim2.new(1, -8, 0, 22),
			Parent = b,
		})
		tiles[item.Id] = { Button = b, State = state }
	end
end

function refresh()
	local s = ctx.Snapshot
	if not s or not panel.IsOpen then
		return
	end
	if trying and Rules.Owns(s, trying) then
		trying = nil -- just bought: the server has put it on
	end
	local rec, index, total = current()
	empty.Visible = rec == nil
	view.Visible = rec ~= nil
	nameLabel.Text = if rec then Config.Influencers[rec.Id].Name else ""
	nameLabel.TextColor3 = Theme.RarityColor(if rec then Config.Influencers[rec.Id].Rarity else "Common")
	countLabel.Text = if rec then `{index} / {total}` else ""

	local worn = if rec then Rules.WearOf(s, rec.Uid) or {} else {}
	local wear = table.clone(worn)
	local item = if trying then Rules.Items[trying] else nil
	if item then
		wear[item.Slot] = item.Id
	end
	local key = if rec then `{rec.Uid}|{rec.Id}|{Rules.Encode(wear)}` else ""
	if key ~= shownKey then
		shownKey = key
		showFigure(rec, wear)
	end

	if tilesKey ~= slot then
		tilesKey = slot
		buildTiles()
		scroller.CanvasPosition = Vector2.zero
	end
	for name, b in tabs do
		Theme.SetButtonColor(b, if name == slot then Theme.Colors.Pink else Theme.Colors.Grey)
	end
	for id, tile in tiles do
		local def = Rules.Items[id]
		local owned = Rules.Owns(s, id)
		local on = worn[def.Slot] == id
		Theme.SetButtonColor(tile.Button, if on then Theme.Colors.Green elseif trying == id then Theme.Colors.Orange elseif owned then Theme.Colors.Blue else Theme.Colors.Card)
		tile.State.Text = if on then "ON" elseif owned then "PUT ON" elseif def.Price then Theme.Money(def.Price) else "LOST HAT BOX"
		tile.State.TextColor3 = if owned then Color3.new(1, 1, 1) elseif def.Price then Theme.Colors.Cash else Theme.Colors.Yellow
	end

	action.Visible = item ~= nil and item.Price ~= nil and rec ~= nil
	if item and item.Price then
		action.Text = "BUY " .. Theme.Money(item.Price)
		Theme.SetButtonColor(action, if (tonumber(s.Cash) or 0) >= item.Price then Theme.Colors.Green else Theme.Colors.Grey)
	end
	hint.Visible = not action.Visible
	hint.Text = if item then "Find it in a Lost Hat Box! Follow the pink light on the islands."
		else "What you get is yours forever and fits everybody. Sold or stolen influencers leave their outfit at home."
end

local function step(by: number)
	local list = people()
	local _, index = current()
	if #list > 0 then
		uid = list[(index - 1 + by) % #list + 1].Uid
		refresh()
	end
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
function Closet.Init(c: any)
	ctx = c
	function ctx.OpenCloset(id: string?)
		if id then
			uid = id
		end
		ctx.OpenPanel("Closet")
	end
	if not Rules.Enabled then
		return
	end
	panel = Theme.Panel(ctx.Gui, { Title = "🎩 CLOSET", Color = Theme.Colors.Pink, Width = 920, Height = 620, ShowCash = true })
	ctx.RegisterPanel("Closet", panel)

	local left = Theme.new("Frame", {
		Name = "Mirror",
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(0.4, -8, 1, 0),
		Parent = panel.Content,
	})
	Theme.Corner(left, 18)
	Theme.Stroke(left, Theme.Colors.Dark, 3)
	Theme.Gradient(left, Theme.Colors.CardLight, Theme.Colors.Bg, 90)
	view = lit({ Name = "Figure", Position = UDim2.fromOffset(8, 44), Size = UDim2.new(1, -16, 1, -128), Parent = left })
	camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = view
	view.CurrentCamera = camera
	nameLabel = Theme.Label({
		Name = "Who",
		Text = "",
		TextSize = 24,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.new(1, -20, 0, 30),
		Parent = left,
	})
	countLabel = Theme.Label({
		Name = "Count",
		Text = "",
		TextSize = 15,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(10, 38),
		Size = UDim2.new(1, -20, 0, 18),
		ZIndex = 3,
		Parent = left,
	})
	for _, def in { { "<", 0, 8, -1 }, { ">", 1, -8, 1 } } do
		Theme.Button({
			Name = if def[4] < 0 then "Previous" else "Next",
			Text = def[1],
			Color = Theme.Colors.Blue,
			TextSize = 28,
			AnchorPoint = Vector2.new(def[2], 0.5),
			Position = UDim2.new(def[2], def[3], 0.45, 0),
			Size = UDim2.fromOffset(48, 64),
			ZIndex = 3,
			Parent = left,
			Callback = function()
				step(def[4])
			end,
		})
	end
	action = Theme.Button({
		Name = "Buy",
		Text = "",
		Color = Theme.Colors.Green,
		TextSize = 26,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -24, 0, 60),
		Parent = left,
		Callback = function()
			local rec = current()
			local item = if trying then Rules.Items[trying] else nil
			if not rec or not item or not item.Price then
				return
			end
			if (tonumber(ctx.Snapshot.Cash) or 0) < item.Price then
				ctx.Toast("Not enough cash yet!", Theme.Colors.Orange)
				return
			end
			ctx.Fire("ClosetAction", "Buy", item.Id, rec.Uid)
			Theme.PlaySound("Win", 0.4, 1.2)
		end,
	})
	hint = Theme.Label({
		Name = "Hint",
		Text = "",
		TextSize = 15,
		TextColor3 = Theme.Colors.SubText,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -20, 0, 70),
		Parent = left,
	})
	empty = Theme.Label({
		Name = "Empty",
		Text = "Nobody to dress yet!\nOpen a crate first.",
		TextSize = 24,
		Position = UDim2.fromScale(0.05, 0.3),
		Size = UDim2.fromScale(0.9, 0.25),
		Visible = false,
		Parent = left,
	})

	local right = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0.4, 4, 0, 0),
		Size = UDim2.new(0.6, -4, 1, 0),
		Parent = panel.Content,
	})
	for i, name in Rules.Slots do
		tabs[name] = Theme.Button({
			Name = "Tab_" .. name,
			Text = SLOT_TEXT[name],
			Color = Theme.Colors.Grey,
			TextSize = 19,
			Position = UDim2.new((i - 1) / 3, 4, 0, 2),
			Size = UDim2.new(1 / 3, -8, 0, 46),
			Parent = right,
			Callback = function()
				slot = name
				refresh()
			end,
		})
	end
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 1, -56),
		Parent = right,
	})
	scroller = Theme.Scroller(holder)
	grid = Theme.new("Frame", {
		Name = "Items",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = scroller,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -8, 0, 148),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})

	table.insert(panel.OnOpen, function()
		trying = nil
		refresh()
	end)
	ctx.SnapshotChanged:Connect(refresh)
	RunService.RenderStepped:Connect(function(dt: number)
		if panel.IsOpen and figure then
			turn += dt
			look(camera, figureCenter, figureDistance, math.sin(turn * 0.8) * 0.7, 0.1)
		end
	end)
end

return Closet
