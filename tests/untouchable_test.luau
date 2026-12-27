-- Nobody can hit a player in a mini-game (Shared/SpecialArea), so that player's weapons can't hit anybody either.
-- A Domain Clash never starts in the middle of a mini-game.
-- Run from the repo root with Lune: `lune run tests/untouchable_test`
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check

World.Start("server")
local a = World.Player("A", V3.new(0, 3, 0))
local b = World.Player("B", V3.new(0, 3, -6))
World.Step(0.5)
local ATTACK = { ban_hammer = "Smash", buffer_ray = "Zap", confetti_cannon = "Fire", drama_rocket = "Fire", clapback_glove = "Slap" }

-- one attack on B right in front; true = it did something to B
local function hits(weaponId: string): boolean
	World.Step(9)
	World.Root(a).CFrame, World.Root(b).CFrame = World.CFrame.new(0, 3, 0), World.CFrame.new(0, 3, -5)
	World.Equip(a, weaponId)
	World.Clear()
	World.Action(a, weaponId, ATTACK[weaponId], World.Root(b).Position)
	World.Step(1)
	return #World.Of("HitConfirm") > 0 or World.Combat.IsKnocked(b)
end

local PLACES = {
	Character = { "InViralRun", "InCloudClimb", "InColorCrunch", "OnFerry", "InHotel", "InDomainClash" },
	Player = { "InDinoNest", "CarryingDinoEgg", "CarryingBomb", "InBooBash", "InStarHop", "InRace", "InHiddenRoom", "InRoast" },
}
for weaponId in ATTACK do
	check(hits(weaponId), weaponId .. " hits normally")
	for kind, names in PLACES do
		for _, name in names do
			local on = if kind == "Player" then a else a.Character
			on:SetAttribute(name, true)
			check(not hits(weaponId), weaponId .. ": no hits out of " .. name)
			on:SetAttribute(name, nil)
		end
	end
	b:SetAttribute("InRace", "block")
	check(not hits(weaponId), weaponId .. ": a racer can't be hit")
	b:SetAttribute("RaceLoot", true)
	check(hits(weaponId), weaponId .. ": a racer with loot can be hit")
	b:SetAttribute("InRace", nil)
	b:SetAttribute("RaceLoot", nil)
	check(hits(weaponId), weaponId .. " works again afterwards")
end

-- two open domains touch = clash; with one player in a mini-game or with the Swelling Crate it closes instead
World.Service("DomainClashService")
local toggle = World.Shared.Parent.Remotes.DomainAction.OnServerEvent
local function clash(attribute: string?): boolean
	World.Step(400)
	World.Root(a).CFrame = World.CFrame.new(0, 3, 0)
	World.Root(b).CFrame = World.CFrame.new(0, 3, 60)
	toggle:Fire(a, "Toggle")
	check(a:GetAttribute("DomainOpen") == true, "domain opens")
	if attribute then
		a:SetAttribute(attribute, true)
	end
	World.Root(b).CFrame = World.CFrame.new(0, 3, 8)
	toggle:Fire(b, "Toggle")
	World.Step(0.6)
	local started = a:GetAttribute("InDomainClash") == true
	check(World.Root(a).Anchored == started, "frozen only in a clash")
	if attribute then
		check(a:GetAttribute("DomainOpen") == false, attribute .. " closes the domain")
		a:SetAttribute(attribute, nil)
	end
	return started
end
check(clash(), "touching domains clash")
for _, name in { "InDinoNest", "CarryingDinoEgg", "CarryingBomb", "InBooBash", "InStarHop", "InRoast", "CarryingSwellCrate" } do
	check(not clash(name), "no clash with " .. name)
end
World.Finish("untouchable")
