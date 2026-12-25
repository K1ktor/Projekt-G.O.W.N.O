-- HONKLE, the app on the player's phone. Run from the repo root with Lune: `lune run tests/feed_test`.
-- Runs the real FeedService and texts on a fake clock with fake players and influencers.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end
local function signal(): any
	local s: any = { F = {} }
	function s:Connect(f)
		table.insert(self.F, f)
	end
	function s:Fire(...)
		for _, f in self.F do
			f(...)
		end
	end
	return s
end

local now = 1000
local seqs = 0
local workspace = {
	GetServerTimeNow = function() return now end,
	SetAttribute = function(_, k) seqs += if k == "FeedSeq" then 1 else 0 end,
}
local online: { any } = {}
local players = { PlayerRemoving = signal(), GetPlayers = function() return online end }
local got: { [any]: { any } } = {}
local remotes: any = {
	FeedAction = { OnServerEvent = signal() },
	FeedState = { FireClient = function(_, p, state)
		got[p] = got[p] or {}
		table.insert(got[p], state)
	end },
}
local bases: { [any]: { any } } = {}
local listener: any
local modules: any = {
	Registry = {
		NewsService = { Listen = function(fn) listener = fn end },
		InfluencerService = {
			GetPlaced = function(p) return bases[p] or {} end,
			GetRecordIncome = function() return 1234 end,
		},
	},
	Remotes = { Event = function(n) return remotes[n] end },
	Config = {
		Influencers = {
			chad = { Name = "Chad Von Test", Rarity = "Legendary", Crate = "gold", Quote = "Hi" },
			mime = { Name = "Mime", Rarity = "Common", Crate = "basic", Quote = "..." },
		},
		Rarities = { Legendary = { Order = 5 }, Common = { Order = 1 } },
		FormatNumber = function(n) return tostring(n) end,
	},
}
local names = setmetatable({}, { __index = function(_, k) return k end })
local env: any = {
	game = { GetService = function(_, n) return if n == "Players" then players elseif n == "Workspace" then workspace else { Shared = names } end },
	script = { Parent = setmetatable({ Parent = names }, { __index = function(_, k) return k end }) },
	require = function(n) return assert(modules[n], "module " .. tostring(n)) end,
	task = { wait = function() coroutine.yield() end },
	os = { clock = function() return now end },
	warn = function(m) check(false, m) end,
	Color3 = { fromRGB = function(r, g, b) return { r, g, b } end },
	Random = { new = function()
		return {
			NextInteger = function(_, a, b) return math.random(a, b) end,
			NextNumber = function(_, a, b) return (a or 0) + math.random() * ((b or 1) - (a or 0)) end,
		}
	end },
}
local function source(path: string): any
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end
modules.InfluencerChatter = source("src/shared/InfluencerChatter.luau")
modules.InfluencerChatter.Silent.mime = true
modules.NewsLines = source("src/server/NewsLines.luau")
modules.FeedLines = source("src/server/FeedLines.luau")
local Lines, NewsLines, Chatter = modules.FeedLines, modules.NewsLines, modules.InfluencerChatter

----------------------------------------------------------------------
-- Texts
----------------------------------------------------------------------
local long = { p = string.rep("W", 20), i = "Professor Long Name", r = "Legendary", c = "the Influencer Crate", n = "999", t = "Long Track Name", m = "$999.9K" }
local function fits(where: string, text: string, max: number, known: { [string]: string })
	local filled = string.gsub(text, "{(%a)}", known)
	check(#filled <= max, where .. " too long: " .. filled)
	check(not string.find(filled, "[{}]"), where .. " unknown placeholder: " .. filled)
	check(not string.find(filled, "[\128-\255]"), where .. " only plain letters: " .. filled)
end
local function allowed(names: { string }): { [string]: string }
	local out = {}
	for _, n in names do
		out[n] = long[n]
	end
	return out
end
-- what each report really brings (NewsService, BossService, RaceService, FusionService, CloudFishingService)
local VARS = {
	secret = { "p", "i", "r", "c" }, drop = { "p", "i", "r", "c" }, fusion = { "p", "i" }, rebirth = { "p", "n" }, steal = { "p", "i" },
	crown = { "p" }, crownEnd = { "n" }, tower = { "p", "n" }, fish = { "p", "i" }, market = {}, boss = { "p" }, race = { "p", "t", "n" }, police = { "p", "n" }, firework = { "p", "i" }, join = { "p" },
}
for kind, def in Lines.Kinds do
	check(NewsLines.Kinds[kind], "kind nobody reports: " .. kind)
	check(VARS[kind], "add the vars of " .. kind .. " to this test")
	for _, line in def.Posts do
		check(line.By == "star" or Lines.Accounts[line.By], kind .. ": unknown account " .. line.By)
		fits(kind, line.Text, Lines.MAX_POST, allowed(VARS[kind] or {}))
	end
	for _, c in def.Comments do
		fits(kind .. " comment", c, Lines.MAX_COMMENT, {})
	end
end
for kind, def in NewsLines.Kinds do
	for _, text in if VARS[kind] then def.Lines else {} do
		fits("news " .. kind, text, 150, allowed(VARS[kind]))
	end
end
for _, line in Lines.Quiet do
	check(Lines.Accounts[line.By], "quiet: unknown account " .. line.By)
	fits("quiet", line.Text, Lines.MAX_POST, {})
end
for _, text in Lines.Star do
	fits("star", text, Lines.MAX_POST, allowed({ "p", "m" }))
end
for theme, list in Lines.StarTheme do
	check(Chatter.Theme[theme], "unknown theme " .. theme)
	for _, text in list do
		fits(theme, text, Lines.MAX_POST, allowed({ "p" }))
	end
end
for theme in Chatter.Theme do
	check(theme == "any" or Lines.StarTheme[theme], "no posts for theme " .. theme)
end
for name, list in { Comments = Lines.Comments, Star = Lines.StarComments, Player = Lines.PlayerComments, Other = Lines.Other.Comments } do
	for _, text in list do
		fits("comment " .. name, text, Lines.MAX_COMMENT, {})
	end
end

----------------------------------------------------------------------
-- Service
----------------------------------------------------------------------
local Feed = source("src/server/Services/FeedService.luau")
Feed:Init()
local loop = coroutine.create(function() Feed:Start() end)
local function advance(sec: number)
	for _ = 1, sec do
		now += 1
		local ok, err = coroutine.resume(loop)
		assert(ok, err)
	end
end
local function player(id: number, name: string): any
	local p = { UserId = id, DisplayName = name, Parent = players }
	table.insert(online, p)
	return p
end
local function act(p: any, ...)
	now += 1
	remotes.FeedAction.OnServerEvent:Fire(p, ...)
end
local function last(p: any): any
	return got[p] and got[p][#got[p]]
end
local function open(p: any): { any }
	act(p, "Close")
	now += 2
	act(p, "Open")
	check(last(p).Kind == "All", "Open answers with the list")
	return last(p).Posts
end
local function count(posts: { any }, kind: string): number
	local n = 0
	for _, post in posts do
		n += if post.Kind == kind then 1 else 0
	end
	return n
end

local ann, bob = player(1, "Ann%1{i}"), player(2, "Bob")
local posts = open(ann)
check(#posts == 6, "a new server has posts, got " .. #posts)
check(count(posts, "star") == 0, "no influencers, no star posts")
for i = 2, #posts do
	check(posts[i - 1].At >= posts[i].At, "newest first")
end
check(next(got[bob] or {}) == nil, "nothing is sent to a closed phone")

-- a drop comes after the reveal, once per player, with the name unchanged
local before = seqs
for _ = 1, 5 do
	listener("drop", ann, { i = "Chad Von Test", id = "chad", r = "Legendary", c = "the Gold Crate" })
end
advance(10)
check(count(open(ann), "drop") == 0, "drop shown too early")
advance(5)
posts = open(ann)
check(count(posts, "drop") == 1, "drop shown " .. count(posts, "drop") .. " times")
check(seqs == before + 1, "one new-post mark")
local dropPost: any
for _, post in posts do
	if post.Kind == "drop" then
		dropPost = post
		check(string.find(post.Text, "Ann%1{i}", 1, true), "name was changed: " .. post.Text)
		check(post.Pic.Star == "chad" and #post.Comments >= 1, "picture and comments")
	end
end

-- a kind without texts of its own borrows the headline
NewsLines.Kinds.brandnew = { Tag = "X", Priority = 1, Lines = { "{p} did a new thing" } }
listener("brandnew", bob)
listener("unknown", bob)
advance(15)
posts = open(ann)
check(count(posts, "brandnew") == 1, "unknown kinds use the news text")

-- likes: one per player, can be taken back, live only for open phones
act(ann, "Like", dropPost.Id)
check(last(ann).Kind == "Update" and last(ann).Likes == 1, "like")
act(bob, "Like", dropPost.Id)
check(last(ann).Likes == 2 and last(ann).LikedBy == "Bob", "second like")
act(bob, "Like", dropPost.Id)
check(last(ann).Likes == 1 and last(ann).LikedBy == "Ann%1{i}", "like taken back")
check(last(bob) == nil, "Bob's phone is closed")
act(ann, "Like", 0)
remotes.FeedAction.OnServerEvent:Fire(ann, "Like", dropPost.Id)
check(last(ann).Likes == 1, "too fast")
for _, bad in { "x", -1, 0 / 0, 1e9, {} } :: { any } do
	act(ann, "Like", bad)
	act(ann, "Comment", bad)
	act(ann, bad, bad)
end
act(ann, "Like")
check(last(ann).Likes == 1, "bad ids do nothing")

-- one ready-made comment per player
act(bob, "Comment", dropPost.Id)
local said = last(ann).Comment
check(said and said.By == "Bob" and table.find(Lines.PlayerComments, said.Text), "comment from the list")
local n = #got[ann]
act(bob, "Comment", dropPost.Id)
check(#got[ann] == n, "only one comment")
open(bob)
check(table.find(last(bob).Said, dropPost.Id) and #last(bob).Liked == 0, "own marks come with the list")

-- own influencers post when the phone is opened, not on every opening
bases[bob] = { { Id = "chad", Mutation = "Gold" }, { Id = "mime", Mutation = "Normal" } }
now += 200
posts = open(bob)
check(count(posts, "star") == 2, "first look, got " .. count(posts, "star"))
check(count(open(bob), "star") == 2, "no new ones a second later")
for _, post in posts do
	if post.Kind == "star" then
		check(post.Owner == 2 and not string.find(post.Text, "[{}]"), "star post: " .. post.Text)
		check(post.Star ~= "mime" or post.Text == "...", "the silent one: " .. post.Text)
	end
end

-- a long evening: lists stay small and a reported victim-free feed keeps moving
for i = 1, 200 do
	local p = { UserId = 100 + i, DisplayName = "P" .. i, Parent = players }
	listener("steal", p, { i = "Chad Von Test", id = "chad" })
	advance(20)
end
posts = open(ann)
check(#posts <= 40, "list too long: " .. #posts)
check(count(posts, "star") <= 5, "one player's stars: " .. count(posts, "star"))
act(ann, "Like", dropPost.Id) -- gone by now
check(last(ann).Kind == "All", "an old post can't be liked")

-- nobody around, then leaving
players.PlayerRemoving:Fire(ann)
n = #got[ann]
Feed:Force(bob)
check(#got[ann] == n, "nothing after leaving")
check(last(bob).Kind == "Post", "Force posts at once")

print(if failed == 0 then "feed_test: ok" else ("feed_test: %d failed"):format(failed))
process.exit(if failed == 0 then 0 else 1)
