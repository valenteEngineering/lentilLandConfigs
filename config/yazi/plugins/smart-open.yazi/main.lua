-- O: on a video, play it full-window in mpv; on anything else, the usual "open with..." menu.
local hovered = ya.sync(function()
	local h = cx.active.current.hovered
	if not h then return nil end
	return { url = tostring(h.url), mime = h:mime() or "" }
end)

return {
	entry = function()
		local h = hovered()
		if h and (h.mime:find("^video/") or h.url:lower():match("%.h26[45]$")) then
			ya.emit("shell", { "mpv --profile=yazi-term " .. ya.quote(h.url), block = true })
		else
			ya.emit("open", { interactive = true })
		end
	end,
}
