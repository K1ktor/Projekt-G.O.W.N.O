-- Nobody can hit a player in a mini-game (Shared/SpecialArea), so that player can't hit anybody either: old weapons
-- (WeaponFire) and the hammer smash. A Domain Clash never starts in the middle of a mini-game.
-- Run from the repo root with Lune: `lune run tests/untouchable_test`
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check

World.Start("server", "ban_hammer")
local a = World.Player("A", V3.new(0, 3, 0))
local b = World.Player("B", V3.new(0, 3, -6))
World.Step(0.5)
World.Box(V3.new(0, 10, -40), V3.new(40, 20, 2))
local fire = World.Shared.Parent.Remotes.WeaponFire.OnServerEvent

-- both weapons once, from the same places; true = B went down
local function hits(weaponId: string): boolean
	World.Step(9)
	World.Root(a).CFrame = World.CFrame.new(0, 3, 0)
	World.Root(b).CFrame = World.CFrame.new(0, 3, if weaponId == "ban_hammer" then -6 else -36)
	World.Equip(a, weaponId)
	if weaponId == "ban_hammer" then
		World.Action(a, weaponId, "Smash", V3.new(0, 3, -10))
	else
		fire:Fire(a, weaponId, V3.new(0, 3, -40))
	end
	for _ = 1, 15 do
		World.Step(0.1)
		if World.Combat.IsKnocked(b) then
			return true
		end
	end
	return false
end

local PLACES = {
	Character = { "InViralRun", "InCloudClimb", "InColorCrunch", "OnFerry", "InHotel", "InDomainClash" },
	Player = { "InDinoNest", "CarryingDinoEgg", "CarryingBomb", "InBooBash", "InStarHop" },
}
for _, weaponId in { "ban_hammer", "drama_rocket" } do
	check(hits(weaponId), weaponId .. " hits normally")
	for kind, names in PLACES do
		for _, name in names do
			local on = if kind == "Player" then a else a.Character
			on:SetAttribute(name, true)
			check(not hits(weaponId), weaponId .. ": no hits out of " .. name)
			on:SetAttribute(name, nil)
		end
	end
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
for _, name in { "InDinoNest", "CarryingDinoEgg", "CarryingBomb", "InBooBash", "InStarHop", "CarryingSwellCrate" } do
	check(not clash(name), "no clash with " .. name)
end
World.Finish("untouchable")
