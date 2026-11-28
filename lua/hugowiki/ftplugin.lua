-- Buffer-local setup for markdown and R Markdown files.
local config = require('hugowiki.config')
local util = require('hugowiki.util')

local M = {}

local function map(mode, lhs, rhs, opts)
    opts = opts or {}
    opts.buffer = true
    vim.keymap.set(mode, lhs, rhs, opts)
end

local function already_mapped(lhs, mode)
    return next(vim.fn.maparg(lhs, mode, false, true)) ~= nil
end

local function unique_expr_map(lhs, fn)
    if already_mapped(lhs, 'i') then
        return
    end
    vim.keymap.set('i', lhs, fn, { buffer = true, expr = true })
end

local function setup_markdown()
    local buf = vim.api.nvim_get_current_buf()
    if vim.b[buf].did_ftplugin_markdown_hugowiki == 1 then
        return
    end
    vim.b[buf].did_ftplugin_markdown_hugowiki = 1

    local cfg = config.get()
    if cfg.home == '' then
        util.err('g:hugowiki_home is not set.')
    end

    if cfg.disable_fold == 0 then
        vim.wo.foldmethod = 'expr'
        vim.wo.foldexpr = "v:lua.require'hugowiki'.foldexpr(v:lnum)"
        vim.wo.foldtext = "v:lua.require'hugowiki'.foldtext()"
    end

    if cfg.wrap == 1 then
        vim.wo.wrap = true
    end

    if vim.fn.hasmapto('<Plug>HWFollowLinkN', 'n') == 0 then
        map('n', '<CR>', '<Plug>HWFollowLinkN', { remap = true })
    end
    if vim.fn.hasmapto('<Plug>HWFollowLinkV', 'x') == 0 then
        map('x', '<CR>', '<Plug>HWFollowLinkV', { remap = true })
    end
    if vim.fn.hasmapto('<Plug>HWShiftTitlesInc', 'n') == 0 then
        map('n', '<Leader>>>', '<Plug>HWShiftTitlesInc', { remap = true, nowait = true })
    end
    if vim.fn.hasmapto('<Plug>HWShiftTitlesDec', 'n') == 0 then
        map('n', '<Leader><<', '<Plug>HWShiftTitlesDec', { remap = true, nowait = true })
    end
    if vim.fn.hasmapto('<Plug>HWPuncConv', 'n') == 0 then
        map('n', '<Leader>.', 'mz<Plug>HWPuncConv`z', { remap = true, nowait = true })
    end

    if cfg.use_imaps == 1 then
        unique_expr_map('：', function()
            return vim.fn.col('.') == 1 and ': ' or '：'
        end)
        unique_expr_map(':', function()
            return vim.fn.col('.') == 1 and ': ' or ':'
        end)
        unique_expr_map('》', function()
            return vim.fn.col('.') == 1 and '> ' or '》'
        end)
        unique_expr_map('>', function()
            local line = vim.fn.getline('.')
            local prefix = line:sub(1, vim.fn.col('.'))
            if not prefix:find('[^ >]') then
                return '> '
            end
            return '>'
        end)
    end

    local group = vim.api.nvim_create_augroup('hugowiki_buf_' .. buf, { clear = true })

    -- Check the live configuration in the callbacks so setting vim.g after the
    -- buffer was opened still works (useful with lazy-loading setups).
    vim.api.nvim_create_autocmd('BufWritePre', {
        group = group,
        buffer = buf,
        desc = 'hugowiki: update front-matter lastmod',
        callback = function()
            local live = config.get()
            if live.auto_update_lastmod ~= 1 or live.home == '' then
                return
            end
            local dir = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ':h')
            if util.path_under(dir, live.home) then
                require('hugowiki').update_modtime(buf)
            end
        end,
    })

    vim.api.nvim_create_autocmd('InsertLeave', {
        group = group,
        buffer = buf,
        desc = 'hugowiki: save on InsertLeave',
        callback = function()
            if config.get().auto_save == 1 then
                vim.cmd('silent! update')
            end
        end,
    })

    vim.api.nvim_buf_create_user_command(buf, 'HWConv', function()
        require('hugowiki').conv()
    end, { desc = 'hugowiki: convert legacy Hugo/HTML markup' })

    for level = 1, 6 do
        map('n', '<C-' .. level .. '>', function()
            require('hugowiki').change_heading_level(level)
        end, { desc = 'hugowiki: set heading level ' .. level })
    end

    map('n', '<C-,>', '"zs<sub><C-r>z</sub><Esc>l')
    map('n', '<C-.>', '"zs<sup><C-r>z</sup><Esc>l')
    map('x', '<C-,>', '"zc<sub><C-r>z</sub><Esc>l')
    map('x', '<C-.>', '"zc<sup><C-r>z</sup><Esc>l')
    map('i', '<C-,>', '<Esc>"zs<sub><C-r>z</sub>')
    map('i', '<C-.>', '<Esc>"zs<sup><C-r>z</sup>')

    map('n', '<Leader>J', 'mzjI<Backspace><Esc>`z')

    map('x', '<C-b>', '"xc**<C-r>x**<Esc>')
    map('x', '<C-i>', '"xc*<C-r>x*<Esc>')
    map('n', '<C-b>', '"xciw**<C-r>x**<Esc>')
    map('n', '<C-i>', '"xciw*<C-r>x*<Esc>')
    map('i', '*<C-b>', '<Esc>vb"xc**<C-r>x**')
    map('i', '*<C-i>', '<Esc>vb"xc*<C-r>x*')

    map('x', '<C-k>', function()
        local url = vim.fn.getreg('+')
        if url:lower():match('^https?://') then
            return '"zc[<C-r>z](<C-r>+)<Esc>'
        end
        return '"zc[<C-r>z]()<Left>'
    end, { expr = true, desc = 'hugowiki: insert link from clipboard' })

    map('n', '<M-h>', '"zciw{{< hdt "<C-r>z" >}}<Esc>')
    map('x', '<M-h>', '"zc{{< hdt "<C-r>z" >}}<Esc>')

    map('n', '<C-g>', function()
        require('hugowiki').get_ref('r')
    end, { desc = 'hugowiki: yank relref' })
end

local function setup_rmd()
    local buf = vim.api.nvim_get_current_buf()
    if vim.b[buf].did_ftplugin_rmd_hugowiki == 1 then
        return
    end
    vim.b[buf].did_ftplugin_rmd_hugowiki = 1

    setup_markdown()

    local group = vim.api.nvim_create_augroup('hugowiki_rmd_' .. buf, { clear = true })
    vim.api.nvim_create_autocmd('BufWritePost', {
        group = group,
        buffer = buf,
        desc = 'hugowiki: knit R Markdown after write',
        callback = function()
            local live = config.get()
            local path = vim.api.nvim_buf_get_name(buf)
            if live.rmd_auto_knit.enable and path ~= '' and util.path_under(path, live.home) then
                require('hugowiki').rmd_writepost()
            end
        end,
    })
end

--- Set up the current buffer for a filetype.
function M.setup(filetype)
    if filetype == 'markdown' then
        setup_markdown()
    elseif filetype == 'rmd' then
        setup_rmd()
    end
end

--- Set up the current buffer when the plugin is loaded after FileType ran.
function M.setup_current()
    M.setup(vim.bo[vim.api.nvim_get_current_buf()].filetype)
end

return M
