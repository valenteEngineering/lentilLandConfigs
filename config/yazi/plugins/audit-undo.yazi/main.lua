-- u: undo the newest action in yazi's audit log (see ~/.local/bin/yazi-audit), then drop it.
return {
	entry = function()
		local out, err = Command("yazi-audit"):arg("undo"):stdout(Command.PIPED):stderr(Command.PIPED):output()
		local text = out and (out.stdout .. out.stderr) or tostring(err)
		local failed = not out or not out.status.success or text:find("\n  ") ~= nil
		ya.notify { title = "Undo", content = text, timeout = 5, level = failed and "warn" or "info" }
	end,
}
