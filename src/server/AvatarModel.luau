-- AvatarModel: a player's own avatar as a prop (MonumentService, FlexService).
--   Load(userId) -> Model?          yields (web calls), nil = failed. Scripts and sounds removed, nothing collides, root anchored
--   Stand(model, cf, height)        scales it to `height` studs, feet at cf, front = cf's -Z
local Players = game:GetService("Players")

local AvatarModel = {}

function AvatarModel.Load(userId: number): Model?
	local ok, m = pcall(function()
		return Players:CreateHumanoidModelFromUserId(userId)
	end)
	if not ok or typeof(m) ~= "Instance" then
		return nil
	end
	local model = m :: Model
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not hum or not root or not root:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.EvaluateStateMachine = false
	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	root.Anchored = true
	return model
end

function AvatarModel.Stand(model: Model, cf: CFrame, height: number)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	-- measured on the body only: hats and wings must not shrink the statue or lift its feet
	local function put(up: number)
		model:PivotTo(cf * CFrame.new(0, up, 0) * root.CFrame:ToObjectSpace(model:GetPivot()))
	end
	local function body(): (number, number)
		local lo, hi = math.huge, -math.huge
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") then
				lo = math.min(lo, p.Position.Y - p.Size.Y / 2)
				hi = math.max(hi, p.Position.Y + p.Size.Y / 2)
			end
		end
		return lo, hi
	end
	put(0)
	local lo, hi = body()
	model:ScaleTo(model:GetScale() * height / math.max(1, hi - lo))
	put(0)
	lo = body()
	put(cf.Position.Y - lo)
end

return AvatarModel
