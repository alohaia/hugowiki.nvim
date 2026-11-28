-- Creation of new Hugo pages and command-line completion.
local config = require('hugowiki.config')
local util = require('hugowiki.util')

local M = {}

local function content_root(cfg)
    return cfg.home .. '/content'
end

--- Normalize user input to a content-relative filename.
--- Returns filename, is_rmd or nil, is_rmd when the path is invalid.
local function normalize_path(path)
    if type(path) ~= 'string' then
        return nil
    end
    path = path:gsub('^/+', '')
    if path:sub(1, 8) == 'content/' then
        path = path:sub(9)
    end
    if path == '' then
        return nil
    end

    if path:match('%.Rmd$') then
        return path, true
    end
    if path:match('%.md$') then
        return path, false
    end
    if path:sub(-1) == '/' then
        return path .. 'index.md', false
    end
    return path .. '.md', false
end

--- Command arguments arrive with Vim's filename escaping (e.g. `foo\ bar`).
--- Undo it before handing the path to Hugo.
function M.unescape_args(path)
    if type(path) ~= 'string' or path == '' then
        return ''
    end
    return (path:gsub('\\(.)', '%1'))
end

local function prompt_path()
    local ok, path = pcall(vim.fn.input, 'Page path: ', '', 'dir')
    if not ok or path == '' then
        return nil
    end
    return M.unescape_args(path)
end

local function ensure_creatable(cfg, relpath, created_path)
    local root = content_root(cfg)
    if vim.fn.isdirectory(root) ~= 1 then
        util.err('Content directory does not exist: ' .. root)
        return false
    end
    if
        vim.fn.filereadable(root .. '/' .. relpath) == 1
        or vim.fn.isdirectory(root .. '/' .. relpath) == 1
        or vim.fn.filereadable(root .. '/' .. created_path) == 1
    then
        util.err(relpath .. ' already exists.')
        return false
    end
    return true
end

local function run_hugo(cfg, target)
    if vim.fn.executable('hugo') ~= 1 then
        util.err('The "hugo" executable was not found in PATH.')
        return false
    end

    local output = vim.fn.system({ 'hugo', '-s', cfg.home, 'new', 'content', target })
    if vim.v.shell_error ~= 0 then
        util.err('Failed to create ' .. target .. ':\n' .. output)
        return false
    end
    return true
end

--- Create a new content page or diary entry.
---
--- `kind` is "content" or "diary".  `path` is optional for "content"; when it
--- is omitted the user is prompted.
function M.new(kind, path)
    kind = kind or 'content'
    local cfg = config.get()
    if cfg.home == '' then
        util.err('g:hugowiki_home is not set.')
        return nil
    end

    local relpath
    if kind == 'content' then
        if path == nil or path == vim.NIL or path == '' then
            path = prompt_path()
            if path == nil then
                return nil
            end
        end
        relpath = normalize_path(path)
    elseif kind == 'diary' then
        relpath = 'diary/' .. os.date('%Y/%m/%d') .. '/index.md'
    else
        util.err('Unknown hugowiki page type: ' .. tostring(kind))
        return nil
    end

    if relpath == nil then
        util.err('Invalid page path.')
        return nil
    end

    local is_rmd = relpath:match('%.Rmd$') ~= nil
    local hugo_target = is_rmd and relpath:gsub('%.Rmd$', '.md') or relpath
    local root = content_root(cfg)

    if not ensure_creatable(cfg, relpath, hugo_target) then
        return nil
    end

    if not run_hugo(cfg, hugo_target) then
        return nil
    end

    local created = root .. '/' .. hugo_target
    if vim.fn.filereadable(created) ~= 1 then
        util.err('Hugo did not create the expected file: ' .. created)
        return nil
    end

    if is_rmd then
        local target = root .. '/' .. relpath
        local ok, err = util.uv().fs_copyfile(created, target)
        if not ok then
            util.err('Failed to copy ' .. created .. ' to ' .. target .. ': ' .. tostring(err))
            return nil
        end
        created = target
    end

    util.open(created)
    util.info(relpath .. ' created.')
    return created
end

--- Complete `_index.md` / `_index.Rmd` directories below content/.
function M.complete_dirs()
    local cfg = config.get()
    if cfg.home == '' then
        return {}
    end

    local root = content_root(cfg)
    local prefix = root .. '/'
    local files = vim.fn.globpath(root, '**/_index.{R,}md', true, true)
    local seen = {}
    local dirs = {}

    for _, file in ipairs(files) do
        if file:sub(1, #prefix) == prefix then
            local dir = file:sub(#prefix + 1):gsub('_index%.R?md$', '')
            if dir ~= '' then
                -- Command completion treats spaces as argument separators.
                dir = dir:gsub(' ', '\\ ')
                if not seen[dir] then
                    seen[dir] = true
                    dirs[#dirs + 1] = dir
                end
            end
        end
    end

    table.sort(dirs)
    return dirs
end

return M
