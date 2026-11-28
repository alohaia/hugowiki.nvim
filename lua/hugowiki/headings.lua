-- Heading operations and front-matter maintenance.
local config = require('hugowiki.config')
local util = require('hugowiki.util')

local M = {}

--- Change the current line to the requested heading level.
function M.change_level(level)
    level = tonumber(level) or 1
    level = math.max(1, math.min(6, level))

    local line = vim.api.nvim_get_current_line()
    local existing = line:match('^(#+)%s')
    if existing then
        if #existing == level then
            return
        end
        line = line:gsub('^#+', string.rep('#', level), 1)
    else
        line = string.rep('#', level) .. ' ' .. line:gsub('^%s+', '')
    end
    vim.api.nvim_set_current_line(line)
end

--- Shift the current heading and all of its subordinate headings by one level.
function M.shift(inc)
    local win = vim.api.nvim_get_current_win()
    local cursor = vim.api.nvim_win_get_cursor(win)
    local lnum = cursor[1]

    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    local line = lines[lnum] or ''
    local hashes = line:match('^(#+)%s')
    if not hashes then
        return
    end

    local level = #hashes
    if not inc and level <= 1 then
        util.warn('Cannot decrease a level-1 heading.')
        return
    end

    -- Stop before the next heading at the same or a higher level.
    local stop = #lines
    for i = lnum + 1, #lines do
        local h = lines[i]:match('^(#+)%s')
        if h and #h <= level then
            stop = i - 1
            break
        end
    end

    local replacement = {}
    for i = lnum, stop do
        local h = lines[i]:match('^(#+)%s')
        if i == lnum or (h and #h > level) then
            replacement[#replacement + 1] = inc and ('#' .. lines[i]) or lines[i]:sub(2)
        else
            replacement[#replacement + 1] = lines[i]
        end
    end

    vim.api.nvim_buf_set_lines(0, lnum - 1, stop, false, replacement)
    vim.api.nvim_win_set_cursor(win, cursor)
end

--- Local-time ISO-8601 timestamp with a colon in the UTC offset.
function M.iso_timestamp()
    local stamp = os.date('%Y-%m-%dT%H:%M:%S')
    local zone = os.date('%z')
    if zone and #zone == 5 then
        zone = zone:sub(1, 3) .. ':' .. zone:sub(4)
    end
    return 'lastmod: ' .. stamp .. (zone or '')
end

--- Insert or update `lastmod` in the current buffer's Hugo front matter.
function M.update_modtime(buf)
    buf = buf or 0
    if not vim.api.nvim_buf_is_valid(buf) then
        return
    end

    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    local header_end = 0
    for i = 2, #lines do
        if lines[i]:match('^---') then
            header_end = i
            break
        end
    end

    if header_end == 0 then
        util.warn('Hugo front matter delimiter not found; lastmod was not updated.')
        return
    end

    local date_pos = 0
    local lastmod_pos = 0
    for i = 1, #lines do
        if date_pos == 0 and lines[i]:match('^date: ') then
            date_pos = i
        end
        if i <= header_end and lastmod_pos == 0 and lines[i]:match('^lastmod:') then
            lastmod_pos = i
        end
    end

    if date_pos > header_end then
        date_pos = header_end - 1
    end

    local cfg = config.get()
    local now = M.iso_timestamp()
    local under_date = cfg.lastmod_under_date == 1 and date_pos > 0

    if lastmod_pos ~= 0 and lastmod_pos < header_end then
        if under_date and lastmod_pos ~= date_pos + 1 then
            -- The old plugin moves an out-of-place lastmod under `date`.
            vim.api.nvim_buf_set_lines(buf, lastmod_pos - 1, lastmod_pos, false, {})
            local insert_at = date_pos < lastmod_pos and date_pos or (date_pos - 1)
            vim.api.nvim_buf_set_lines(buf, insert_at, insert_at, false, { now })
        else
            vim.api.nvim_buf_set_lines(buf, lastmod_pos - 1, lastmod_pos, false, { now })
        end
    elseif under_date then
        -- Insert immediately after the `date:` line (0-based index date_pos).
        vim.api.nvim_buf_set_lines(buf, date_pos, date_pos, false, { now })
    else
        -- Insert immediately before the closing `---`.
        vim.api.nvim_buf_set_lines(buf, header_end - 1, header_end - 1, false, { now })
    end
end

return M
