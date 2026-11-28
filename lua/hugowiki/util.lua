-- Small helpers shared by the hugowiki modules.
local M = {}

local uv = vim.uv or vim.loop

local levels = vim.log.levels
M.levels = levels

function M.notify(msg, level)
    vim.notify('[hugowiki.nvim] ' .. tostring(msg), level or levels.INFO)
end

function M.info(msg)
    M.notify(msg, levels.INFO)
end

function M.warn(msg)
    M.notify(msg, levels.WARN)
end

function M.err(msg)
    M.notify(msg, levels.ERROR)
end

--- Expand a path the same way Vim's expand() does. nil/empty stays empty.
function M.expand(path)
    if path == nil or path == vim.NIL or path == '' or type(path) ~= 'string' then
        return ''
    end
    return vim.fn.expand(path)
end

--- Remove trailing path separators, but keep the root "/" intact.
function M.strip_trailing_slash(path)
    if path == nil or path == '' then
        return ''
    end
    local stripped = path:gsub('/+$', '')
    if stripped == '' and path:sub(1, 1) == '/' then
        return '/'
    end
    return stripped
end

--- True when path is root or lives below root. Both paths are absolute.
function M.path_under(path, root)
    if root == nil or root == '' or path == nil or path == '' then
        return false
    end
    if path == root then
        return true
    end
    return path:sub(1, #root + 1) == root .. '/'
end

--- Open path in the current window without breaking on spaces.
function M.open(path)
    if path == nil or path == '' then
        return
    end
    vim.cmd.edit(vim.fn.fnameescape(path))
end

function M.trim(s)
    return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

--- Escape Lua/Vim pattern magic for use inside a Vim regex.
function M.escape_vim_pattern(s)
    return vim.fn.escape(s, '\\.*$^~[]')
end

--- Byte length of the UTF-8 character starting with the given byte.
function M.utf8_char_len(byte)
    if not byte then
        return 0
    end
    if byte < 0xC0 then
        return 1
    elseif byte < 0xE0 then
        return 2
    elseif byte < 0xF0 then
        return 3
    elseif byte < 0xF8 then
        return 4
    elseif byte < 0xFC then
        return 5
    end
    return 6
end

--- Normalize the line list returned by jobstart (it may contain empty slots).
function M.clean_job_lines(data)
    local out = {}
    for _, line in ipairs(data or {}) do
        if line ~= '' then
            out[#out + 1] = line
        end
    end
    return out
end

function M.uv()
    return uv
end

return M
