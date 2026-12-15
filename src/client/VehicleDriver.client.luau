-- VehicleDriver: jazda autem liczona u kierowcy (zero opóźnienia na input).
-- Serwer (VehicleService) daje kierowcy network ownership i ustawia na modelu atrybut
-- DriverUserId = UserId kierowcy. Dopiero wtedy ten skrypt przejmuje sterowanie silnikami,
-- skrętem, dociskiem i stabilizatorem przez wspólny moduł VehicleDrive. Gdy atrybut się
-- zmieni (wyjście z auta, kara anty-cheat, auto-flip), sterowanie wraca do serwera.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local VehicleDrive = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VehicleDrive"))

local player = Players.LocalPlayer

local ctx: VehicleDrive.Ctx? = nil
local ctxSeat: VehicleSeat? = nil

local function currentSeat(): VehicleSeat?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if seat and seat:IsA("VehicleSeat") and seat.Name == "DriverSeat" then
		local model = seat.Parent
		if model and model:IsA("Model") and model:GetAttribute("VehicleId") ~= nil then
			return seat
		end
	end
	return nil
end

-- PreSimulation: tuż przed krokiem fizyki, więc input z tej klatki działa w tej samej klatce
RunService.PreSimulation:Connect(function(dt: number)
	local seat = currentSeat()
	if seat ~= ctxSeat then
		ctxSeat = seat
		-- świeży stan przy każdym wejściu (drift/skręt z poprzedniej jazdy nie przechodzą)
		ctx = if seat then VehicleDrive.Bind(seat.Parent :: Model) else nil
	end
	if not ctx or not seat then
		return
	end
	if ctx.Model:GetAttribute("DriverUserId") ~= player.UserId then
		return -- serwer jeszcze (albo znowu) trzyma fizykę
	end
	if not ctx.Chassis.Parent then
		ctx = nil
		return
	end
	local ok, err = pcall(VehicleDrive.Step, ctx, {
		Throttle = seat.ThrottleFloat,
		Steer = seat.SteerFloat,
		Handbrake = player:GetAttribute("IC_Handbrake") == true,
		Driver = player.Character,
	}, dt)
	if not ok then
		warn("[VehicleDriver] " .. tostring(err))
	end
end)
