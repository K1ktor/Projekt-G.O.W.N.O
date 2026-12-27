-- Toasts: a scene holds them all, nothing about the player is lost, they never pile up.
-- Run from the repo root with Lune: `lune run tests/toast_queue_test`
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
local Q = luau.load(fs.readFile("src/client/UI/ToastQueue.luau"), { debugName = "ToastQueue" })()

local function texts(list: { any }): string
	local out = {}
	for _, t in list do
		table.insert(out, t.Text .. (if t.Count > 1 then "x" .. t.Count else ""))
	end
	return table.concat(out, ",")
end

-- the screenshot of Wiktor: three toasts while a crate is being opened
local q = Q.New()
Q.Push(q, 0, "achievement", nil, 5)
Q.Step(q, 0, false, 3)
check(texts(q.Shown) == "achievement", "shows at once")
Q.Step(q, 0.5, true, 3) -- the scene starts
check(#q.Shown == 0, "a scene clears the screen")
Q.Push(q, 1, "level", nil, 5)
Q.Push(q, 1, "reward", nil, 4)
Q.Push(q, 1, "crown in 20 s", nil, 5, true)
Q.Step(q, 20, true, 3)
check(#q.Shown == 0, "nothing shows in a scene")
Q.Step(q, 30, false, 3)
check(texts(q.Shown) == "achievement,level,reward", "all of it comes after the scene, in order: " .. texts(q.Shown))
check(#q.Waiting == 0, "old news is dropped")
Q.Step(q, 33, true, 3)
check(#q.Waiting == 0, "what was read does not come back")

-- one place (phone): one after another, each readable
q = Q.New()
for _, t in { "a", "b", "c" } do
	Q.Push(q, 0, t, nil, 4)
end
local seen = {}
for i = 0, 200 do
	Q.Step(q, i / 10, false, 1)
	check(#q.Shown <= 1, "never two in one place")
	for _, t in q.Shown do
		seen[t.Text] = (seen[t.Text] or 0) + 0.1
	end
end
check(seen.a and seen.a >= 1.9 and seen.b >= 1.9 and seen.c >= 3.9, "everybody gets their time")
check(#q.Shown == 0, "and leaves")

-- an answer to a tap goes before the rest; the same text only counts up
q = Q.New()
for _, t in { "a", "b", "c" } do
	Q.Push(q, 0, t, nil, 4)
end
Q.Step(q, 0, false, 1)
Q.Push(q, 0.5, "no cash", nil, 3, false, true)
Q.Push(q, 0.6, "no cash", nil, 3, false, true)
Q.Push(q, 0.7, "a", nil, 4)
check(texts(q.Waiting) == "no cashx2,b,c" and texts(q.Shown) == "ax2", "order: " .. texts(q.Shown) .. " / " .. texts(q.Waiting))
Q.Step(q, 1, false, 0)
check(#q.Shown == 1, "no place left: the shown one still gets its time")
Q.Step(q, 3, false, 0)
check(#q.Shown == 0 and #q.Waiting == 3, "then waits for a place")

-- the limit drops news before anything about the player
q = Q.New()
Q.Push(q, 0, "mine", nil, 4)
Q.Push(q, 0, "news", nil, 4, true)
for i = 1, Q.MAX_WAITING - 1 do
	Q.Push(q, 0, "t" .. i, nil, 4)
end
check(#q.Waiting == Q.MAX_WAITING and q.Waiting[1].Text == "mine" and q.Waiting[2].Text == "t1", "news goes first")

if failed > 0 then
	process.exit(1)
end
print("toast_queue_test OK")
