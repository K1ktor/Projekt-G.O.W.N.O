-- The patrol car on the screen: the real UI/Police on a small fake Roblox. It follows the points of the server, talks,
-- shows the card and the ticket and leaves nothing behind.
-- Run from the repo root: `lune run tests/police_client_test`
-- `lune run tests/police_client_test dump FILE` writes the three patrol cars as JSON for a picture.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check

World.Start("client", "selfie_stick")
World.Unequip()
local Plan = World.Require(World.Shared.PolicePlan)
World.Workspace.BulkMoveTo = function(_, parts, cfs)
	for i, p in parts do
		p.CFrame = cfs[i]
	end
end
World.Env.game:GetService("TextService").GetTextSize = function(_, text)
	return World.Env.Vector2.new(#text * 9, 18)
end
local me = World.Me
local storage = World.Shared.Parent
local states = World.Instance("Configuration", "PoliceState", storage)
local ctx = World.Ctx
ctx.HudTop = ctx.HudTop or World.Instance("Frame", "HudTop", ctx.Gui)
local row = ctx.HudTop:FindFirstChild("StatusRow") or World.Instance("Frame", "StatusRow", ctx.HudTop)
ctx.ObjectiveSlot = ctx.ObjectiveSlot or World.Instance("Frame", "ObjectiveSlot", row)
World.Require(World.Client.UI.Police).Init(ctx)
local fx = World.Workspace.Police
local card, chip, ticket = row.PoliceCard, row.PoliceChip, ctx.Gui.PoliceTicket

local function chase(id: number, level: number, at: any): any
	local s = World.Instance("Configuration", tostring(id))
	local now = World.Workspace:GetServerTimeNow()
	for k, v in { At = at, Level = level, StartAt = now, EndsAt = now + Plan.Levels[level].Seconds, Phase = "Chase" } do
		s:SetAttribute(k, v)
	end
	s.Parent = states
	return s
end
local function car(): any
	return fx:FindFirstChild("DonutPatrol")
end

me:SetAttribute("PoliceHeat", 9)
World.Step(0.1)
check(not chip.Visible, "one lamp: nothing on the screen")
me:SetAttribute("PoliceDeed", "Horn")
me:SetAttribute("PoliceHeat", 45)
World.Step(0.1)
check(chip.Visible and string.find(chip:FindFirstChildOfClass("TextLabel").Text, "45%%  " .. Plan.Deeds.Horn), "the wanted meter")
me:SetAttribute("PoliceHeat", nil)
World.Step(0.1)
check(not chip.Visible, "clean again")

for level = 1, 3 do
	World.Workspace.CurrentCamera.CFrame = World.CFrame.new(0, 12, 60)
	local s = chase(me.UserId, level, V3.new(0, 0, 40))
	World.Step(0.3)
	check(car() ~= nil and card.Visible, "level " .. level .. ": car and card")
	check(string.find(card.Card.Title.Text, Plan.Stars(level), 1, true), "stars on the card")
	local z = 40
	for i = 1, 80 do
		z -= 6
		s:SetAttribute("At", V3.new(0, 0, z))
		if i == 40 then
			s:SetAttribute("OopsAt", World.Workspace:GetServerTimeNow())
		end
		World.Workspace.CurrentCamera.CFrame = World.CFrame.new(0, 12, z + 20)
		World.Step(0.1)
	end
	local root = car() and car():FindFirstChild("Root")
	check(root and math.abs(root.Position.Z - z) < 20 and root.Position.Z > z - 0.1, "it follows the points, a moment later")
	local eye, tail = car():FindFirstChild("Eye"), car():FindFirstChild("TailLight")
	check(eye.Position.Z < tail.Position.Z - 5, "it looks where it drives")
	check(not string.find(card.Card:FindFirstChild("Text").Text, "Don't stop"), "the radio is on the card")
	s:SetAttribute("Phase", if level == 1 then "Caught" else "Escaped")
	World.Step(0.2)
	check(not card.Visible, "the card is gone at the end")
	storage.Remotes.PoliceResult.OnClientEvent:Fire({ Kind = if level == 1 then "Caught" else "Escaped", Level = level, Seconds = 25, Cash = if level == 1 then 0 else 500, Fame = 5 })
	World.Step(0.2)
	check(ticket.Visible and (level == 1) == (string.find(ticket.Title.Text, "TICKET") ~= nil), "the ticket or the green card")
	s:Destroy()
	World.Step(8)
	check(not ticket.Visible and #fx:GetChildren() == 0, "nothing left: " .. #fx:GetChildren())
end

-- somebody else's chase: the car, no card; far away nothing is drawn
World.Workspace.CurrentCamera.CFrame = World.CFrame.new(0, 12, 60)
local s = chase(987654, 1, V3.new(0, 0, 40))
World.Step(0.3)
check(car() ~= nil and not card.Visible, "I see their patrol car, not their card")
World.Workspace.CurrentCamera.CFrame = World.CFrame.new(0, 12, 900)
World.Step(0.2)
check(car() == nil, "not drawn far away")
storage.Remotes.PoliceResult.OnClientEvent:Fire({ Kind = "Off", Level = 1, Cash = 0 })
World.Step(0.1)
check(not ticket.Visible, "no card when it just ends")
s:Destroy()
World.Step(2)
check(#fx:GetChildren() == 0, "all clean")

if process.args[1] == "dump" then
	local cars = {}
	for level = 1, 3 do
		local list = {}
		for _, p in Plan.Parts(level) do
			table.insert(list, { s = p.Shape or "Block", size = { p.Size.X, p.Size.Y, p.Size.Z }, cf = { p.CF:GetComponents() }, c = p.Color:ToHex(), neon = p.Neon, text = p.Text, faces = p.Faces })
		end
		cars[level] = list
	end
	fs.writeFile(process.args[2], serde.encode("json", cars))
end
World.Finish("police_client")
