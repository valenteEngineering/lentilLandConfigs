local RUN = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local PIDF = RUN .. "/yazi-mpv-pane.pid"

---------------------------------------------------------------------------
-- Preview-pane video: stop it when the hovered file changes; GIFs auto-play.
---------------------------------------------------------------------------
ps.sub("hover", function()
	local h = cx.active.current.hovered
	local url = h and tostring(h.url) or ""
	if url:lower():match("%.gif$") then
		ya.emit("shell", { "yazi-mpv-pane gif " .. ya.quote(url) })
		return
	end
	local f = io.open(PIDF, "r")
	if f then
		f:close()
		ya.emit("shell", { "yazi-mpv-pane stop" })
	end
end)

---------------------------------------------------------------------------
-- Audit log: every move / rename / copy / trash / delete done in yazi.
-- ~/.local/state/yazi/audit.log, one line per file, newest last, last 1000 actions.
-- `u` (plugin audit-undo -> ~/.local/bin/yazi-audit) undoes the newest action.
---------------------------------------------------------------------------
local LOG = os.getenv("HOME") .. "/.local/state/yazi/audit.log"
local MAX_ACTIONS = 1000
local seq = 0

local function trim()
	local f = io.open(LOG, "r")
	if not f then return end
	local lines, ids, seen = {}, {}, {}
	for l in f:lines() do
		lines[#lines + 1] = l
		local id = l:match("^([^\t]+)")
		if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
	end
	f:close()
	if #ids <= MAX_ACTIONS then return end
	local keep = {}
	for i = #ids - MAX_ACTIONS + 1, #ids do keep[ids[i]] = true end
	local out = io.open(LOG, "w")
	for _, l in ipairs(lines) do
		if keep[l:match("^([^\t]+)")] then out:write(l, "\n") end
	end
	out:close()
end

local function record(kind, pairs_)
	if #pairs_ == 0 then return end
	seq = seq + 1
	local id = string.format("%d-%d-%d", os.time(), seq, math.random(1e6))
	local now = os.date("%Y-%m-%d %H:%M:%S")
	local f = io.open(LOG, "a")
	if not f then return end
	for _, p in ipairs(pairs_) do
		f:write(id, "\t", now, "\t", kind, "\t", p[1], "\t", p[2] or "", "\n")
	end
	f:close()
	trim()
end

local function items(body)  -- {items = {{from=Url, to=Url}, ...}}
	local out = {}
	for _, it in ipairs(body.items or {}) do out[#out + 1] = { tostring(it.from), tostring(it.to) } end
	return out
end

local function urls(body)  -- {urls = {Url, ...}}
	local out = {}
	for _, u in ipairs(body.urls or {}) do out[#out + 1] = { tostring(u) } end
	return out
end

ps.sub("move", function(body) record("move", items(body)) end)
ps.sub("duplicate", function(body) record("copy", items(body)) end)
ps.sub("trash", function(body) record("trash", urls(body)) end)
ps.sub("delete", function(body) record("delete", urls(body)) end)
ps.sub("rename", function(body)
	if body.from and body.to then record("rename", { { tostring(body.from), tostring(body.to) } }) end
end)
ps.sub("bulk", function(body)
	local out = {}
	for from, to in pairs(body.changes or body) do
		if type(from) ~= "string" or from ~= "tab" then out[#out + 1] = { tostring(from), tostring(to) } end
	end
	record("bulk", out)
end)
