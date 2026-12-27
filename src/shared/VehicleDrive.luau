-- VehicleDrive: jeden krok jazdy auta (napęd, skręt, docisk, stabilizator, balans hulajnogi).
-- Wspólny dla serwera i klienta:
--  * gdy kierowca siedzi, serwer daje mu network ownership i ustawia atrybut DriverUserId,
--    a ten krok liczy LocalScript kierowcy (VehicleDriver.client) co klatkę -> zero lagu na input;
--  * gdy auto stoi puste, krok liczy serwer (hamulec postojowy, kickstand hulajnogi).
-- Auto budowane jest w VehicleService; tu tylko czytamy jego części po nazwach i atrybutach.
--
-- Fizyka (patrz też nagłówek VehicleService):
--  * Motor koła: AngularVelocity ujemne = jazda do przodu.
--  * Serwo skrętu: dodatni TargetAngle = w lewo.
--  * Stabilizer (AngularVelocity w osiach podwozia: X=prawo, Y=góra, Z=tył) ustawia:
--      yaw  = kinematyka roweru v*tan(kąt)/rozstaw osi (limitowany "przyczepnością" LatGrip),
--      roll/pitch = dążenie do docelowego przechyłu (auto przechyla się na zewnątrz zakrętu,
--      nurkuje przy hamowaniu; hulajnoga pochyla się do środka zakrętu).
--    Moment stabilizatora jest ograniczony (YawAccel), więc ciężkie auta obracają się leniwie.

local Config = require(script.Parent.Config)

local VehicleDrive = {}

----------------------------------------------------------------------
-- Stałe wspólne
----------------------------------------------------------------------
local C = {
	COAST_BRAKE = 0.08, -- ułamek momentu gdy gaz puszczony (hamowanie silnikiem)
	PARK_BRAKE = 0.6, -- gdy nikt nie siedzi
	REVERSE_MULT = 0.4, -- wsteczny: ułamek MaxSpeed
	REVERSE_MIN = 18,
	STEER_DEADZONE = 0.12,
	STEER_RATE_HIGH_SPEED = 0.85, -- przy maks. prędkości kierownica kręci się wolniej (x tyle)
	DOWNFORCE_SMOOTH = 8,
	AIR_GRAVITY = 0.55,
	AIR_MIN_SPEED = 15,
	RAMP_NORMAL_Y = 0.97,
	RAMP_KICK = 0.9,
	RAMP_KICK_TIME = 0.25,
	-- (prędkość maks. i ciąg boosta: Config.VehicleAbilities[...].Boost)
	-- Nitro pcha auto siłą wzdłuż osi przez środek masy (symetrycznie), a nie 1.7x momentem kół:
	-- nierówna przyczepność lewych/prawych kół przy takim momencie skręcała auto samo z siebie.
	NITRO_ACCEL_MULT = 1.15, -- mnożnik momentu kół (koła tylko nadążają za prędkością)
	NITRO_THRUST_FADE = 20, -- studs/s przed Boost.MaxSpeed ciąg zaczyna słabnąć
	NITRO_LAT_GRIP = 5, -- 1/s: gaszenie poślizgu bocznego podczas nitro (jedzie jak po szynie)
	NITRO_YAW_HOLD = 2.2, -- mnożnik momentu stabilizatora podczas nitro
	-- Podjazdy: moment kół dostaje dodatek = składowa grawitacji wzdłuż auta (auto na 10° jedzie
	-- prawie jak po płaskim). 1 = pełna kompensacja.
	HILL_ASSIST = 1.0,
	HILL_MIN_SLOPE = 0.02, -- sin kąta, poniżej nie kompensujemy
	DRIFT_ENTER_SPEED = 20,
	DRIFT_EXIT_SPEED = 15,
	DRIFT_REAR_FRICTION = 0.55,
	DRIFT_STEER_IN_MULT = 1.35,
	DRIFT_STEER_OUT_MULT = 1.2,
	DRIFT_LAT_ACCEL_MULT = 1.4,
	DRIFT_MIN_ANGLE = 7,
	DRIFT_STAB_TORQUE_MULT = 0.42,
	DRIFT_YAW_MULT = 1.32,
	-- Hop / Takeoff (Config.VehicleAbilities: Jump, Climb)
	HOP_NO_DOWNFORCE = 0.4, -- s po skoku bez docisku, inaczej docisk zjada skok
	HOP_MAX_AGE = 1, -- s: starszy skok (np. sprzed wsiadania) ignorujemy
	-- Lot (Climb): wznosi się na pułap, potem powoli szybuje, aż dotknie kołami ziemi
	FLY_SINK = 10, -- studs/s: tak wolno opada
	FLY_DIVE = 28, -- studs/s: tak opada, gdy kierowca trzyma wstecz (chce wylądować)
	FLY_TOUCH = 3, -- studs/s: opadanie tuż nad ziemią (miękkie lądowanie)
	FLY_FLARE = 0.9, -- 1/s: opada najwyżej tyle x wysokość nad ziemią
	FLY_PROBE = 60, -- studs w dół: stąd widzi ziemię
	FLY_GAIN = 6, -- 1/s: jak szybko dochodzi do prędkości pionowej
	FLY_MIN = 60, -- studs/s: samolot nie wisi w miejscu
	FLY_CRUISE = 95, -- studs/s bez gazu
	FLY_PUSH = 45, -- studs/s^2: ciąg i hamowanie w powietrzu
	FLY_YAW = 0.9, -- rad/s: skręt w powietrzu
	FLY_LAT_GRIP = 3, -- 1/s: leci tam, gdzie patrzy
	FLY_BANK = 25, -- stopnie: kładzie się w zakręt
	FLY_NOSE_UP = 14, -- stopnie
	FLY_NOSE_DOWN = 6,
	FLY_JUMPED = 30, -- studs w jednej klatce: ktoś przestawił auto (brama wyspy), koniec lotu
	SLIP_YAW = 5.5, -- rad/s: piruet na kałuży (Flush)
	SLIP_TORQUE = 2.5,
	ATTITUDE_GAIN = 7, -- 1/s: jak szybko nadwozie dochodzi do docelowego przechyłu
	PROBE_UP = 1.5,
	LEAN_RATE = 1.2, -- rad/s: jak szybko jednoślad pochyla się w zakręcie -- promienie gruntu pod kołami startują tyle nad osią
	ATTITUDE_MAX_RATE = 2.2, -- rad/s
	COAST_DIST = 62, -- studs: na tylu za metą wyścigu auto zwalnia do COAST_ROLL
	COAST_ROLL = 9, -- studs/s
	LONG_ACCEL_SMOOTH = 6, -- 1/s: wygładzanie przyspieszenia wzdłużnego (dla nurkowania)
}
VehicleDrive.Constants = C

-- Domyślne parametry prowadzenia. Per auto nadpisuje Config.VehicleHandling[Id].
local DEFAULT_HANDLING = {
	Weight = 1.0, -- mnożnik masy (cięższe = mocniej taranuje, trudniej je zepchnąć)
	AccelCurve = 1.6, -- kształt krzywej: wysoki = mocno do końca, niski = szybko słabnie
	TopEnd = 0.3, -- ułamek momentu przy prędkości maks.
	Brake = 2.2, -- hamowanie względem przyspieszania
	SteerMax = 32, -- stopnie, przy małej prędkości
	SteerMin = 4, -- stopnie, przy maks. prędkości
	LatGrip = 80, -- studs/s^2 maks. przyspieszenie boczne -> ogranicza skręt przy prędkości
	SteerIn = 2.2, -- pełny skręt / s
	SteerOut = 4.5, -- powrót kierownicy / s
	YawAccel = 7, -- rad/s^2: jak szybko auto zaczyna się obracać (bezwładność)
	MaxYaw = 1.9, -- rad/s
	SuspHz = 2.8, -- częstotliwość zawieszenia (niżej = bardziej miękko)
	SuspDamping = 0.55, -- współczynnik tłumienia (0.3 buja, 1 = bez bujania)
	SuspTravel = 0.6, -- studs skoku w górę/dół
	RollPerG = 4, -- stopnie przechyłu na 1 g przeciążenia bocznego (na zewnątrz)
	PitchPerG = 3, -- stopnie nurkowania/przysiadu na 1 g
	TwoWheel = false,
	LeanMax = 28, -- tylko TwoWheel: maks. pochylenie w zakręcie
}
VehicleDrive.DefaultHandling = DEFAULT_HANDLING

function VehicleDrive.GetHandling(vehicleId: string?): { [string]: any }
	local out = table.clone(DEFAULT_HANDLING)
	local per = Config.VehicleHandling and vehicleId and Config.VehicleHandling[vehicleId]
	if type(per) == "table" then
		for k, v in per do
			out[k] = v
		end
	end
	return out
end

function VehicleDrive.GetAbility(vehicleId: string?): any?
	local v = vehicleId and Config.Vehicles[vehicleId]
	return if v and v.Ability then Config.VehicleAbilities[v.Ability] else nil
end

-- Nitro from the gas station (Config.NitroFuel): every car gets faster by the same share, below the Rocket's own nitro.
function VehicleDrive.FuelBoost(vehicleId: string?): { MaxSpeed: number, Thrust: number }
	local N, v = Config.NitroFuel, Config.Vehicles[vehicleId or ""] or Config.Vehicles.scooter
	if v.Ability == "Nitro" then
		return Config.VehicleAbilities.Nitro.Boost
	end
	return { MaxSpeed = math.min(v.MaxSpeed * N.SpeedMult, N.MaxSpeed), Thrust = math.clamp(v.Accel, N.ThrustMin, N.ThrustMax) }
end

----------------------------------------------------------------------
-- Bind: znajdź części auta zbudowanego przez VehicleService
----------------------------------------------------------------------
export type Ctx = {
	Model: Model,
	Chassis: BasePart,
	Seat: VehicleSeat,
	Motors: { HingeConstraint },
	Steers: { HingeConstraint },
	Downforce: VectorForce,
	Stabilizer: AngularVelocity,
	RearWheels: { BasePart },
	WheelPts: { { x: number, z: number } }, -- pozycje kół w osiach podwozia (do promieni gruntu)
	RearNormalProps: PhysicalProperties?,
	RearDriftProps: PhysicalProperties?,
	H: { [string]: any },
	WheelR: number,
	Base: number,
	MaxSpeed: number,
	DriveTorque: number,
	MotorMaxAccel: number,
	StabTorque: number,
	Mass: number,
	CanDrift: boolean,
	Ability: { [string]: any },
	FuelBoost: { MaxSpeed: number, Thrust: number },
	-- stan
	SteerCur: number,
	CoastAccel: number?, -- hamowanie za metą wyścigu, nil = zwykła jazda
	YawCur: number, -- jednoślad: wygładzony docelowy yaw (bezwładność obrotu)
	LeanCur: number, -- jednoślad: wygładzony docelowy przechył w zakręcie
	DownCur: number,
	OnRampAt: number,
	KickUntil: number,
	HopSeen: number,
	HopUntil: number,
	Flying: boolean,
	Climbing: boolean,
	GroundY: number, -- wysokość podwozia na ostatnim gruncie; pułap lotu liczymy od niej
	LastPos: Vector3,
	SlipDir: number,
	Drifting: boolean,
	LastSpeed: number,
	LongAccel: number,
	Braking: boolean,
	Grounded: boolean,
}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false
rayParams.RespectCanCollide = true

function VehicleDrive.Bind(model: Model): Ctx?
	local chassis = model:FindFirstChild("Chassis") :: BasePart?
	local seat = model:FindFirstChild("DriverSeat") :: VehicleSeat?
	if not chassis or not seat then
		return nil
	end
	local df = chassis:FindFirstChild("Downforce") :: VectorForce?
	local stab = chassis:FindFirstChild("Stabilizer") :: AngularVelocity?
	if not df or not stab then
		return nil
	end
	local motors, steers, rear = {}, {}, {}
	for _, d in model:GetDescendants() do
		if d:IsA("HingeConstraint") then
			if d.Name:sub(1, 5) == "Motor" then
				table.insert(motors, d)
			elseif d.Name:sub(1, 5) == "Steer" then
				table.insert(steers, d)
			end
		elseif d:IsA("BasePart") and (d.Name == "WheelRL" or d.Name == "WheelRR" or d.Name == "WheelR") then
			table.insert(rear, d)
		end
	end
	-- punkty kół w osiach podwozia (koła naczepy pomijamy: inne nazwy / inny model)
	local wheelPts = {}
	for _, n in { "WheelFL", "WheelFR", "WheelRL", "WheelRR", "WheelF", "WheelR" } do
		local w = model:FindFirstChild(n)
		if w and w:IsA("BasePart") then
			local lp = chassis.CFrame:PointToObjectSpace(w.Position)
			table.insert(wheelPts, { x = lp.X, z = lp.Z })
		end
	end
	if #motors == 0 then
		return nil
	end
	local id = model:GetAttribute("VehicleId")
	local h = VehicleDrive.GetHandling(id)
	local normalProps, driftProps
	if rear[1] then
		local dens = rear[1].CurrentPhysicalProperties.Density
		normalProps = PhysicalProperties.new(dens, 2, 0, 100, 100)
		driftProps = PhysicalProperties.new(dens, C.DRIFT_REAR_FRICTION, 0, 100, 100)
	end
	local ctx: Ctx = {
		Model = model,
		Chassis = chassis,
		Seat = seat,
		Motors = motors,
		Steers = steers,
		Downforce = df,
		Stabilizer = stab,
		RearWheels = rear,
		WheelPts = wheelPts,
		RearNormalProps = normalProps,
		RearDriftProps = driftProps,
		H = h,
		WheelR = model:GetAttribute("WheelR") or 1.4,
		Base = model:GetAttribute("Wheelbase") or 6.8,
		MaxSpeed = model:GetAttribute("MaxSpeed") or 50,
		DriveTorque = model:GetAttribute("DriveTorque") or 1000,
		MotorMaxAccel = model:GetAttribute("MotorMaxAccel") or 100,
		StabTorque = model:GetAttribute("StabTorque") or 1000,
		Mass = model:GetAttribute("Mass") or 200,
		CanDrift = not h.TwoWheel and #rear > 0,
		Ability = VehicleDrive.GetAbility(id) or {},
		FuelBoost = VehicleDrive.FuelBoost(id),
		SteerCur = 0,
		YawCur = 0,
		LeanCur = 0,
		DownCur = 0,
		OnRampAt = 0,
		KickUntil = 0,
		HopSeen = model:GetAttribute("HopAt") or 0,
		HopUntil = 0,
		Flying = false,
		Climbing = false,
		GroundY = chassis.Position.Y,
		LastPos = chassis.Position,
		SlipDir = 0,
		Drifting = false,
		LastSpeed = 0,
		LongAccel = 0,
		Braking = false,
		Grounded = false,
	}
	return ctx
end

local function setDrift(ctx: Ctx, on: boolean)
	if ctx.Drifting == on then
		return
	end
	ctx.Drifting = on
	local props = if on then ctx.RearDriftProps else ctx.RearNormalProps
	if props then
		for _, w in ctx.RearWheels do
			if w.Parent then
				w.CustomPhysicalProperties = props
			end
		end
	end
end

local function moveToward(cur: number, target: number, maxStep: number): number
	local d = target - cur
	if math.abs(d) <= maxStep then
		return target
	end
	return cur + math.sign(d) * maxStep
end

-- Cały pojazd (podwozie, koła, zawieszenie = osobne bryły na więzach) dostaje tę samą prędkość w górę.
local function launch(ctx: Ctx, speedUp: number)
	local done: { [BasePart]: boolean } = {}
	for _, d in ctx.Model:GetDescendants() do
		if d:IsA("BasePart") then
			local root = d.AssemblyRootPart or d
			if not done[root] then
				done[root] = true
				local v = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, 0) + speedUp, v.Z)
			end
		end
	end
end

----------------------------------------------------------------------
-- Step
-- input: Throttle/Steer z VehicleSeat (-1..1), Handbrake, Driver (postać kierowcy albo nil)
----------------------------------------------------------------------
export type Input = {
	Throttle: number,
	Steer: number,
	Handbrake: boolean,
	Driver: Model?,
}

function VehicleDrive.Step(ctx: Ctx, input: Input, dt: number)
	local ch = ctx.Chassis
	local h = ctx.H
	local r = ctx.WheelR
	local now = os.clock()
	local hasDriver = input.Driver ~= nil

	local vel = ch.AssemblyLinearVelocity
	local cf = ch.CFrame
	local speed = vel:Dot(cf.LookVector) -- >0 do przodu
	local absSpeed = vel.Magnitude

	-- wygładzone przyspieszenie wzdłużne (do nurkowania przy hamowaniu)
	if dt > 0 then
		local rawAcc = (speed - ctx.LastSpeed) / dt
		local k = 1 - math.exp(-dt * C.LONG_ACCEL_SMOOTH)
		ctx.LongAccel += (math.clamp(rawAcc, -400, 400) - ctx.LongAccel) * k
	end
	ctx.LastSpeed = speed

	-- start wyścigu: do HoldUntil auto stoi na hamulcu, u wszystkich rusza w tej samej chwili (RaceService)
	local serverNow = workspace:GetServerTimeNow()
	local held = hasDriver and (ctx.Model:GetAttribute("HoldUntil") or 0) > serverNow
	-- za metą: auto samo hamuje i toczy się dalej prosto (RaceService, scenka w UI/RaceFinish)
	local coasting = hasDriver and (ctx.Model:GetAttribute("CoastUntil") or 0) > serverNow
	if not coasting then
		ctx.CoastAccel = nil
	elseif not ctx.CoastAccel then
		ctx.CoastAccel = math.clamp((speed * speed - C.COAST_ROLL ^ 2) / (2 * C.COAST_DIST), 10, 260)
	end
	local throttle = if hasDriver and not held and not coasting then math.clamp(input.Throttle, -1, 1) else 0
	local steer = 0
	if hasDriver and not coasting then
		steer = input.Steer
		if math.abs(steer) < C.STEER_DEADZONE then
			steer = 0
		else
			steer = math.sign(steer) * (math.abs(steer) - C.STEER_DEADZONE) / (1 - C.STEER_DEADZONE)
		end
		steer = math.clamp(steer, -1, 1)
	end
	local handbrake = hasDriver and not coasting and (input.Handbrake or held)

	-- drift (histereza jak wcześniej na serwerze)
	local wantDrift = false
	if handbrake and ctx.CanDrift then
		if absSpeed > C.DRIFT_ENTER_SPEED or (ctx.Drifting and absSpeed >= C.DRIFT_EXIT_SPEED) then
			wantDrift = true
		end
	end
	-- kałuża (Flush): tył traci przyczepność i auto robi piruet w stronę, w którą skręcało
	local slipping = hasDriver and not h.TwoWheel and (ctx.Model:GetAttribute("SlipUntil") or 0) > serverNow
	if slipping then
		wantDrift = ctx.CanDrift
		if ctx.SlipDir == 0 then
			ctx.SlipDir = if ctx.SteerCur < 0 then -1 else 1
		end
		steer = ctx.SlipDir
	else
		ctx.SlipDir = 0
	end
	setDrift(ctx, wantDrift)
	local drifting = ctx.Drifting

	-- skok: serwer ustawia HopAt, prędkość dodaje ten, kto ma ownership (inaczej by nie zadziałało)
	-- HopAt = 0: serwer kończy lot (JetFlight)
	local climb = ctx.Ability.Climb
	local pos = ch.Position
	if not hasDriver or (pos - ctx.LastPos).Magnitude > C.FLY_JUMPED + absSpeed * dt * 2 then
		ctx.Flying = false
	end
	ctx.LastPos = pos
	local hopAt = ctx.Model:GetAttribute("HopAt") or 0
	if hopAt ~= ctx.HopSeen then
		ctx.HopSeen = hopAt
		ctx.Flying = false
		if hasDriver and serverNow - hopAt < C.HOP_MAX_AGE then
			-- ponowny start w powietrzu: tylko wraca na pułap, nie wyżej
			local room = if climb then ctx.GroundY + climb - pos.Y else math.huge
			if room > 15 then
				launch(ctx, ctx.Ability.Jump or 0)
				vel = ch.AssemblyLinearVelocity
			end
			ctx.HopUntil = now + C.HOP_NO_DOWNFORCE
			ctx.Flying = climb ~= nil
			ctx.Climbing = ctx.Flying
		end
	end

	local boost = if ctx.Model:GetAttribute("FuelActive") == true then ctx.FuelBoost else ctx.Ability.Boost
	local nitroOn = not coasting and boost ~= nil and ctx.Model:GetAttribute("NitroActive") == true
	local maxSpeed = if nitroOn then boost.MaxSpeed else ctx.MaxSpeed
	local accelMult = if nitroOn then C.NITRO_ACCEL_MULT else 1
	local torque = ctx.DriveTorque * accelMult
	local motorMaxAccel = ctx.MotorMaxAccel * accelMult

	-- krzywa momentu: pełny kop na starcie, słabnie ku prędkości maks.
	local frac = math.clamp(math.abs(speed) / math.max(maxSpeed, 1), 0, 1)
	local curve = 1 - (1 - h.TopEnd) * (frac ^ h.AccelCurve)

	-- pomoc pod górkę: dodatkowy moment = składowa grawitacji wzdłuż kierunku jazdy
	local g = workspace.Gravity
	local slope = cf.LookVector.Y -- >0 nos w górę
	local uphill = if throttle > 0 then slope elseif throttle < 0 then -slope else 0
	local hillTorque = 0
	if hasDriver and uphill > C.HILL_MIN_SLOPE and cf.UpVector.Y > 0.5 then
		local mass = math.max(ch.AssemblyMass, ctx.Mass)
		hillTorque = mass * g * math.min(uphill, 0.6) * C.HILL_ASSIST * r / #ctx.Motors
	end

	local braking = false
	for _, m in ctx.Motors do
		if math.abs(m.MotorMaxAcceleration - motorMaxAccel) > 0.1 then
			m.MotorMaxAcceleration = motorMaxAccel
		end
		if (throttle > 0 and speed < -2) or (throttle < 0 and speed > 2) then
			braking = true
			m.AngularVelocity = 0
			m.MotorMaxTorque = torque * h.Brake
		elseif handbrake and throttle == 0 then
			braking = true
			m.AngularVelocity = 0
			m.MotorMaxTorque = torque * h.Brake
		elseif throttle > 0 then
			m.AngularVelocity = -throttle * maxSpeed / r
			m.MotorMaxTorque = torque * curve + hillTorque
		elseif throttle < 0 then
			local revSpeed = math.max(ctx.MaxSpeed * C.REVERSE_MULT, C.REVERSE_MIN)
			m.AngularVelocity = -throttle * revSpeed / r
			m.MotorMaxTorque = torque + hillTorque
		else
			m.AngularVelocity = 0
			m.MotorMaxTorque = if coasting then 0 else torque * (if hasDriver then C.COAST_BRAKE else C.PARK_BRAKE)
		end
	end
	ctx.Braking = braking or handbrake

	-- kierownica: wygładzona, wolniejsza przy prędkości
	local speedFrac = math.clamp(math.abs(speed) / math.max(ctx.MaxSpeed, 1), 0, 1)
	local rateScale = 1 + (C.STEER_RATE_HIGH_SPEED - 1) * speedFrac
	local rateIn = h.SteerIn * rateScale * (if drifting then C.DRIFT_STEER_IN_MULT else 1)
	local rateOut = h.SteerOut * (if drifting then C.DRIFT_STEER_OUT_MULT else 1)
	local cur = ctx.SteerCur
	local rate = if (steer == 0 or (cur ~= 0 and math.sign(steer) ~= math.sign(cur))) then rateOut else rateIn
	cur = moveToward(cur, steer, rate * dt)
	ctx.SteerCur = cur

	-- kąt skrętu ograniczony przyczepnością boczną: tan(kąt) = L * a / v^2
	local vAbs = math.max(math.abs(speed), 1)
	local latAccel = h.LatGrip * (if drifting then C.DRIFT_LAT_ACCEL_MULT else 1)
	local minAngle = if drifting then math.max(C.DRIFT_MIN_ANGLE, h.SteerMin) else h.SteerMin
	if vAbs > ctx.MaxSpeed then
		-- powyżej zwykłej prędkości maks. (nitro) kierownica łagodnieje, inaczej muśnięcie = szarpnięcie
		minAngle *= (ctx.MaxSpeed / vAbs) ^ 2
	end
	local latAngle = math.deg(math.atan(ctx.Base * latAccel / (vAbs * vAbs)))
	local maxAngle = math.clamp(latAngle, minAngle, h.SteerMax)
	local wheelAngle = -cur * maxAngle -- dodatni = w lewo
	for _, s in ctx.Steers do
		if math.abs(s.TargetAngle - wheelAngle) > 0.05 or (wheelAngle == 0 and s.TargetAngle ~= 0) then
			s.TargetAngle = wheelAngle
		end
	end

	-- grunt / rampa / docisk
	local exclude: { Instance } = { ctx.Model }
	if input.Driver then
		table.insert(exclude, input.Driver)
	end
	rayParams.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(ch.Position, -cf.UpVector * (r + 2.5), rayParams)
	local twoWheel = h.TwoWheel == true

	-- grunt pod każdym kołem: z tego liczymy przechył/pochylenie podwozia WZGLĘDEM tego, na czym
	-- stoją koła. Wcześniej był jeden promień ze środka: przy wjeździe na rampę widział jeszcze
	-- płaski grunt i stabilizator wciskał przód auta w podjazd (utrata prędkości), a hulajnoga
	-- po wsiadaniu (przysiad tyłu) dostawała moment, który wbijał jedno koło w ziemię.
	local probeLen = C.PROBE_UP + r + (h.SuspTravel or 0.6) + 2.5
	local fSum, fN, rSum, rN, lSum, lN, rgSum, rgN = 0, 0, 0, 0, 0, 0, 0, 0
	local fZ, rZ, lX, rX = 0, 0, 0, 0
	for _, wp in ctx.WheelPts do
		local origin = cf * Vector3.new(wp.x, C.PROBE_UP, wp.z)
		local wh = workspace:Raycast(origin, -cf.UpVector * probeLen, rayParams)
		if wh then
			local d = wh.Distance - C.PROBE_UP -- odległość gruntu od płaszczyzny osi
			if wp.z < 0 then
				fSum += d
				fN += 1
				fZ += wp.z
			else
				rSum += d
				rN += 1
				rZ += wp.z
			end
			if wp.x < -0.1 then
				lSum += d
				lN += 1
				lX += wp.x
			elseif wp.x > 0.1 then
				rgSum += d
				rgN += 1
				rX += wp.x
			end
		end
	end
	local wheelHits = fN + rN

	-- lot kończy się dopiero, gdy koła dotkną ziemi (w powietrzu wiszą niżej o skok zawieszenia), resztę łapią sprężyny
	if ctx.Flying and now >= ctx.HopUntil then
		local gap = math.huge
		if hit then
			gap = hit.Distance
		end
		if fN > 0 then
			gap = math.min(gap, fSum / fN)
		end
		if rN > 0 then
			gap = math.min(gap, rSum / rN)
		end
		if gap <= r + (h.SuspTravel or 0.6) + 0.3 then
			ctx.Flying = false
		end
	end
	local flying = ctx.Flying

	-- jednoślad trzymamy stabilizatorem aż do ~78° przechyłu (wcześniej się wyłączał i hulajnoga leżała)
	local upright = cf.UpVector.Y > (if twoWheel then 0.2 else 0.5)
	local grounded = (hit ~= nil or wheelHits >= 2) and upright and not flying
	ctx.Grounded = grounded
	if grounded then
		ctx.GroundY = pos.Y
	end
	local onRamp = grounded and hit ~= nil and hit.Normal.Y < C.RAMP_NORMAL_Y and vel.Y > 3
	if onRamp then
		ctx.OnRampAt = now
	end
	local targetDown = 0
	-- jednoślad bez docisku: dociskał zawieszenie w zakręcie i przy przechyle pchał hulajnogę na zewnątrz
	if grounded and not onRamp and now >= ctx.HopUntil and not twoWheel then
		local mass = ch.AssemblyMass + ctx.Mass * 0.2
		targetDown = math.min(absSpeed, 90) * mass * 1.2
	end
	local a = 1 - math.exp(-dt * C.DOWNFORCE_SMOOTH)
	ctx.DownCur += (targetDown - ctx.DownCur) * a
	if ctx.DownCur < 1 or onRamp or now < ctx.HopUntil then
		ctx.DownCur = 0
	end
	local lift = 0
	if not grounded and hasDriver and absSpeed > C.AIR_MIN_SPEED then
		local gw = ch.AssemblyMass * g
		lift = gw * (1 - C.AIR_GRAVITY)
		if now - ctx.OnRampAt < 0.2 and ctx.KickUntil < ctx.OnRampAt then
			ctx.KickUntil = now + C.RAMP_KICK_TIME
		end
		if now < ctx.KickUntil then
			lift += gw * C.RAMP_KICK
		end
	end
	-- docisk prostopadle do auta (wcześniej w dół świata: na podjeździe ciągnął auto do tyłu)
	local force = Vector3.new(0, lift, 0) - cf.UpVector * ctx.DownCur

	-- lot samolotem: wznoszenie na pułap, powolne szybowanie, miękkie lądowanie; prędkość skręca razem z nosem
	local above = math.huge -- studs od kół do ziemi
	if flying then
		local mass = math.max(ch.AssemblyMass, ctx.Mass)
		local down = workspace:Raycast(pos, Vector3.new(0, -C.FLY_PROBE, 0), rayParams)
		if down then
			above = math.max(down.Distance - r, 0)
		end
		local room = ctx.GroundY + climb - pos.Y
		if ctx.Climbing and room < 3 then
			ctx.Climbing = false
		end
		local wantY
		if ctx.Climbing then
			wantY = math.min(room * 1.5 + 4, ctx.Ability.Jump)
		else
			local sink = if throttle < 0 then C.FLY_DIVE else C.FLY_SINK
			wantY = -math.min(sink, math.max(above * C.FLY_FLARE, C.FLY_TOUCH))
		end
		local floorY = ctx.Model:GetAttribute("KeepUp") -- nad cudzą bazą nie schodzi niżej
		if floorY then
			wantY = math.max(wantY, math.clamp((floorY - pos.Y) * 4, -C.FLY_SINK, 60))
		end
		local lookFlat = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
		local ahead = if lookFlat.Magnitude > 0.1 then lookFlat.Unit else Vector3.zero
		local side = Vector3.new(-ahead.Z, 0, ahead.X)
		local wantSpeed = if throttle > 0
			then C.FLY_CRUISE + (maxSpeed - C.FLY_CRUISE) * throttle
			else C.FLY_CRUISE + (C.FLY_CRUISE - C.FLY_MIN) * throttle
		local push = math.clamp((wantSpeed - vel:Dot(ahead)) * 2, -C.FLY_PUSH, C.FLY_PUSH)
		force = Vector3.new(0, mass * math.clamp(g + (wantY - vel.Y) * C.FLY_GAIN, 0, g * 2), 0)
			+ ahead * (mass * push)
			- side * (vel:Dot(side) * mass * C.FLY_LAT_GRIP)
	end

	-- nitro: ciąg rakiety wzdłuż osi auta przez środek masy + gaszenie poślizgu bocznego
	if nitroOn and hasDriver and grounded then
		local mass = math.max(ch.AssemblyMass, ctx.Mass)
		local fade = math.clamp((boost.MaxSpeed - speed) / C.NITRO_THRUST_FADE, 0, 1)
		local fwd = cf.LookVector
		force += fwd * (mass * boost.Thrust * fade)
		if not drifting then
			local latVel = vel:Dot(cf.RightVector)
			local latF = math.clamp(latVel * mass * C.NITRO_LAT_GRIP, -mass * 120, mass * 120)
			force -= cf.RightVector * latF
		end
	end
	-- za metą: równe hamowanie siłą (koła tylko się toczą), potem COAST_ROLL
	if coasting and grounded then
		local brake = math.clamp((speed - C.COAST_ROLL) * 8, -10, ctx.CoastAccel or 0)
		force -= cf.LookVector * (math.max(ch.AssemblyMass, ctx.Mass) * brake)
	end
	if (ctx.Downforce.Force - force).Magnitude > 1 then
		ctx.Downforce.Force = force
	end

	-- stabilizator: yaw z kinematyki + docelowy przechył nadwozia
	local stab = ctx.Stabilizer
	if (upright or flying) and (hasDriver or twoWheel) then
		local yawRate = 0
		if grounded and hasDriver then
			local baseYaw = speed * math.tan(math.rad(wheelAngle)) / ctx.Base
			local maxYaw = h.MaxYaw * (if drifting then 1.25 else 1)
			yawRate = math.clamp(baseYaw * (if drifting then C.DRIFT_YAW_MULT else 1), -maxYaw, maxYaw)
		end
		if slipping and grounded then
			yawRate = -ctx.SlipDir * C.SLIP_YAW
		elseif flying then
			yawRate = -cur * C.FLY_YAW
		end
		if twoWheel then
			-- Kukirin: stabilizator ma ogromny moment (trzyma balans), więc yaw przeskakiwał do celu
			-- w jednej klatce: muśnięcie klawisza = szarpnięcie w bok i nie dało się jechać prosto.
			-- Tu docelowy yaw narasta najwyżej o YawAccel na sekundę, jak bezwładność w autach.
			yawRate = moveToward(ctx.YawCur, yawRate, (h.YawAccel or 7) * dt)
			ctx.YawCur = yawRate
		end
		local rollRate, pitchRate = 0, 0
		if grounded then
			local n = if hit then hit.Normal else Vector3.yAxis
			-- pochylenie: z promieni pod przednimi i tylnymi kołami (płaszczyzna styku kół)
			local pitchCur
			if fN > 0 and rN > 0 then
				local span = rZ / rN - fZ / fN
				pitchCur = math.atan((fSum / fN - rSum / rN) / math.max(span, 1)) -- >0 = nos w górę
			else
				pitchCur = math.asin(math.clamp(cf.LookVector:Dot(n), -1, 1))
			end
			local rollCur -- >0 = pochylony w lewo
			if not twoWheel and lN > 0 and rgN > 0 then
				local track = rX / rgN - lX / lN
				rollCur = math.atan((rgSum / rgN - lSum / lN) / math.max(track, 1))
			else
				rollCur = math.asin(math.clamp(cf.RightVector:Dot(n), -1, 1))
			end
			local latG = speed * yawRate / g -- >0 przy skręcie w lewo
			local rollTarget
			if twoWheel then
				-- hulajnoga: pochyla się DO środka zakrętu, na postoju stoi prosto (kickstand)
				local lean = math.clamp(math.atan(latG), -math.rad(h.LeanMax), math.rad(h.LeanMax))
				-- przechył narasta płynnie (wcześniej skakał o 15° w ułamku sekundy = szarpnięcie)
				ctx.LeanCur = moveToward(ctx.LeanCur, lean, C.LEAN_RATE * dt)
				rollTarget = ctx.LeanCur
			else
				rollTarget = -math.rad(h.RollPerG) * math.clamp(latG, -1.5, 1.5)
			end
			local pitchTarget = math.rad(h.PitchPerG) * math.clamp(ctx.LongAccel / g, -1.5, 1.5)
			-- jednoślad: roll mocno (balans), pitch zwykle; pitch i tak pilnują dwa koła na ziemi
			local rollGain = if twoWheel then C.ATTITUDE_GAIN * 2 else C.ATTITUDE_GAIN
			local rollMax = if twoWheel then C.ATTITUDE_MAX_RATE * 2 else C.ATTITUDE_MAX_RATE
			rollRate = math.clamp((rollTarget - rollCur) * rollGain, -rollMax, rollMax)
			pitchRate = math.clamp((pitchTarget - pitchCur) * C.ATTITUDE_GAIN, -C.ATTITUDE_MAX_RATE, C.ATTITUDE_MAX_RATE)
			if twoWheel then
				-- pitch hulajnogi podąża za podłożem, ale bez dociskania koła w ziemię
				pitchRate *= 0.5
			end
		elseif flying then
			-- skrzydła w zakręt, nos za torem lotu, a przy ziemi równo na cztery koła
			local level = math.clamp(above / 15, 0, 1)
			local pitchCur = math.asin(math.clamp(cf.LookVector.Y, -1, 1))
			local rollCur = math.atan2(cf.RightVector.Y, cf.UpVector.Y)
			local pitchTarget = math.rad(math.clamp(vel.Y * 0.4, -C.FLY_NOSE_DOWN, C.FLY_NOSE_UP)) * level
			local rollTarget = -cur * math.rad(C.FLY_BANK) * level
			pitchRate = math.clamp((pitchTarget - pitchCur) * C.ATTITUDE_GAIN, -C.ATTITUDE_MAX_RATE, C.ATTITUDE_MAX_RATE)
			rollRate = math.clamp((rollTarget - rollCur) * C.ATTITUDE_GAIN, -C.ATTITUDE_MAX_RATE, C.ATTITUDE_MAX_RATE)
		elseif twoWheel then
			-- w powietrzu / bez gruntu pod spodem: wracaj do pionu względem świata
			local rollCur = math.asin(math.clamp(cf.RightVector.Y, -1, 1))
			rollRate = math.clamp(-rollCur * C.ATTITUDE_GAIN * 2, -4, 4)
		end
		-- osie podwozia: X = prawo (pitch), Y = góra (yaw), Z = tył (roll)
		local target = Vector3.new(pitchRate, yawRate, rollRate)
		if twoWheel or flying then
			-- (samolot w zakręcie: tak samo)
			-- Pochylona hulajnoga ma oś "góra" podwozia przechyloną o kąt przechyłu. Obrót wokół tej
			-- osi to w świecie skręt + POCHYLANIE nosa (yaw * sin przechyłu): w zakręcie stabilizator
			-- wciskał przednie albo tylne koło w ziemię i hulajnoga szarpała / stawała. Skręt liczymy
			-- więc wokół pionu (normalnej podłoża), a korekty pitch/roll wokół osi podwozia.
			local yawAxis = if grounded and hit then hit.Normal else Vector3.yAxis
			local world = yawAxis * yawRate + cf.RightVector * pitchRate + cf.ZVector * rollRate
			target = cf:VectorToObjectSpace(world)
		end
		if (stab.AngularVelocity - target).Magnitude > 0.005 then
			stab.AngularVelocity = target
		end
		local targetTorque = ctx.StabTorque * (if drifting then C.DRIFT_STAB_TORQUE_MULT else 1)
		if slipping then
			targetTorque = ctx.StabTorque * C.SLIP_TORQUE
		elseif flying or (nitroOn and hasDriver and not drifting and not twoWheel) then
			targetTorque *= C.NITRO_YAW_HOLD -- nitro: trzymaj kurs, nierówności nie skręcą auta
		end
		if math.abs(stab.MaxTorque - targetTorque) > 1 then
			stab.MaxTorque = targetTorque
		end
	elseif stab.MaxTorque ~= 0 then
		ctx.YawCur = 0
		ctx.LeanCur = 0
		stab.MaxTorque = 0
		stab.AngularVelocity = Vector3.zero
	end
end

return VehicleDrive
