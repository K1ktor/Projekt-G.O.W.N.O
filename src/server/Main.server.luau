-- Punkt startowy serwera: ładuje wszystkie serwisy, potem Init() i Start() w ustalonej kolejności.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Registry = require(script.Parent.Registry)

Remotes.Init()

local ORDER = {
	"DataService",
	"MonetizationService",
	"PaidPolicyService",
	"MapService",
	"PlotService",
	"CoopService",
	"InfluencerService",
	"CrateService",
	"CrateDroneService",
	"StealService",
	"DummyService",
	"CombatService",
	"VehicleService",
	"EventService",
	"LuckService",
	"CrownService",
	"CrateEventService",
	"NewsService",
	"FeedService",
	"BlackMarketService",
	"SwellCrateService",
	"IceBlockService",
	"HubToyService",
	"RedButtonService",
	"ShameService",
	"CloudClimbService",
	"SandstormService",
	"VolcanoService",
	"DinoNestService",
	"ColorCrunchService",
	"SwampSoupService",
	"BombRunService",
	"BooBashService",
	"StarHopService",
	"BossService",
	"ConcertService",
	"RoastService",
	"GoldenPhoneService",
	"HiddenRoomService",
	"CloudFishingService",
	"AquariumService",
	"RaceService",
	"PoliceService",
	"RadioService",
	"FireworkService",
	"NewYearService",
	"ChaosService",
	"LevelService",
	"AuraFarmService",
	"DomainClashService",
	"ViralRunService",
	"VipFerryService",
	"VipHotelService",
	"VipResortService",
	"HomeService",
	"EmoteService",
	"MountService",
	"DisguiseService",
	"FoodService",
	"PrankService",
	"RebirthService",
	"RewardService",
	"AudioService",
	"TowerService",
	"LeaderboardService",
	"MonumentService",
	"CodeService",
	"SponsorService",
	"DramaService",
	"WorldCountService",
	"LiveEventService",
	"CommunityService",
	"InviteService",
	"AchievementService",
	"HiddenTrophyService",
	"MissionService",
	"StatsService",
	"TitleService",
	"BattlePassService",
	"TradeService",
	"TradeUpService",
	"FusionService",
	"ClosetService",
	"VacationService",
	"FlexService",
	"DevService",
}

for _, name in ORDER do
	local mod = script.Parent.Services:FindFirstChild(name)
	if mod then
		Registry[name] = require(mod)
	else
		warn("[Main] Missing service " .. name)
	end
end

for _, name in ORDER do
	local s = Registry[name]
	if s and s.Init then
		s:Init()
	end
end
for _, name in ORDER do
	local s = Registry[name]
	if s and s.Start then
		task.spawn(function()
			s:Start()
		end)
	end
end
print("[InfluencerCrates] server ready")
