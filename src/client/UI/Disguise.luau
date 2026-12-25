-- Disguise: the shop / wardrobe of props (Shared/Disguises) and the pill "YOU ARE A TOILET".
-- Menu -> Disguise opens the panel. Key H: hide as the last prop worn, again = come out; without one it opens the panel.
-- The server decides (DisguiseService), Disguises.client draws.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Disguises = require(Shared:WaitForChild("Disguises"))
local Models = Shared:WaitForChild("Models")
local DisguiseModels = require(Models:WaitForChild("DisguiseModels"))
local ModelSpec = require(Models:WaitForChild("ModelSpec"))
local Keys = require(script.Parent.Keys)
local Theme = require(script.Parent.Theme)

local Disguise = {}

local me = Players.LocalPlayer
local FOV = 25

local function worn(): string?
	local id = me.Character and me.Character:GetAttribute("Disguise")
	return if type(id) == "string" then id else nil
end

local function picture(parent: Instance, id: string)
	local v = Theme.new("ViewportFrame", {
		Name = "Picture",
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(175, 172, 188),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(0.4, -1, 1),
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.new(1, -12, 1, -66),
		Parent = parent,
	})
	local spec = DisguiseModels.Spec(id)
	local top = 0
	for _, p in spec.parts do
		top = math.max(top, p.p[2] + math.min(p.size[2], 1.5) / 2)
	end
	local center = Vector3.new(0, top / 2, 0)
	local distance = math.max(top, 4) * 0.62 / math.tan(math.rad(FOV / 2)) + 1.5
	local cam = Instance.new("Camera")
	cam.FieldOfView = FOV
	cam.CFrame = CFrame.lookAt(center + Vector3.new(-0.42, 0.25, -0.87).Unit * distance, center)
	cam.Parent = v
	v.CurrentCamera = cam
	ModelSpec.Build(spec).Parent = v
end

function Disguise.Init(ctx: any)
	local last: string? = nil
	local tiles: { [string]: { Button: TextButton, State: TextLabel } } = {}
	local panel = Theme.Panel(ctx.Gui, { Title = "🥸 DISGUISE", Color = Theme.Colors.Green, Width = 860, Height = 560, ShowCash = true })
	ctx.RegisterPanel("Disguise", panel)

	local function refresh()
		if not panel.IsOpen or not ctx.Snapshot then
			return
		end
		local now = worn()
		for id, tile in tiles do
			local owned = Disguises.Owns(ctx.Snapshot, id)
			local def = Disguises.ById[id]
			local on = id == now
			Theme.SetButtonColor(tile.Button, if on then Theme.Colors.Green elseif owned then Theme.Colors.Blue else Theme.Colors.Card)
			tile.State.Text = if on then "GET OUT" elseif owned then "HIDE" else Theme.Money(def.Price)
			tile.State.TextColor3 = if owned then Color3.new(1, 1, 1) else Theme.Colors.Cash
		end
	end

	local function pick(def: Disguises.Def)
		if worn() == def.Id then
			ctx.Fire("DisguiseAction", "Wear", nil)
		elseif Disguises.Owns(ctx.Snapshot, def.Id) then
			ctx.Fire("DisguiseAction", "Wear", def.Id)
			panel:Close()
		elseif (tonumber(ctx.Snapshot and ctx.Snapshot.Cash) or 0) < def.Price then
			ctx.Toast("Not enough cash yet!", Theme.Colors.Orange)
		else
			ctx.Confirm(def.Name:upper() .. "?", ("Pay %s once, hide in it forever."):format(Theme.Money(def.Price)), "BUY", Theme.Colors.Green, function()
				ctx.Fire("DisguiseAction", "Buy", def.Id)
				Theme.PlaySound("Win", 0.4, 1.2)
				panel:Close()
			end)
		end
	end

	Theme.Label({
		Name = "Hint",
		Text = "Stand still and you are a normal prop. Moving, fighting or stealing gives you away!"
			.. (if Theme.IsTouch() then "" else " [" .. Keys.Label("Disguise") .. "] = quick hide."),
		TextSize = 17,
		TextColor3 = Theme.Colors.SubText,
		Size = UDim2.new(1, 0, 0, 42),
		Parent = panel.Content,
	})
	local area = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 1, -46),
		Parent = panel.Content,
	})
	local grid = Theme.new("Frame", {
		Name = "Items",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = Theme.Scroller(area),
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.new(0.25, -10, 0, 196),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	local built = false
	local function build() -- on the first opening: 8 little 3D scenes nobody needs before that
		built = true
		for i, def in Disguises.List do
			local b = Theme.Button({
				Name = "Item_" .. def.Id,
				Text = "",
				Color = Theme.Colors.Card,
				Radius = 14,
				LayoutOrder = i,
				Parent = grid,
				Callback = function()
					pick(def)
				end,
			})
			picture(b, def.Id)
			local function line(name: string, text: string, size: number, bottom: number): TextLabel
				return Theme.Label({
					Name = name,
					Text = text,
					TextSize = size,
					TextWrapped = false,
					TextTruncate = Enum.TextTruncate.AtEnd,
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.new(0, 4, 1, -bottom),
					Size = UDim2.new(1, -8, 0, 24),
					Parent = b,
				})
			end
			line("Name", def.Name, 17, 32)
			tiles[def.Id] = { Button = b, State = line("State", "", 20, 7) }
		end
	end
	table.insert(panel.OnOpen, function()
		if not built then
			build()
		end
		refresh()
	end)
	ctx.SnapshotChanged:Connect(refresh)

	-- the pill, in the place of the aura farming one (Theme.PillHeight keeps toasts above it)
	local pill = Theme.new("TextButton", {
		Name = "DisguisePill",
		BackgroundColor3 = Theme.Colors.Bg,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(330, 36),
		Font = Theme.FontTitle,
		Text = "",
		TextSize = 18,
		TextColor3 = Color3.new(1, 1, 1),
		Position = UDim2.new(0.5, 0, 0, -6),
		Visible = false,
		Parent = ctx.Gui:WaitForChild("ActionBar"), -- scenes hide the bar, so the pill goes with it
	})
	Theme.Corner(pill, 18)
	Theme.Stroke(pill, Theme.Colors.Green, 2, 0)
	Theme.CustomScale(pill, function(sc)
		sc.Scale = 1 / Theme.ActionScale() -- the bar is scaled, the pill always has the same size
	end)
	pill.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		ctx.Fire("DisguiseAction", "Wear", nil)
	end)

	local function changed()
		local id = worn()
		local def = if id then Disguises.ById[id] else nil
		if def then
			last = def.Id
			pill.Text = "YOU ARE: " .. def.Name:upper() .. " · " .. (if Theme.IsTouch() then "TAP TO GET OUT" else "[" .. Keys.Label("Disguise") .. "] GET OUT")
		end
		pill.Visible = def ~= nil
		me:SetAttribute("DisguiseHud", if def then true else nil)
		refresh()
	end
	local function hook(char: Model)
		char:GetAttributeChangedSignal("Disguise"):Connect(changed)
		changed()
	end
	me.CharacterAdded:Connect(hook)
	if me.Character then
		hook(me.Character)
	end

	Keys.OnPress("Disguise", function()
		if worn() then
			ctx.Fire("DisguiseAction", "Wear", nil)
		elseif last and Disguises.Owns(ctx.Snapshot, last) and not panel.IsOpen then
			ctx.Fire("DisguiseAction", "Wear", last)
		else
			ctx.TogglePanel("Disguise")
		end
	end)
end

return Disguise
