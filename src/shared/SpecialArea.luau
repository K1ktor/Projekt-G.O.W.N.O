-- SpecialArea(char) -> true while the character is in a mini-game or scene with its own rules: weapons don't work
-- on people there and can't move anyone (weapon modules on both sides). New mini-game = add its attribute here.
local Players = game:GetService("Players")

local ON_CHARACTER = { "InViralRun", "InCloudClimb", "InColorCrunch", "OnFerry", "InHotel", "InDomainClash", "Ascending" }
local ON_PLAYER = { "InDinoNest", "CarryingDinoEgg", "CarryingBomb", "InBooBash", "InStarHop", "InRace", "RaceFinish", "InHiddenRoom" }

return function(char: Model): boolean
	for _, name in ON_CHARACTER do
		if char:GetAttribute(name) then
			return true
		end
	end
	local player = Players:GetPlayerFromCharacter(char)
	for _, name in if player then ON_PLAYER else {} do
		-- a racer with loot can be hit like any other driver (RaceService)
		if player:GetAttribute(name) and not (name == "InRace" and player:GetAttribute("RaceLoot")) then
			return true
		end
	end
	return false
end
