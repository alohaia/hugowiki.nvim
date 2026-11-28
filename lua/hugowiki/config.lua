-- Configuration handling.
--
-- The plugin keeps the historical `vim.g.hugowiki_*` interface so existing
-- lazy.nvim / packer configurations keep working.  `require('hugowiki').setup({
-- ... })` is an optional convenience wrapper around the same globals.
local util = require('hugowiki.util')

local M = {}

local function number(value, default)
    if value == nil or value == vim.NIL then
        return default
    end
    local n = tonumber(value)
    if n == nil then
        return default
    end
    return n
end

local function enabled(value)
    if value == true then
        return true
    end
    if type(value) == 'number' then
        return value ~= 0
    end
    if type(value) == 'string' then
        return value ~= '' and value ~= '0' and value ~= 'false'
    end
    return false
end

--- Read and normalize the current configuration.
function M.get()
    local home = util.strip_trailing_slash(util.expand(vim.g.hugowiki_home))

    local rmd = vim.g.hugowiki_rmd_auto_knit
    if type(rmd) ~= 'table' then
        rmd = {}
    end

    local rmd_cwd = rmd.cwd
    if rmd_cwd == nil or rmd_cwd == vim.NIL or rmd_cwd == '' then
        rmd_cwd = home
    else
        rmd_cwd = util.expand(rmd_cwd)
    end

    local rmd_script = rmd.r_script
    if rmd_script ~= nil and rmd_script ~= vim.NIL and rmd_script ~= '' then
        rmd_script = util.expand(rmd_script)
    else
        rmd_script = nil
    end

    return {
        home = home,

        try_init_file = number(vim.g.hugowiki_try_init_file, 0),
        follow_after_create = number(vim.g.hugowiki_follow_after_create, 0),
        use_imaps = number(vim.g.hugowiki_use_imaps, 1),
        disable_fold = number(vim.g.hugowiki_disable_fold, 0),
        wrap = number(vim.g.hugowiki_wrap, 1),
        auto_save = number(vim.g.hugowiki_auto_save, 1),
        auto_update_lastmod = number(vim.g.hugowiki_auto_update_lastmod, 1),
        lastmod_under_date = number(vim.g.hugowiki_lastmod_under_date, 1),

        -- Legacy options kept for configuration compatibility.  The old
        -- syntax-file based implementation was the only consumer.
        spellcheck_ignore_upcase = number(vim.g.hugowiki_spellcheck_ignore_upcase, 1),

        snippy_integration = number(vim.g.hugowiki_snippy_integration, 0),

        rmd_auto_knit = {
            enable = enabled(rmd.enable),
            cwd = rmd_cwd,
            r_script = rmd_script,
        },
    }
end

--- Merge a table into `vim.g.hugowiki_*` and return the normalized config.
---
--- Keys may be written with or without the `hugowiki_` prefix:
---   require('hugowiki').setup({ home = '~/site', wrap = 0 })
function M.setup(opts)
    if type(opts) ~= 'table' then
        opts = {}
    end
    for key, value in pairs(opts) do
        local name = key:match('^hugowiki_') and key or ('hugowiki_' .. key)
        vim.g[name] = value
    end
    return M.get()
end

return M
