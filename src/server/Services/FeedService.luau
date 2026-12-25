-- FeedService: HONKLE, the parody social app on the player's phone (client UI/Feed, texts: server/FeedLines).
-- Posts are about what really happened on this server (every NewsService.Report, DELAY seconds later, so nothing is
-- a spoiler) and from influencers standing in the players' bases. All text comes from the lists: a player can only
-- like a post and leave ONE ready-made comment under it. Likes give nothing, on purpose.
--
-- Quiet by design: no toast, no sound, no red badge. Posts are sent only to players who have the phone open; for
-- everybody else there is just the workspace attribute FeedSeq (id of the newest post about the server), which the
-- client turns into a small dot on the Phone tile.
--
-- Remote FeedAction (client): "Open" | "Close" | "Like" (again = take it back) | "Comment", postId
-- Remote FeedState (server): { Kind = "All", Posts (newest first), Liked = {id}, Said = {id} } | { Kind = "Post", Post }
--   | { Kind = "Update", Id, Likes, LikedBy?, Comment? }
-- API (. and :): Force(player) (dev console)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Chatter = require(ReplicatedStorage.Shared.InfluencerChatter)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Lines = require(script.Parent.Parent.FeedLines)
local NewsLines = require(script.Parent.Parent.NewsLines)

local FeedService = {}

local DELAY = 12 -- the banner or scene of the event is over by then (same as NewsService)
local MAX_NEWS = 20
local MAX_STARS = 20
local STARS_PER_PLAYER = 5
local KIND_COOLDOWN = 45 -- s between two posts of one kind about one player (rebirths, Secrets... always pass)
local STAR_EVERY = 75 -- s: an influencer of somebody random posts
local OWN_EVERY = 60 -- s: opening the phone brings something new from your own influencers
local QUIET_GAP = 100 -- s without news -> somebody posts nonsense
local OPEN_GAP = 1.5
local ACTION_GAP = 0.15
local MAX_REAL_COMMENTS = 10

export type Comment = { By: string, Text: string, Real: boolean? }
export type Post = {
	Id: number,
	Kind: string,
	Name: string,
	Handle: string,
	Emoji: string?, -- avatar of a made-up account
	Color: Color3?,
	Star: string?, -- avatar of an influencer
	Mutation: string?,
	Owner: number?, -- UserId of the player whose influencer it is
	Text: string,
	Pic: { Emoji: string, Colors: { Color3 }, Star: string? }?,
	At: number, -- server time
	Crowd: number, -- made-up likes it will have in the end, the client lets them grow
	Likes: number, -- real ones
	LikedBy: string?,
	Comments: { Comment },
}
type Hidden = { Likes: { [number]: string }, Said: { [number]: boolean }, Real: number }
type Pending = { At: number, Kind: string, Vars: { [string]: string } }

local news: { Post } = {} -- newest first
local stars: { Post } = {}
local hidden: { [number]: Hidden } = {} -- [post id], never sent
local pending: { Pending } = {}
local viewers: { [Player]: boolean } = {}
local lastKind: { [Player]: { [string]: number } } = {}
local lastOwn: { [Player]: number } = {}
local lastOpen: { [Player]: number } = {}
local lastAction: { [Player]: number } = {}
local bags: { [any]: { any } } = {}
local lastId = 0
local lastNewsAt = -math.huge
local lastStarAt = 0
local rng = Random.new()

-- every line of a list once before any repeats
local function draw(list: { any }): any
	local bag = bags[list]
	if not bag or #bag == 0 then
		bag = table.clone(list)
		bags[list] = bag
	end
	return table.remove(bag, rng:NextInteger(1, #bag))
end

local function fill(text: string, vars: { [string]: string }): string
	return (string.gsub(text, "{(%a)}", vars))
end

local function send(player: Player, state: any)
	Remotes.Event("FeedState"):FireClient(player, state)
end

local function sendViewers(state: any)
	for player in viewers do
		send(player, state)
	end
end

local function handleOf(name: string): string
	return (string.gsub(string.gsub(string.lower(name), "[^%w]+", "_"), "^_*(.-)_*$", "%1"))
end

local function comments(own: { string }, extra: { string }?): { Comment }
	local out: { Comment } = {}
	local used: { [string]: boolean } = {}
	for i = 1, rng:NextInteger(2, 3) do
		local list = if i == 1 then own elseif extra and i == 2 then extra else Lines.Comments
		local by, text = draw(Lines.Handles), draw(list)
		if not used[by] and not used[text] then
			used[by], used[text] = true, true
			table.insert(out, { By = by, Text = text })
		end
	end
	return out
end

local function drop(list: { Post }, index: number)
	local post = table.remove(list, index)
	if post then
		hidden[post.Id] = nil
	end
end

local function publish(post: any, age: number?): Post
	lastId += 1
	post.Id = lastId
	post.At = Workspace:GetServerTimeNow() - (age or 0)
	post.Likes = 0
	hidden[post.Id] = { Likes = {}, Said = {}, Real = 0 }
	if post.Owner then
		table.insert(stars, 1, post)
		local mine = 0
		for i, p in stars do
			mine += if p.Owner == post.Owner then 1 else 0
			if mine > STARS_PER_PLAYER then
				drop(stars, i)
				break
			end
		end
		if #stars > MAX_STARS then
			drop(stars, #stars)
		end
	else
		table.insert(news, 1, post)
		if #news > MAX_NEWS then
			drop(news, #news)
		end
	end
	sendViewers({ Kind = "Post", Post = post })
	return post
end

local function account(id: string): any
	local a = Lines.Accounts[id] or Lines.Accounts.news
	return { Name = a.Name, Handle = a.Handle, Emoji = a.Emoji, Color = a.Color }
end

----------------------------------------------------------------------
-- News
----------------------------------------------------------------------
local function publishNews(item: Pending)
	local kind = Lines.Kinds[item.Kind]
	local starId: string? = item.Vars.id
	if starId and not Config.Influencers[starId] then
		starId = nil
	end
	local post: any
	if kind then
		local line = draw(kind.Posts)
		if line.By == "star" and not starId then
			for _, other in kind.Posts do -- nobody to speak for: an account tells it
				if other.By ~= "star" then
					line = other
					break
				end
			end
		end
		if line.By == "star" then
			if not starId then
				return
			end
			local name = Config.Influencers[starId].Name
			post = { Name = name, Handle = handleOf(name), Star = starId }
		else
			post = account(line.By)
		end
		post.Text = fill(line.Text, item.Vars)
	else
		local def = NewsLines.Kinds[item.Kind]
		if not def then
			return
		end
		kind = Lines.Other
		post = account("news")
		post.Text = fill(draw(def.Lines), item.Vars)
	end
	post.Kind = item.Kind
	post.Pic = { Emoji = kind.Emoji, Colors = kind.Colors, Star = starId }
	post.Crowd = rng:NextInteger(900, if kind.Always then 90_000 else 14_000)
	post.Comments = comments(kind.Comments)
	lastNewsAt = os.clock()
	publish(post)
	Workspace:SetAttribute("FeedSeq", post.Id)
end

local function onReport(kind: string, player: Player?, vars: { [string]: any }?)
	local def = Lines.Kinds[kind]
	local now = os.clock()
	if player and not (def and def.Always) then
		local mine = lastKind[player] or {}
		if now - (mine[kind] or -math.huge) < KIND_COOLDOWN then
			return
		end
		mine[kind] = now
		if player.Parent ~= nil then
			lastKind[player] = mine
		end
	end
	local v: { [string]: string } = { p = if player then player.DisplayName else "Somebody" }
	for k, x in vars or {} do
		v[k] = tostring(x)
	end
	table.insert(pending, { At = now + DELAY, Kind = kind, Vars = v })
	if #pending > MAX_NEWS then
		table.remove(pending, 1)
	end
end

local function publishQuiet(age: number?)
	local line = draw(Lines.Quiet)
	local post = account(line.By)
	post.Kind, post.Text = "quiet", line.Text
	post.Crowd = rng:NextInteger(12, 2_400)
	post.Comments = comments(Lines.Comments)
	lastNewsAt = os.clock()
	publish(post, age)
end

----------------------------------------------------------------------
-- Posts from the bases
----------------------------------------------------------------------
local function publishStar(player: Player, age: number?): boolean
	local service = Registry.InfluencerService
	local ok, placed = pcall(function()
		return service.GetPlaced(player)
	end)
	if not ok or type(placed) ~= "table" or #placed == 0 then
		return false
	end
	-- somebody who did not just post, if there is anybody
	local recent: { [string]: boolean } = {}
	for _, p in stars do
		if p.Owner == player.UserId and p.Star then
			recent[p.Star] = true
		end
	end
	local pool = {}
	for _, record in placed do
		if not recent[record.Id] then
			table.insert(pool, record)
		end
	end
	if #pool == 0 then
		pool = placed
	end
	local record = pool[rng:NextInteger(1, #pool)]
	local inf = Config.Influencers[record.Id]
	local theme = Chatter.ThemeOf(record.Id)
	local text: string
	local roll = rng:NextNumber()
	if Chatter.Silent[record.Id] then
		text = inf.Quote
	elseif roll < 0.55 then
		text = draw(Lines.Star)
	elseif roll < 0.75 and Lines.StarTheme[theme] then
		text = draw(Lines.StarTheme[theme])
	else
		text = draw(if inf.Fusion then Chatter.Hybrid else Chatter.Theme[theme])
	end
	local income = service.GetRecordIncome(record)
	local rarity = Config.Rarities[inf.Rarity]
	local order = if rarity then rarity.Order else 1
	publish({
		Kind = "star",
		Name = inf.Name,
		Handle = handleOf(inf.Name),
		Star = record.Id,
		Mutation = record.Mutation,
		Owner = player.UserId,
		Text = fill(text, { p = player.DisplayName, m = "$" .. Config.FormatNumber(income) }),
		Crowd = math.floor(rng:NextNumber(20, 90) * 3 ^ order),
		Comments = comments(Lines.StarComments),
	}, age)
	return true
end

local function freshOwn(player: Player)
	local now = os.clock()
	local last = lastOwn[player]
	if last and now - last < OWN_EVERY then
		return
	end
	-- nothing in the base yet = try again next time
	if publishStar(player, if last then 0 else rng:NextInteger(20, 50)) then
		lastOwn[player] = now
		if not last then
			publishStar(player, rng:NextInteger(2, 15))
		end
	end
end

----------------------------------------------------------------------
-- The phone
----------------------------------------------------------------------
local function find(id: any): Post?
	if type(id) ~= "number" or not hidden[id] then
		return nil
	end
	for _, list in { news, stars } do
		for _, post in list do
			if post.Id == id then
				return post
			end
		end
	end
	return nil
end

local function open(player: Player)
	freshOwn(player)
	local all = table.clone(news)
	table.move(stars, 1, #stars, #all + 1, all)
	table.sort(all, function(a, b)
		if a.At ~= b.At then
			return a.At > b.At
		end
		return a.Id > b.Id
	end)
	local liked, said = {}, {}
	for id, h in hidden do
		if h.Likes[player.UserId] then
			table.insert(liked, id)
		end
		if h.Said[player.UserId] then
			table.insert(said, id)
		end
	end
	viewers[player] = true -- after freshOwn: its posts are in the list already
	send(player, { Kind = "All", Posts = all, Liked = liked, Said = said })
end

local function like(player: Player, post: Post)
	local h = hidden[post.Id]
	if h.Likes[player.UserId] then
		h.Likes[player.UserId] = nil
		post.Likes -= 1
		if post.LikedBy == player.DisplayName then
			local _, other = next(h.Likes)
			post.LikedBy = other
		end
	else
		h.Likes[player.UserId] = player.DisplayName
		post.Likes += 1
		post.LikedBy = player.DisplayName
	end
	sendViewers({ Kind = "Update", Id = post.Id, Likes = post.Likes, LikedBy = post.LikedBy })
end

local function say(player: Player, post: Post)
	local h = hidden[post.Id]
	if h.Said[player.UserId] or h.Real >= MAX_REAL_COMMENTS then
		return
	end
	h.Said[player.UserId] = true
	h.Real += 1
	local comment = { By = player.DisplayName, Text = draw(Lines.PlayerComments), Real = true }
	table.insert(post.Comments, comment)
	sendViewers({ Kind = "Update", Id = post.Id, Likes = post.Likes, LikedBy = post.LikedBy, Comment = comment })
end

local function onAction(player: Player, action: any, id: any)
	local now = os.clock()
	if action == "Close" then
		viewers[player] = nil
		return
	elseif action == "Open" then
		if now - (lastOpen[player] or -math.huge) >= OPEN_GAP then
			lastOpen[player] = now
			open(player)
		else
			viewers[player] = true -- closed and opened again: the client still has the list
		end
		return
	end
	if now - (lastAction[player] or -math.huge) < ACTION_GAP then
		return
	end
	lastAction[player] = now
	local post = find(id)
	if not post then
		return
	end
	if action == "Like" then
		like(player, post)
	elseif action == "Comment" then
		say(player, post)
	end
end

----------------------------------------------------------------------
-- Clock
----------------------------------------------------------------------
local function step()
	local now = os.clock()
	while pending[1] and now >= pending[1].At do
		publishNews(table.remove(pending, 1) :: Pending)
	end
	if now - lastNewsAt >= QUIET_GAP then
		publishQuiet()
	end
	if now - lastStarAt >= STAR_EVERY then
		lastStarAt = now
		local all = Players:GetPlayers()
		if #all > 0 then
			publishStar(all[rng:NextInteger(1, #all)])
		end
	end
end

-- dev console: everything that waits, one post of your influencers and one line of nonsense, now
function FeedService.Force(player: Player)
	for _, item in pending do
		item.At = 0
	end
	step()
	publishStar(player)
	publishQuiet()
	Workspace:SetAttribute("FeedSeq", lastId)
end

function FeedService:Init()
	for i = 6, 1, -1 do -- a new server is not an empty app
		publishQuiet(i * rng:NextInteger(400, 700))
	end
	Remotes.Event("FeedAction").OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player)
		viewers[player] = nil
		for _, map in { lastKind, lastOwn, lastOpen, lastAction } :: { any } do
			map[player] = nil
		end
	end)
	local newsService = Registry.NewsService
	if newsService and newsService.Listen then
		newsService.Listen(onReport)
	end
end

function FeedService:Start()
	while true do
		local ok, err = pcall(step)
		if not ok then
			warn("[FeedService] " .. tostring(err))
		end
		task.wait(1)
	end
end

local force = FeedService.Force
FeedService.Force = function(first: any, ...: any)
	if first == FeedService then
		return force(...)
	end
	return force(first)
end

return FeedService
