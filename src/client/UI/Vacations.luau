-- Vacations: the travel agency (places, texts, rules: Shared/Vacations, server: VacationService).
-- Tab TRIPS = up to three suitcases: who is where, their postcards (a tap turns the page), COME HOME / UNPACK. SEND opens
-- the picker: a place on the left, somebody on the right. Tab SOUVENIRS = the shelf, three per place.
-- An influencer who is back with a full suitcase gets an "I'M BACK!" tag in the base, a tap opens the window.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Rules = require(Shared:WaitForChild("Vacations"))
local Inventory = require(script.Parent.Inventory)
local Theme = require(script.Parent.Theme)

local Vacations = {}

local C = Theme.Colors
local PAPER = Color3.fromRGB(255, 250, 236)
local INK = Color3.fromRGB(70, 52, 60)
local LABEL = { [50] = "COMMON", [35] = "RARE", [15] = "EPIC" }
local TINT = { [50] = Color3.fromRGB(120, 200, 140), [35] = C.Blue, [15] = C.Purple }

local ctx: any
local panel: any
local view = "Trips" -- "Trips" | "Send" | "Shelf"
local pages: { [string]: Frame } = {}
local tabs: { [string]: TextButton } = {}
local spots: Frame
local places: ScrollingFrame
local crowd: ScrollingFrame
local crowdEmpty: TextLabel
local sendButton: TextButton
local sendInfo: TextLabel
local shelf: ScrollingFrame
local result: Frame
local destId = Rules.List[1].Id
local pickedUid: string? = nil
local pageOf: { [string]: number } = {} -- uid -> postcard on show (nil = the newest)
local timers: { { Label: TextLabel, Back: number } } = {}
local tags: { [string]: BillboardGui } = {}
local shownKey = ""

local refresh: (force: boolean?) -> ()

local function clear(parent: Instance)
	for _, ch in parent:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
end

local function saved(): any
	local v = ctx.Snapshot and ctx.Snapshot.Vacation
	return if type(v) == "table" and type(v.Trips) == "table" then v else { Trips = {}, Souvenirs = {}, Count = 0 }
end

-- soonest home first, so the suitcases don't jump around
local function trips(): { { Uid: string, Trip: any } }
	local out = {}
	for uid, trip in saved().Trips do
		if Rules.ById[trip.Dest] then
			table.insert(out, { Uid = uid, Trip = trip })
		end
	end
	table.sort(out, function(a, b)
		if a.Trip.Back ~= b.Trip.Back then
			return a.Trip.Back < b.Trip.Back
		end
		return a.Uid < b.Uid
	end)
	return out
end

local function nameOf(id: string): string
	local inf = Config.Influencers[id]
	return if inf then inf.Name else "Somebody"
end

----------------------------------------------------------------------
-- Postcard
----------------------------------------------------------------------
local function picture(parent: Instance, d: any, props: { [string]: any }): Frame
	local f = Theme.new("Frame", props)
	f.Name = "Picture"
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.ClipsDescendants = true
	Theme.Corner(f, 8)
	Theme.Gradient(f, Color3.fromHex(d.Sky[1]), Color3.fromHex(d.Sky[2]), 90)
	Theme.new("Frame", { -- a round hill
		Name = "Ground",
		BackgroundColor3 = Color3.fromHex(d.Ground),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.7),
		Size = UDim2.fromScale(1.5, 0.9),
		Parent = f,
	}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	for _, p in d.Scene do
		local e = Theme.Label({
			Text = p[1],
			TextScaled = true,
			TextStrokeTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(p[2], p[3]),
			Size = UDim2.fromScale(1, p[4]),
			ZIndex = 2,
			Parent = f,
		})
		Theme.new("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Height, Parent = e })
	end
	f.Parent = parent
	return f
end

local function postcard(parent: Instance, uid: string, trip: any): TextButton
	local d = Rules.ById[trip.Dest]
	local cards = Rules.Cards(trip)
	local arrived = Rules.Arrived(trip, Theme.Now())
	local page = math.clamp(pageOf[uid] or arrived, math.min(1, arrived), arrived)
	local card: TextButton = Theme.new("TextButton", {
		Name = "Postcard",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = PAPER,
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 1, -138),
		Parent = parent,
	})
	Theme.Corner(card, 10)
	Theme.Stroke(card, Theme.Ink, 2.5)
	picture(card, d, { Position = UDim2.fromOffset(7, 7), Size = UDim2.new(1, -14, 0.5, -7) })
	local stamp = Theme.new("Frame", {
		Name = "Stamp",
		BackgroundColor3 = PAPER,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -13, 0, 13),
		Size = UDim2.fromOffset(40, 47),
		Rotation = 6,
		ZIndex = 4,
		Parent = card,
	})
	Theme.Stroke(stamp, INK, 1.5)
	local face = Theme.Avatar(stamp, trip.Id, UDim2.fromOffset(34, 40), trip.Mutation)
	face.Position = UDim2.fromOffset(3, 3)
	for _, part in face:GetDescendants() do
		if part:IsA("GuiObject") then
			part.ZIndex = 5
		end
	end
	Theme.Label({
		Name = "From",
		Text = "Hello from " .. d.Name .. "!",
		TextSize = 17,
		TextColor3 = Color3.fromRGB(215, 60, 90),
		TextStrokeTransparency = 1,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.new(0, 8, 0.5, 4),
		Size = UDim2.new(1, -16, 0, 22),
		Parent = card,
	})
	Theme.Label({
		Name = "Words",
		Text = if arrived == 0 then "No postcard yet. The post pigeon is still looking for a stamp." else cards[page].Text,
		TextSize = 16,
		TextColor3 = INK,
		TextStrokeTransparency = 1,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.new(0, 8, 0.5, 28),
		Size = UDim2.new(1, -16, 0.5, -44),
		Parent = card,
	})
	if arrived > 1 then
		Theme.Label({
			Name = "Page",
			Text = `{page}/{arrived}  tap for more`,
			TextSize = 16,
			TextColor3 = Color3.fromRGB(150, 125, 125),
			TextStrokeTransparency = 1,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 8, 1, -3),
			Size = UDim2.new(1, -16, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = card,
		})
		card.Activated:Connect(function()
			pageOf[uid] = page % arrived + 1
			Theme.PlaySound("Swoosh", 0.3, 1.4)
			refresh(true)
		end)
	end
	return card
end

----------------------------------------------------------------------
-- Tab: trips
----------------------------------------------------------------------
local function show(name: string)
	view = name
	refresh(true)
end

local function spot(i: number, color: Color3): Frame
	local f = Theme.new("Frame", {
		Name = "Spot" .. i,
		BackgroundColor3 = C.Card,
		Position = UDim2.new((i - 1) / 3, 4, 0, 0),
		Size = UDim2.new(1 / 3, -8, 1, 0),
		Parent = spots,
	})
	Theme.Corner(f, 16)
	Theme.Stroke(f, color, 3)
	Theme.Gradient(f, C.CardLight, C.Card, 90)
	return f
end

local function buildSpots()
	clear(spots)
	table.clear(timers)
	local list = trips()
	local open = Rules.SpotCount(ctx.Snapshot)
	local now = Theme.Now()
	for i = 1, #Rules.Spots do
		local entry = list[i]
		if entry then
			local trip = entry.Trip
			local away = now < trip.Back
			local f = spot(i, if away then C.Cyan else C.Yellow)
			postcard(f, entry.Uid, trip)
			Theme.Label({
				Name = "Who",
				Text = nameOf(trip.Id),
				TextSize = 20,
				TextWrapped = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 8, 1, -98),
				Size = UDim2.new(1, -16, 0, 24),
				Parent = f,
			})
			local status = Theme.Label({
				Name = "Status",
				Text = "Back with a full suitcase!",
				TextSize = 17,
				TextColor3 = if away then C.Cyan else C.Yellow,
				TextWrapped = false,
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 8, 1, -72),
				Size = UDim2.new(1, -16, 0, 22),
				Parent = f,
			})
			if away then
				table.insert(timers, { Label = status, Back = trip.Back })
			end
			Theme.Button({
				Name = if away then "Recall" else "Unpack",
				Text = if away then "COME HOME" else "UNPACK!",
				Color = if away then C.Grey else C.Green,
				TextSize = if away then 19 else 25,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -12),
				Size = UDim2.new(1, -28, 0, 52),
				Parent = f,
				Callback = function()
					if not away then
						ctx.Fire("Vacation", "Unpack", entry.Uid)
						return
					end
					ctx.Confirm("COME HOME NOW?", `{nameOf(trip.Id)} comes back at once,\nbut without a souvenir.`, "COME HOME", C.Orange, function()
						ctx.Fire("Vacation", "Recall", entry.Uid)
					end)
				end,
			})
		else
			local free = i <= open
			local f = spot(i, if free then C.Green else C.Grey)
			Theme.Label({ Name = "Case", Text = if free then "🧳" else "🔒", TextSize = 84, TextStrokeTransparency = 1, Position = UDim2.fromScale(0, 0.12), Size = UDim2.new(1, 0, 0, 100), Parent = f })
			Theme.Label({
				Name = "Hint",
				Text = if free then "An empty suitcase.\nSomebody deserves a holiday!" else `Suitcase number {i}\ncomes after {Rules.Spots[i]} trips.`,
				TextSize = 20,
				TextColor3 = C.SubText,
				Position = UDim2.new(0, 10, 0.12, 108),
				Size = UDim2.new(1, -20, 0, 76),
				Parent = f,
			})
			if free then
				Theme.Button({
					Name = "Send",
					Text = "SEND\nSOMEBODY",
					Color = C.Green,
					TextSize = 23,
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 1, -12),
					Size = UDim2.new(1, -28, 0, 72),
					Parent = f,
					Callback = function()
						show("Send")
					end,
				})
			end
		end
	end
end

----------------------------------------------------------------------
-- Picker: where and who
----------------------------------------------------------------------
local function buildPlaces()
	clear(places)
	local v = saved()
	for i, d in Rules.List do
		local locked = (tonumber(v.Count) or 0) < d.Trips
		local on = d.Id == destId
		local b = Theme.Button({
			Name = "Place_" .. d.Id,
			Text = "",
			Color = if on then C.Orange elseif locked then C.Grey else C.Blue,
			Radius = 14,
			Size = UDim2.new(1, 0, 0, 62),
			LayoutOrder = i,
			Parent = places,
			Callback = function()
				if locked then
					ctx.Toast(`{d.Name} opens after {d.Trips} trips!`, C.Orange)
					return
				end
				destId = d.Id
				refresh(true)
			end,
		})
		Theme.Label({ Text = if locked then "🔒" else d.Emoji, TextSize = 34, TextStrokeTransparency = 1, Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(48, 50), Parent = b })
		local have = 0
		for _, item in d.Souvenirs do
			have += if v.Souvenirs[item.Id] then 1 else 0
		end
		Theme.Label({
			Text = d.Name,
			TextSize = 19,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(60, 7),
			Size = UDim2.new(1, -66, 0, 24),
			Parent = b,
		})
		Theme.Label({
			Text = if locked then `After {d.Trips} trips` else `{Rules.Length(d)}   •   souvenirs {have}/{#d.Souvenirs}`,
			TextSize = 16,
			Font = Theme.FontBody,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(60, 32),
			Size = UDim2.new(1, -66, 0, 20),
			Parent = b,
		})
	end
end

-- those with an empty chair at home first: they lose nothing
local function candidates(): { any }
	local taken = saved().Trips
	local out = {}
	for _, stored in { true, false } do
		for _, e in Inventory.GetSorted(ctx.Snapshot) do
			if e.placed ~= stored and not e.away and not taken[e.record.Uid] and Config.Influencers[e.record.Id] then
				table.insert(out, e)
			end
		end
	end
	return out
end

local function buildCrowd()
	clear(crowd)
	local list = candidates()
	local found: any = nil
	for i, e in list do
		local rec = e.record
		if rec.Uid == pickedUid then
			found = rec
		end
		local b = Theme.Button({
			Name = "Pick_" .. rec.Uid,
			Text = "",
			Color = if rec.Uid == pickedUid then C.Orange else C.Card,
			Radius = 14,
			LayoutOrder = i,
			Parent = crowd,
			Callback = function()
				pickedUid = rec.Uid
				refresh(true)
			end,
		})
		local av = Theme.Avatar(b, rec.Id, UDim2.fromOffset(66, 77), rec.Mutation)
		av.AnchorPoint = Vector2.new(0.5, 0)
		av.Position = UDim2.new(0.5, 0, 0, 6)
		Theme.Label({ Text = nameOf(rec.Id), TextSize = 16, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(4, 85), Size = UDim2.new(1, -8, 0, 18), Parent = b })
		Theme.Label({
			Text = if e.placed then `{Theme.Money(Theme.RecordIncome(rec))}/s` else "FREE TODAY",
			TextSize = 16,
			TextColor3 = if e.placed then C.Cash else C.Cyan,
			TextWrapped = false,
			Position = UDim2.fromOffset(2, 103),
			Size = UDim2.new(1, -4, 0, 17),
			Parent = b,
		})
	end
	if not found then
		pickedUid = nil
	end
	crowdEmpty.Visible = #list == 0
	local d = Rules.ById[destId]
	if found then
		local s = ctx.Snapshot
		sendInfo.Text = `Earns nothing while away. Brings a souvenir and {Theme.Money(Rules.Cash(d, Theme.RecordIncome(found), tonumber(s.BaseIncome) or tonumber(s.IncomePerSecond) or 0))}.`
	else
		sendInfo.Text = "Who needs a holiday the most?"
	end
	sendButton.Text = if found then "BON VOYAGE!" else "PICK SOMEBODY"
	Theme.SetButtonColor(sendButton, if found then C.Green else C.Grey)
end

----------------------------------------------------------------------
-- Tab: souvenirs
----------------------------------------------------------------------
local function buildShelf()
	clear(shelf)
	local v = saved()
	for i, d in Rules.List do
		local done = Rules.HasSet(d, v.Souvenirs)
		local row = Theme.new("Frame", { Name = "Shelf_" .. d.Id, BackgroundColor3 = C.Card, LayoutOrder = i, Parent = shelf })
		Theme.Corner(row, 14)
		Theme.Stroke(row, if done then C.Yellow else C.CardLight, 3)
		Theme.Label({
			Text = d.Emoji .. " " .. d.Name,
			TextSize = 18,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(12, 6),
			Size = UDim2.new(1, -24, 0, 24),
			Parent = row,
		})
		for k, item in d.Souvenirs do
			local n = v.Souvenirs[item.Id]
			local tile = Theme.new("Frame", {
				Name = "Item_" .. item.Id,
				BackgroundColor3 = if n then Theme.Darken(TINT[item.Weight], 0.6) else Theme.Colors.Bg,
				Position = UDim2.new((k - 1) / 3, 6, 0, 34),
				Size = UDim2.new(1 / 3, -12, 0, 92),
				Parent = row,
			})
			Theme.Corner(tile, 10)
			Theme.Stroke(tile, TINT[item.Weight], 2, if n then 0 else 0.6)
			Theme.Label({ Text = if n then item.Emoji else "?", TextSize = 40, TextColor3 = C.SubText, TextStrokeTransparency = 1, TextTransparency = if n then 0 else 0.4, Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 48), Parent = tile })
			Theme.Label({ Text = if n then item.Name else LABEL[item.Weight], TextSize = 16, Position = UDim2.fromOffset(3, 53), Size = UDim2.new(1, -6, 0, 36), Parent = tile })
			if n and n > 1 then
				Theme.Label({ Text = "x" .. n, TextSize = 15, TextColor3 = C.Yellow, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -5, 0, 2), Size = UDim2.fromOffset(36, 18), TextXAlignment = Enum.TextXAlignment.Right, Parent = tile })
			end
		end
		Theme.Label({
			Text = if done then "COMPLETE!" else `All three: {Config.Crates[d.Crate].Name}`,
			TextSize = 15,
			TextColor3 = if done then C.Yellow else C.SubText,
			TextWrapped = false,
			Position = UDim2.fromOffset(8, 130),
			Size = UDim2.new(1, -16, 0, 20),
			Parent = row,
		})
	end
end

----------------------------------------------------------------------
-- Unpacking
----------------------------------------------------------------------
local function unpacked(r: any)
	local d = Rules.ById[r.Dest]
	local item = Rules.Souvenirs[r.Souvenir]
	if not d or not item then
		return
	end
	clear(result)
	local box = Theme.new("Frame", { Name = "Box", BackgroundColor3 = C.Card, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 460, 1, -4), Parent = result })
	Theme.Corner(box, 20)
	Theme.Stroke(box, TINT[item.Weight], 4)
	Theme.Gradient(box, C.CardLight, Theme.Darken(TINT[item.Weight], 0.55), 90)
	Theme.Label({ Text = `{nameOf(r.Id)} is home!`, TextSize = 24, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(16, 12), Size = UDim2.new(1, -32, 0, 30), Parent = box })
	Theme.Label({ Text = "In the suitcase from " .. d.Name .. ":", TextSize = 17, TextColor3 = C.SubText, Position = UDim2.fromOffset(16, 42), Size = UDim2.new(1, -32, 0, 24), Parent = box })
	local art = Theme.Label({ Name = "Souvenir", Text = item.Emoji, TextSize = 110, TextStrokeTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -46), Size = UDim2.fromOffset(150, 140), Parent = box })
	local pop = Theme.new("UIScale", { Scale = 0.2, Parent = art })
	Theme.Tween(pop, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
	if r.New then
		local new = Theme.Label({ Name = "New", Text = "NEW!", Font = Theme.FontTitle, TextSize = 34, TextColor3 = C.Yellow, TextStrokeTransparency = 1, Rotation = 12, Position = UDim2.new(0.5, 74, 0.5, -82), Size = UDim2.fromOffset(110, 40), Parent = box })
		Theme.Outline(new, 2.5)
	end
	Theme.Label({ Name = "Name", Text = item.Name, TextSize = 26, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -144), Size = UDim2.new(1, -24, 0, 32), Parent = box })
	Theme.Label({ Text = LABEL[item.Weight] .. (if r.New then "" else "   •   one more for the shelf"), TextSize = 16, TextColor3 = Theme.Lighten(TINT[item.Weight], 0.4), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -122), Size = UDim2.new(1, -24, 0, 22), Parent = box })
	Theme.Label({
		Name = "Cash",
		Text = "+" .. Theme.Money(r.Cash) .. " pocket money" .. (if r.Crate then `\nSet complete: {Config.Crates[r.Crate].Name} in Missions!` else ""),
		TextSize = 20,
		TextColor3 = C.Cash,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -72),
		Size = UDim2.new(1, -24, 0, 48),
		Parent = box,
	})
	Theme.Button({
		Name = "Ok",
		Text = "LOVELY!",
		Color = C.Green,
		TextSize = 26,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(240, 54),
		Parent = box,
		Callback = function()
			result.Visible = false
			refresh(true)
		end,
	})
	result.Visible = true
	Theme.PlaySound("Win", 0.5, if r.New then 1.15 else 0.95)
	refresh(true)
end

----------------------------------------------------------------------
-- Refresh
----------------------------------------------------------------------
local function badge(ready: number)
	local tile = ctx.MenuButtons and ctx.MenuButtons.Vacations
	local mark = tile and tile:FindFirstChild("Badge", true)
	if mark and mark:IsA("GuiObject") then
		mark.Visible = ready > 0
	end
end

-- what is on the screen depends on this; the clock moves cards and returns without any new data
local function keyNow(): (string, number)
	local s, now = ctx.Snapshot, Theme.Now()
	local parts, ready = { view, tostring(Rules.SpotCount(s)), tostring(s and s.SlotCount) }, 0
	for _, e in trips() do
		local back = now >= e.Trip.Back
		ready += if back then 1 else 0
		table.insert(parts, `{e.Uid}:{e.Trip.Start}:{Rules.Arrived(e.Trip, now)}:{back}`)
	end
	if view == "Send" then
		local uids = {}
		for uid in s and s.Influencers or {} do
			table.insert(uids, uid)
		end
		table.sort(uids)
		table.insert(parts, table.concat(uids, ","))
	end
	return table.concat(parts, "|"), ready
end

function refresh(force: boolean?)
	if not ctx.Snapshot then
		return
	end
	local key, ready = keyNow()
	badge(ready)
	if not panel.IsOpen then
		return
	end
	if view == "Send" and #trips() >= Rules.SpotCount(ctx.Snapshot) then
		view = "Trips" -- just sent somebody with the last suitcase
		force = true
	end
	if force or key ~= shownKey then
		shownKey = key
		for name, page in pages do
			page.Visible = name == view and not result.Visible
		end
		for name, b in tabs do
			Theme.SetButtonColor(b, if name == view or (name == "Trips" and view == "Send") then C.Orange else C.Grey)
		end
		local have = 0
		for _ in saved().Souvenirs do
			have += 1
		end
		tabs.Shelf.Text = `SOUVENIRS {have}/{Rules.TotalSouvenirs}`
		if view == "Trips" then
			buildSpots()
		elseif view == "Send" then
			buildPlaces()
			buildCrowd()
		else
			buildShelf()
		end
	end
	for _, t in timers do
		if t.Label.Parent then
			t.Label.Text = "Back in " .. Theme.Time(math.ceil(t.Back - Theme.Now()))
		end
	end
end

----------------------------------------------------------------------
-- "I'M BACK!" over the influencer in the base
----------------------------------------------------------------------
local function refreshTags()
	local s, now = ctx.Snapshot, Theme.Now()
	local plots = Workspace:FindFirstChild("Plots")
	local plot = plots and s and s.PlotIndex and plots:FindFirstChild("Plot" .. tostring(s.PlotIndex))
	local folder = plot and plot:FindFirstChild("Influencers")
	local wanted: { [string]: Instance } = {}
	for uid, trip in if folder then saved().Trips else {} do
		if now >= trip.Back then
			local model = folder:FindFirstChild("Influencer_" .. uid)
			local root = model and model:IsA("Model") and model.PrimaryPart
			if root then
				wanted[uid] = root
			end
		end
	end
	for uid, tag in tags do
		if not wanted[uid] then
			tag:Destroy()
			tags[uid] = nil
		end
	end
	for uid, root in wanted do
		local tag = tags[uid]
		if not tag then
			tag = Theme.new("BillboardGui", {
				Name = "BackFromVacation",
				Size = UDim2.fromOffset(170, 46),
				StudsOffsetWorldSpace = Vector3.new(0, 10.5, 0),
				MaxDistance = 90,
				AlwaysOnTop = true,
				LightInfluence = 0,
				ResetOnSpawn = false,
				Active = true,
				Parent = ctx.Gui.Parent,
			})
			tags[uid] = tag
			Theme.Button({
				Name = "Open",
				Text = "🧳 I'M BACK!",
				Color = C.Orange,
				TextSize = 21,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(156, 38),
				Parent = tag,
				Callback = function()
					view = "Trips"
					ctx.OpenPanel("Vacations")
				end,
			})
		end
		tag.Adornee = root :: any
		tag.Enabled = ctx.Gui.Enabled
	end
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
function Vacations.Init(c: any)
	ctx = c
	if not Rules.Enabled then
		return
	end
	panel = Theme.Panel(ctx.Gui, { Title = "✈️ TRAVEL AGENCY", Color = C.Blue, Width = 920, Height = 620 })
	ctx.RegisterPanel("Vacations", panel)
	for i, def in { { "Trips", "TRIPS" }, { "Shelf", "SOUVENIRS" } } do
		tabs[def[1]] = Theme.Button({
			Name = "Tab_" .. def[1],
			Text = def[2],
			Color = C.Grey,
			TextSize = 20,
			Position = UDim2.new((i - 1) * 0.5, 4, 0, 2),
			Size = UDim2.new(0.5, -8, 0, 44),
			Parent = panel.Content,
			Callback = function()
				result.Visible = false
				show(def[1])
			end,
		})
	end
	for _, name in { "Trips", "Send", "Shelf" } do
		pages[name] = Theme.new("Frame", {
			Name = "Page_" .. name,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, 56),
			Size = UDim2.new(1, 0, 1, -56),
			Visible = false,
			Parent = panel.Content,
		})
	end
	result = Theme.new("Frame", { Name = "Result", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -56), Visible = false, ZIndex = 5, Parent = panel.Content })
	spots = pages.Trips

	local left = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.42, -4, 1, -72), Parent = pages.Send })
	places = Theme.Scroller(left)
	Theme.List(places, 8)
	local right = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0.42, 4, 0, 0), Size = UDim2.new(0.58, -4, 1, -72), Parent = pages.Send })
	crowd = Theme.Scroller(right)
	Theme.new("UIGridLayout", { CellSize = UDim2.fromOffset(108, 126), CellPadding = UDim2.fromOffset(9, 9), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = crowd })
	crowdEmpty = Theme.Label({ Text = "Nobody to send yet!\nOpen a crate first.", TextSize = 24, Size = UDim2.fromScale(1, 0.6), Visible = false, Parent = right })
	Theme.Button({
		Name = "Back",
		Text = "BACK",
		Color = C.Grey,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, -4),
		Size = UDim2.fromOffset(110, 58),
		Parent = pages.Send,
		Callback = function()
			show("Trips")
		end,
	})
	sendInfo = Theme.Label({ Name = "Info", Text = "", TextSize = 17, TextColor3 = C.SubText, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 126, 1, -4), Size = UDim2.new(1, -386, 0, 58), Parent = pages.Send })
	sendButton = Theme.Button({
		Name = "Go",
		Text = "",
		Color = C.Green,
		TextSize = 25,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -6, 1, -4),
		Size = UDim2.fromOffset(240, 58),
		Parent = pages.Send,
		Callback = function()
			if pickedUid then
				ctx.Fire("Vacation", "Send", pickedUid, destId)
				pickedUid = nil
				show("Trips")
			else
				ctx.Toast("Tap somebody first!", C.Orange)
			end
		end,
	})
	shelf = Theme.Scroller(pages.Shelf)
	Theme.new("UIGridLayout", { CellSize = UDim2.new(0.5, -8, 0, 156), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = shelf })

	table.insert(panel.OnOpen, function()
		result.Visible = false
		view = "Trips"
		table.clear(pageOf)
		refresh(true)
	end)
	ctx.SnapshotChanged:Connect(function()
		refresh()
	end)
	task.spawn(function()
		Remotes.Event("Vacation").OnClientEvent:Connect(function(what: any, r: any)
			if what == "Unpacked" and type(r) == "table" and panel.IsOpen then
				unpacked(r)
			elseif what == "Unpacked" and type(r) == "table" then
				ctx.Toast("🧳 New on your shelf: " .. Rules.Souvenirs[r.Souvenir].Name, C.Yellow)
			end
		end)
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			refresh()
			refreshTags()
		end
	end)
end

return Vacations
