-- LeaderboardService: globalne rankingi Top N (Config.Leaderboards) w kręgu wokół Crate Market (środek Creator Island).
--   * Zapis: co WriteEvery s (i przy wyjściu gracza) statystyki graczy online -> OrderedDataStore
--     (jeden store na tablicę, klucz = UserId). Kasa zapisywana logarytmicznie (Log = true).
--   * Odczyt: co RefreshEvery s GetSortedAsync(false, TopN) dla każdej tablicy.
--   * Na żywo: co LiveEvery s wartości graczy online nakładane na wynik z DataStore,
--     więc tablice działają też w Studio bez dostępu do API (wtedy tylko gracze z serwera).
--   * Tablice: workspace.Leaderboards.<Id> (Part z SurfaceGui po obu stronach), budowane w Start.
-- Wszystkie wywołania DataStore w pcall; brak dostępu = ciche przejście na tryb "tylko ten serwer".
--
-- API:
--   LeaderboardService.GetTop(boardId) -> { { UserId, Name, Value } }   -- aktualny Top N
--   LeaderboardService.GetValue(player, boardId) -> number              -- wartość gracza (z danych)
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)

local LB = Config.Leaderboards
local LOG_SCALE = 1e12 -- log10(x + 1) * 1e12 mieści się w int64 do ~1e7000

local LeaderboardService = {}

type Entry = { UserId: number, Name: string, Value: number }
type Board = {
	Def: any,
	Store: OrderedDataStore?,
	Stored: { [number]: number }, -- UserId -> wartość z ostatniego odczytu DataStore
	Top: { Entry },
	Rows: { { Rank: TextLabel, Name: TextLabel, Value: TextLabel, Frame: Frame } },
	RowsBack: { { Rank: TextLabel, Name: TextLabel, Value: TextLabel, Frame: Frame } },
	Status: { TextLabel },
}

local boards: { Board } = {}
local byId: { [string]: Board } = {}
local nameCache: { [number]: string } = {}
local lastWritten: { [Player]: { [string]: number } } = {}
local storesOk = true

----------------------------------------------------------------------
-- Wartości
----------------------------------------------------------------------
local function readStat(data: any, path: string): number
	local v = data
	for key in string.gmatch(path, "[^%.]+") do
		if type(v) ~= "table" then
			return 0
		end
		v = v[key]
	end
	if type(v) ~= "number" or v ~= v or v == math.huge or v < 0 then
		return 0
	end
	return v
end

local function encode(def: any, value: number): number
	if def.Log then
		return math.floor(math.log10(value + 1) * LOG_SCALE)
	end
	return math.floor(value)
end

local function decode(def: any, stored: number): number
	if def.Log then
		return math.max(0, 10 ^ (stored / LOG_SCALE) - 1)
	end
	return stored
end

local function getData(player: Player): any
	local ds = Registry.DataService
	return ds and ds.Get(player)
end

local function saveDisabled(player: Player): boolean
	local ds = Registry.DataService
	if not ds or not ds.IsSaveDisabled then
		return false
	end
	local ok, res = pcall(ds.IsSaveDisabled, player)
	return ok and res == true
end

----------------------------------------------------------------------
-- Nazwy graczy (cache, pcall)
----------------------------------------------------------------------
local function nameOf(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		nameCache[userId] = p.DisplayName
		return p.DisplayName
	end
	local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	if ok and type(name) == "string" then
		nameCache[userId] = name
		return name
	end
	return "Player " .. tostring(userId)
end

----------------------------------------------------------------------
-- Tablice w świecie
----------------------------------------------------------------------
local BOARD_W, BOARD_H = 18, 22
local BG = Color3.fromRGB(16, 18, 28)
local ROW_BG = Color3.fromRGB(30, 33, 48)
local MEDALS = { Color3.fromRGB(255, 210, 70), Color3.fromRGB(210, 220, 235), Color3.fromRGB(230, 150, 90) }

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function label(parent: Instance, text: string, color: Color3, font: Enum.Font, xAlign: Enum.TextXAlignment?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextColor3 = color
	t.Font = font
	t.TextScaled = true
	t.TextXAlignment = xAlign or Enum.TextXAlignment.Center
	t.Parent = parent
	return t
end

-- Jedna strona tablicy (SurfaceGui na danej ścianie). Zwraca wiersze i etykietę statusu.
local function buildFace(screen: Part, face: Enum.NormalId, def: any)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 30
	sg.LightInfluence = 0
	sg.MaxDistance = 250
	sg.Parent = screen

	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = BG
	root.BorderSizePixel = 0
	root.Parent = sg
	local stroke = Instance.new("UIStroke")
	stroke.Color = def.Color
	stroke.Thickness = 10
	stroke.Parent = root

	local title = label(root, def.Title, def.Color, Enum.Font.FredokaOne)
	title.Size = UDim2.fromScale(0.92, 0.11)
	title.Position = UDim2.fromScale(0.04, 0.02)
	title.TextStrokeTransparency = 0.4

	local sub = label(root, "GLOBAL TOP " .. LB.TopN, Color3.fromRGB(170, 175, 200), Enum.Font.GothamBold)
	sub.Size = UDim2.fromScale(0.92, 0.04)
	sub.Position = UDim2.fromScale(0.04, 0.13)

	local rows = {}
	local top, rowH, gap = 0.19, 0.068, 0.008
	for i = 1, LB.TopN do
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(0.92, rowH)
		f.Position = UDim2.fromScale(0.04, top + (i - 1) * (rowH + gap))
		f.BackgroundColor3 = ROW_BG
		f.BorderSizePixel = 0
		f.Parent = root
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.25, 0)
		corner.Parent = f

		local rank = label(f, "#" .. i, MEDALS[i] or Color3.fromRGB(200, 205, 225), Enum.Font.FredokaOne)
		rank.Size = UDim2.fromScale(0.14, 0.8)
		rank.Position = UDim2.fromScale(0.02, 0.1)
		local name = label(f, "-", Color3.new(1, 1, 1), Enum.Font.GothamBold, Enum.TextXAlignment.Left)
		name.Size = UDim2.fromScale(0.52, 0.7)
		name.Position = UDim2.fromScale(0.18, 0.15)
		local value = label(f, "", def.Color, Enum.Font.FredokaOne, Enum.TextXAlignment.Right)
		value.Size = UDim2.fromScale(0.28, 0.75)
		value.Position = UDim2.fromScale(0.70, 0.125)
		table.insert(rows, { Rank = rank, Name = name, Value = value, Frame = f })
	end

	local status = label(root, "Loading...", Color3.fromRGB(130, 135, 160), Enum.Font.Gotham)
	status.Size = UDim2.fromScale(0.92, 0.035)
	status.Position = UDim2.fromScale(0.04, 0.955)
	return rows, status
end

local function buildBoard(folder: Folder, board: Board)
	local def = board.Def
	local model = Instance.new("Model")
	model.Name = def.Id
	local base = def.Pos
	local look = Vector3.new(def.Face.X, base.Y, def.Face.Z)
	if (look - base).Magnitude < 0.1 then
		look = base + Vector3.new(0, 0, -1)
	end
	local cf = CFrame.lookAt(base, look) -- -Z (Front) = w stronę Face

	local legH = 4
	for _, x in { -BOARD_W / 2 + 1, BOARD_W / 2 - 1 } do
		part(model, "Leg", Vector3.new(1.2, legH + 1, 1.2), cf * CFrame.new(x, (legH + 1) / 2, 0), Color3.fromRGB(40, 42, 55), Enum.Material.Metal)
	end
	local screen = part(model, "Screen", Vector3.new(BOARD_W, BOARD_H, 1), cf * CFrame.new(0, legH + BOARD_H / 2, 0), BG)
	part(model, "Glow", Vector3.new(BOARD_W + 0.6, 0.5, 1.3), cf * CFrame.new(0, legH + BOARD_H + 0.25, 0), def.Color, Enum.Material.Neon)
	model.PrimaryPart = screen

	board.Rows, board.Status[1] = buildFace(screen, Enum.NormalId.Front, def)
	board.RowsBack, board.Status[2] = buildFace(screen, Enum.NormalId.Back, def)
	model.Parent = folder
end

local function formatValue(def: any, v: number): string
	return (def.Prefix or "") .. Config.FormatNumber(v)
end

local function paintRows(board: Board, rows: { any }, me: { [number]: boolean })
	local def = board.Def
	for i, row in rows do
		local e = board.Top[i]
		if e then
			row.Name.Text = e.Name
			row.Value.Text = formatValue(def, e.Value)
			row.Frame.BackgroundColor3 = if me[e.UserId] then ROW_BG:Lerp(def.Color, 0.25) else ROW_BG
		else
			row.Name.Text = "-"
			row.Value.Text = ""
			row.Frame.BackgroundColor3 = ROW_BG
		end
	end
end

local function render(board: Board)
	if not board.Rows then
		return
	end
	local online = {}
	for _, p in Players:GetPlayers() do
		online[p.UserId] = true
	end
	paintRows(board, board.Rows, online)
	paintRows(board, board.RowsBack, online)
	local txt = if storesOk then "Updates every few minutes • online players live" else "This server only (no DataStore access)"
	for _, s in board.Status do
		s.Text = txt
	end
end

----------------------------------------------------------------------
-- Ranking: DataStore + gracze online
----------------------------------------------------------------------
local function rebuildTop(board: Board)
	local merged: { [number]: number } = {}
	for uid, v in board.Stored do
		merged[uid] = v
	end
	for _, p in Players:GetPlayers() do
		local data = getData(p)
		if data and p.UserId > 0 then
			local v = readStat(data, board.Def.Stat)
			if v > (merged[p.UserId] or 0) then
				merged[p.UserId] = v
			end
		end
	end
	local list: { Entry } = {}
	for uid, v in merged do
		if v > 0 then
			table.insert(list, { UserId = uid, Name = "", Value = v })
		end
	end
	table.sort(list, function(a, b)
		if a.Value == b.Value then
			return a.UserId < b.UserId
		end
		return a.Value > b.Value
	end)
	local top = {}
	for i = 1, math.min(LB.TopN, #list) do
		local e = list[i]
		e.Name = nameOf(e.UserId)
		top[i] = e
	end
	board.Top = top
	render(board)
end

local function refreshFromStore(board: Board)
	if not board.Store then
		return
	end
	local ok, pages = pcall(function()
		return (board.Store :: OrderedDataStore):GetSortedAsync(false, LB.TopN)
	end)
	if not ok then
		storesOk = false
		return
	end
	local okPage, page = pcall(function()
		return pages:GetCurrentPage()
	end)
	if not okPage then
		storesOk = false
		return
	end
	storesOk = true
	local stored = {}
	for _, item in page do
		local uid = tonumber(item.key)
		if uid and type(item.value) == "number" then
			stored[uid] = decode(board.Def, item.value)
		end
	end
	board.Stored = stored
end

local function writePlayer(player: Player)
	if player.UserId <= 0 or saveDisabled(player) then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	local written = lastWritten[player] or {}
	lastWritten[player] = written
	for _, board in boards do
		if board.Store then
			local enc = encode(board.Def, readStat(data, board.Def.Stat))
			if enc > 0 and written[board.Def.Id] ~= enc then
				local ok = pcall(function()
					(board.Store :: OrderedDataStore):SetAsync(tostring(player.UserId), enc)
				end)
				if ok then
					written[board.Def.Id] = enc
				else
					storesOk = false
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
function LeaderboardService.GetTop(...: any): { Entry }
	local args = { ... }
	local id = if type(args[1]) == "string" then args[1] else args[2]
	local board = byId[id]
	return if board then table.clone(board.Top) else {}
end

function LeaderboardService.GetValue(...: any): number
	local args = { ... }
	local player, id = args[1], args[2]
	if type(player) ~= "userdata" then
		player, id = args[2], args[3]
	end
	local board = byId[id]
	local data = player and getData(player)
	if not board or not data then
		return 0
	end
	return readStat(data, board.Def.Stat)
end

----------------------------------------------------------------------
-- Init / Start
----------------------------------------------------------------------
function LeaderboardService:Init()
	for _, def in LB.Boards do
		local store: OrderedDataStore? = nil
		local ok, res = pcall(function()
			return DataStoreService:GetOrderedDataStore(LB.StorePrefix .. def.Id)
		end)
		if ok then
			store = res
		else
			storesOk = false
		end
		local board: Board = { Def = def, Store = store, Stored = {}, Top = {}, Rows = nil :: any, RowsBack = nil :: any, Status = {} }
		table.insert(boards, board)
		byId[def.Id] = board
	end

	local ds = Registry.DataService
	if ds and ds.Removing then
		ds.Removing:Connect(function(player: Player)
			task.spawn(writePlayer, player)
		end)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		task.delay(5, function()
			lastWritten[player] = nil
		end)
	end)
end

function LeaderboardService:Start()
	local folder = Workspace:FindFirstChild("Leaderboards")
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Leaderboards"
	folder.Parent = Workspace
	for _, board in boards do
		local ok, err = pcall(buildBoard, folder :: Folder, board)
		if not ok then
			warn("[LeaderboardService] board build failed: " .. tostring(err))
		end
	end

	-- pierwszy odczyt
	for _, board in boards do
		refreshFromStore(board)
		rebuildTop(board)
	end

	local sinceWrite, sinceRefresh = 0, 0
	while true do
		task.wait(LB.LiveEvery)
		sinceWrite += LB.LiveEvery
		sinceRefresh += LB.LiveEvery
		if sinceWrite >= LB.WriteEvery then
			sinceWrite = 0
			for _, p in Players:GetPlayers() do
				writePlayer(p)
			end
		end
		local doRefresh = sinceRefresh >= LB.RefreshEvery
		if doRefresh then
			sinceRefresh = 0
		end
		for _, board in boards do
			if doRefresh then
				refreshFromStore(board)
			end
			local ok, err = pcall(rebuildTop, board)
			if not ok then
				warn("[LeaderboardService] " .. tostring(err))
			end
		end
	end
end

return LeaderboardService
