-- ToastQueue: which toasts are on the screen and which wait. No instances here, so tests/toast_queue_test can run it.
-- * Never more on the screen than there are places; the next one waits until an older one was readable for MIN_SHOW s.
-- * While a scene has the screen (Held) nothing shows and nothing is lost: it all comes after the scene.
-- * The same text twice = one toast with a counter.
local ToastQueue = {}

ToastQueue.MIN_SHOW = 2 -- s a toast stays at least when others wait
ToastQueue.SEEN = 2.5 -- s; a toast that a scene cut off earlier than this comes back after it
ToastQueue.NEWS_LIFE = 10 -- s; "starts in 20 seconds!" makes no sense later than this
ToastQueue.MAX_WAITING = 30

export type Toast = {
	Text: string,
	Color: Color3?,
	Duration: number,
	News: boolean, -- about the server, not about this player
	First: boolean, -- answer to something the player just did: jumps the queue
	Count: number,
	At: number, -- pushed
	ShownAt: number,
}
export type Queue = { Shown: { Toast }, Waiting: { Toast } }

function ToastQueue.New(): Queue
	return { Shown = {}, Waiting = {} }
end

function ToastQueue.Push(q: Queue, now: number, text: string, color: Color3?, duration: number?, news: boolean?, first: boolean?)
	for _, t in q.Shown do
		if t.Text == text then
			t.Count += 1
			t.ShownAt = now
			return
		end
	end
	for _, t in q.Waiting do
		if t.Text == text then
			t.Count += 1
			t.At = now
			return
		end
	end
	local toast: Toast = {
		Text = text,
		Color = color,
		Duration = math.max(duration or 4, ToastQueue.MIN_SHOW),
		News = news == true,
		First = first == true,
		Count = 1,
		At = now,
		ShownAt = 0,
	}
	local at = #q.Waiting + 1
	if toast.First then
		at = 1
		while q.Waiting[at] and q.Waiting[at].First do
			at += 1
		end
	end
	table.insert(q.Waiting, at, toast)
	if #q.Waiting > ToastQueue.MAX_WAITING then
		local drop = 1
		for i, t in q.Waiting do
			if t.News then
				drop = i
				break
			end
		end
		table.remove(q.Waiting, drop)
	end
end

-- Moves toasts between Waiting and Shown; Shown is what has to be on the screen now, oldest first.
function ToastQueue.Step(q: Queue, now: number, held: boolean, places: number)
	if held then
		for i = #q.Shown, 1, -1 do
			local t = table.remove(q.Shown, i) :: Toast
			if now - t.ShownAt < ToastQueue.SEEN then
				table.insert(q.Waiting, 1, t)
			end
		end
		return
	end
	for i = #q.Waiting, 1, -1 do
		local t = q.Waiting[i]
		if t.News and now - t.At > ToastQueue.NEWS_LIFE then
			table.remove(q.Waiting, i)
		end
	end
	for i = #q.Shown, 1, -1 do
		if now - q.Shown[i].ShownAt >= q.Shown[i].Duration then
			table.remove(q.Shown, i)
		end
	end
	while #q.Waiting > 0 do
		if #q.Shown >= places then
			local oldest = q.Shown[1]
			if not oldest or now - oldest.ShownAt < ToastQueue.MIN_SHOW then
				return
			end
			table.remove(q.Shown, 1)
		else
			local t = table.remove(q.Waiting, 1) :: Toast
			t.ShownAt = now
			table.insert(q.Shown, t)
		end
	end
end

return ToastQueue
