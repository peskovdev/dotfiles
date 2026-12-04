--- @since 26.1.22
-- fit.yazi — вписывает картинки, кадры видео и страницы pdf в панель превью целиком,
-- в том числе увеличивая маленькие (встроенный превьюер yazi умеет только уменьшать).
--
-- Увеличение без сглаживания (по соседним пикселям), от ×2 — в целое число раз,
-- чтобы пиксели были ровными: ImageMagick (-sample) → ffmpeg (flags=neighbor) →
-- на macOS запасной /usr/bin/sips (он умеет только со сглаживанием).
-- pdf рендерится pdftoppm сразу в нужном размере. Готовые копии кэшируются с размером
-- в имени, поэтому после изменения размера окна/панели рендерится новая подходящая копия.
-- Если инструмента нет или он упал — используется встроенный превьюер yazi.

local M = {}

-- Доступная площадь превью в пикселях (ограничена [preview] max_width/max_height)
local function canvas(area)
	local mw, mh = rt.preview.max_width, rt.preview.max_height
	local cw, ch = rt.term.cell_size()
	if not cw or not ch then
		return mw, mh
	end
	return math.min(mw, math.floor(area.w * cw)), math.min(mh, math.floor(area.h * ch))
end

-- Путь в кэше yazi для копии файла; nil, если файл сам лежит в кэше
local function cache_path(job, suffix)
	local base = ya.file_cache { file = job.file, skip = 0 }
	if base then
		return tostring(base) .. "-fit-" .. suffix .. ".png"
	end
end

local function exists(path) return fs.cha(Url(path)) ~= nil end

local function run(bin, args)
	local status = Command(bin):arg(args):stdout(Command.NULL):stderr(Command.NULL):status()
	return status ~= nil and status.success
end

local function show(job, path)
	local _, err = ya.image_show(Url(path), job.area)
	ya.preview_widget(job, err)
end

local function resize(src, dst, w, h)
	w, h = tostring(w), tostring(h)
	for _, bin in ipairs { "magick", "convert" } do
		if run(bin, { src .. "[0]", "-auto-orient", "-sample", w .. "x" .. h .. "!", "png:" .. dst }) then
			return true
		end
	end
	if run("ffmpeg", { "-v", "error", "-i", src, "-frames:v", "1", "-vf", "scale=" .. w .. ":" .. h .. ":flags=neighbor", "-update", "1", "-y", dst }) then
		return true
	end
	if ya.target_os() == "macos" then
		return run("/usr/bin/sips", { "-s", "format", "png", "-z", h, w, src, "--out", dst })
	end
	return false
end

local function is_pdf(job)
	if job.mime == "application/pdf" then
		return true
	end
	local ext = job.file.url.ext
	return ext ~= nil and ext:lower() == "pdf"
end

-- Вписать картинку src в панель; builtin — запасной встроенный превьюер.
-- skip входит в ключ кэша (для видео это позиция кадра).
local function fit(job, src, skip, builtin)
	local info = ya.image_info(Url(src))
	if not info or info.w <= 0 or info.h <= 0 then
		return builtin()
	end

	local mw, mh = canvas(job.area)
	-- Множитель: от ×2 — целый (ровные пиксели), от ×1 до ×2 — дробный (иначе картинка не растёт).
	local scale = math.min(mw / info.w, mh / info.h)
	local k = scale >= 2 and math.floor(scale) or scale
	ya.dbg(string.format("fit: %s %dx%d canvas=%dx%d cell=%s scale=%.2f k=%.2f",
		src, info.w, info.h, mw, mh, tostring((rt.term.cell_size())), scale, k))
	if k <= 1.02 then
		return builtin() -- картинка не меньше панели, встроенный превьюер уменьшит сам
	end

	local w, h = math.floor(info.w * k), math.floor(info.h * k)
	local out = cache_path(job, string.format("s%d-%dx%d", skip, w, h))
	if not out then
		return builtin()
	end

	if not exists(out) then
		local tmp = out .. ".tmp.png"
		if not resize(src, tmp, w, h) or not os.rename(tmp, out) then
			ya.dbg("fit: resize failed for " .. src)
			os.remove(tmp)
			return builtin()
		end
	end
	show(job, out)
end

local function peek_image(job)
	local image = require("image")
	fit(job, tostring(job.file.path or job.file.url), 0, function() return image:peek(job) end)
end

local function peek_video(job)
	local video = require("video")
	-- встроенный превьюер вытаскивает кадр через ffmpeg в свой кэш (без увеличения)
	local ok, err = video:preload(job)
	if not ok or err then
		return ya.preview_widget(job, err)
	end
	local frame = ya.file_cache(job)
	if not frame or not exists(tostring(frame)) then
		return video:peek(job)
	end
	fit(job, tostring(frame), job.skip or 0, function() return video:peek(job) end)
end

local function peek_pdf(job)
	local builtin = function() return require("pdf"):peek(job) end

	local mw, mh = canvas(job.area)
	local page = math.max(0, job.skip or 0) + 1
	local out = cache_path(job, string.format("p%d-%dx%d", page, mw, mh))
	if not out then
		return builtin()
	end

	if not exists(out) then
		-- длинная сторона страницы = большая сторона панели; image_show затем впишет по второй
		local prefix = out .. ".tmp"
		local ok = run("pdftoppm", {
			"-f", tostring(page), "-l", tostring(page),
			"-singlefile", "-png",
			"-scale-to", tostring(math.max(mw, mh)),
			tostring(job.file.path or job.file.url), prefix,
		})
		if not ok or not os.rename(prefix .. ".png", out) then
			os.remove(prefix .. ".png")
			return builtin() -- в т.ч. страница за концом документа: встроенный превьюер поправит skip
		end
	end
	show(job, out)
end

local function is_video(job)
	return job.mime ~= nil and job.mime:find("^video/") ~= nil
end

function M:peek(job)
	if is_pdf(job) then
		return peek_pdf(job)
	elseif is_video(job) then
		return peek_video(job)
	end
	return peek_image(job)
end

function M:seek(job)
	-- листание страниц pdf / позиции в видео: встроенный превьюер пересчитает skip и вызовет peek заново
	if is_pdf(job) then
		return require("pdf"):seek(job)
	elseif is_video(job) then
		return require("video"):seek(job)
	end
end

return M
