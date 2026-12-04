--- Фильтр/поиск, которые Esc отменяет целиком.
--- Встроенные `filter`/`find` применяются по ходу набора, а отмена поля ввода
--- (`close`) их не откатывает, и вызвать плагин из поля ввода нельзя.
--- Поэтому поле открывает сам плагин, а при отмене возвращает всё как было:
--- предыдущие фильтр/поиск и курсор. Снять их: Enter на пустом поле.
---
--- Использование: plugin cancel-input filter | plugin cancel-input find

local TITLES = { filter = "Filter:", find = "Find next:" }

-- Состояние до открытия поля: файл под курсором, текущие фильтр и поиск
local state = ya.sync(function()
	local tab = cx.active
	local cur, filter, finder = tab.current, tab.current.files.filter, tab.finder
	return cur.hovered and tostring(cur.hovered.url),
		{ filter = filter and tostring(filter) or "", find = finder and tostring(finder) or "" }
end)

-- Применить запрос; пустой снимает фильтр/поиск
local function apply(kind, query)
	if query == "" then
		ya.emit("escape", { [kind] = true })
	else
		ya.emit(kind .. "_do", { query, smart = true })
	end
end

return {
	entry = function(_, job)
		local kind = job.args[1]
		if not TITLES[kind] then
			return ya.notify { title = "cancel-input", content = "arg: filter | find", level = "error", timeout = 3 }
		end

		-- поиск по ходу набора двигает курсор, фильтр заменяет предыдущий
		local origin, prev = state()

		local input = ya.input {
			title = TITLES[kind],
			pos = { "top-center", y = 3, w = 50 },
			realtime = true,
			debounce = 0.05,
		}

		while true do
			local value, event = input:recv()
			if event == 3 then -- набор текста: показываем результат сразу
				if value ~= "" then ya.emit(kind .. "_do", { value, smart = true }) end
			elseif event == 1 then -- Enter: применить, на пустом поле снять
				return apply(kind, value or "")
			else -- Esc/Ctrl-C (2) или поле закрыто: вернуть как было до поля
				apply(kind, prev[kind])
				if origin then ya.emit("reveal", { origin }) end
				return
			end
		end
	end,
}
