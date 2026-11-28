-- Folding for Hugo markdown.
--
-- The original implementation relied on custom syntax group names
-- (HWCodeDelimiterStart, HWH1Delimiter, ...) that are no longer defined by the
-- shipped syntax file.  This version scans the buffer once per change and
-- caches the fold levels, which also makes the folds work when syntax is off.
local M = {}

local cache = {}

local function heading_level(line)
    local hashes = line:match('^(#+)%s')
    return hashes and #hashes or nil
end

local function compute_levels(buf)
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)

    local levels = {}
    local headings = {}
    local has_h1 = false
    local in_front = false
    local in_fence = false
    local fence = nil
    local in_math = false

    for i, line in ipairs(lines) do
        local level = '='

        if i == 1 and line:match('^%-%-%-%s*$') then
            in_front = true
            level = 'a1'
        elseif in_front then
            if line:match('^%-%-%-%s*$') or line:match('^%.%.%.%s*$') then
                in_front = false
                level = 's1'
            else
                level = '1'
            end
        elseif in_fence then
            if line:match('^%s*' .. fence .. '%s*$') then
                in_fence = false
                fence = nil
                level = 's1'
            else
                level = '1'
            end
        elseif in_math then
            if line:match('^%s*%$%$%s*$') then
                in_math = false
                level = 's1'
            else
                level = '1'
            end
        elseif line:match('^%s*```') or line:match('^%s*~~~') then
            fence = line:match('^%s*(`+)') or line:match('^%s*(~+)')
            in_fence = true
            level = 'a1'
        elseif line:match('^%s*%$%$%s*$') then
            in_math = true
            level = 'a1'
        else
            local depth = heading_level(line)
            if depth then
                has_h1 = has_h1 or depth == 1
                headings[#headings + 1] = { i, depth }
                level = '>' .. depth
            end
        end

        levels[i] = level
    end

    -- A document without an H1 starts folding at level 1 for its H2s.  This
    -- adjustment is applied after the scan so headings inside code blocks do
    -- not count as an H1.
    if not has_h1 then
        for _, heading in ipairs(headings) do
            levels[heading[1]] = '>' .. math.max(heading[2] - 1, 0)
        end
    end

    return levels
end

--- Return a cached copy of the fold levels for a buffer.
local function levels_for(buf)
    local tick = vim.api.nvim_buf_get_changedtick(buf)
    local entry = cache[buf]
    if entry == nil or entry.tick ~= tick then
        entry = { tick = tick, levels = compute_levels(buf) }
        cache[buf] = entry
    end
    return entry.levels
end

--- foldmethod=expr callback.  lnum is 1-based.
function M.foldexpr(lnum)
    local levels = levels_for(vim.api.nvim_get_current_buf())
    return levels[lnum] or '='
end

--- foldtext() callback.
function M.foldtext()
    local start = vim.v.foldstart
    local finish = vim.v.foldend
    local level = vim.v.foldlevel

    local lines = vim.api.nvim_buf_get_lines(0, start - 1, finish, false)
    local line = lines[1] or ''

    -- A front-matter fold starts at the opening `---`; show its first key
    -- (normally `title: ...`) instead of the delimiter.
    if start == 1 and line:match('^%-%-%-') and lines[2] then
        line = lines[2]:gsub('^%w*: ', '')
    end

    local text = line:gsub('{%', ''):gsub('%}', ''):gsub('`', ''):gsub('^#+', '')
    text = (text:gsub('^%s+', ''):gsub('%s+$', ''))

    return '+'
        .. level
        .. '··· '
        .. (finish - start + 1)
        .. '('
        .. start
        .. ':'
        .. finish
        .. ') lines: '
        .. text
        .. ' '
end

function M.clear(buf)
    cache[buf] = nil
end

return M
