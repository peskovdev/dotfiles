-- Рамки вокруг колонок (yazi-rs/plugins:full-border): "plain" — прямые углы, "rounded" — скруглённые
require("full-border"):setup { set = "rounded" }

-- Символические ссылки
Status:children_add(function(self)
    local h = self._current.hovered
    if h and h.link_to then
        return " -> " .. tostring(h.link_to)
    else
        return ""
    end
end, 3300, Status.LEFT)

-- Владелец файла (user:group)
Status:children_add(function()
    local h = cx.active.current.hovered
    if not h or ya.target_family() ~= "unix" then
        return ""
    end

    return ui.Line {
        ui.Span(ya.user_name(h.cha.uid) or tostring(h.cha.uid)):fg("magenta"),
        ":",
        ui.Span(ya.group_name(h.cha.gid) or tostring(h.cha.gid)):fg("magenta"),
        " ",
    }
end, 500, Status.RIGHT)
-- [user@laptop] для заголовка, вычисляется один раз при запуске
USER_AT_HOST = string.format("[%s@laptop] ", ya.user_name() or os.getenv("USER") or "?")

-- Заголовок: [user@laptop] /полный/путь. Если не влезает, сокращается по шагам:
-- [user@laptop] ~/путь → ~/путь → ~/путь, обрезанный слева (как у yazi по умолчанию).
function Header:cwd()
	local max = self._area.w - self._right_width
	if max <= 0 then
		return ""
	end

	local cwd, flags = tostring(self._current.cwd), self:flags()
	local abs, rel = cwd .. flags, ya.readable_path(cwd) .. flags
	local candidates = {
		{ USER_AT_HOST, abs },
		{ USER_AT_HOST, rel },
		{ "", rel },
	}

	local prefix, path = "", rel
	for _, c in ipairs(candidates) do
		if ui.width(c[1]) + ui.width(c[2]) <= max then
			prefix, path = c[1], c[2]
			break
		end
	end

	return ui.Line {
		ui.Span(prefix):fg("green"):bold(),
		ui.Span(ui.truncate(path, { max = max - ui.width(prefix), rtl = true })):style(th.mgr.cwd),
	}
end
