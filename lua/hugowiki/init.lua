-- hugowiki.nvim public API.
--
-- The module is intentionally thin: each feature lives in a focused submodule,
-- and the functions below keep the historical Lua/Vimscript entry points
-- working.
local config = require('hugowiki.config')
local util = require('hugowiki.util')
local links = require('hugowiki.links')
local headings = require('hugowiki.headings')
local fold = require('hugowiki.fold')
local punct = require('hugowiki.punct')
local commands = require('hugowiki.commands')
local rmd = require('hugowiki.rmd')

local M = {}

M.loaded = false

local function setup_commands()
    vim.api.nvim_create_user_command('HWNew', function(opts)
        M.new('content', commands.unescape_args(opts.args))
    end, {
        nargs = '?',
        complete = commands.complete_dirs,
        desc = 'hugowiki: create a new content page',
    })

    vim.api.nvim_create_user_command('HWNewDiary', function()
        M.new('diary')
    end, {
        desc = "hugowiki: create today's diary entry",
    })
end

local function setup_plugs()
    vim.keymap.set('n', '<Plug>HWFollowLinkN', function()
        M.follow_link()
    end, { desc = 'hugowiki: follow link or create one' })

    -- Visual-mode callbacks run while the selection is still active, so the
    -- link creator can read col('v')/col('.').  Leave visual mode afterwards,
    -- matching the old <Esc>gv...<Esc> mapping.
    vim.keymap.set('x', '<Plug>HWFollowLinkV', function()
        M.follow_link()
        vim.api.nvim_feedkeys(
            vim.api.nvim_replace_termcodes('<Esc>', true, false, true),
            'n',
            false
        )
    end, { desc = 'hugowiki: follow link from visual selection' })

    vim.keymap.set('n', '<Plug>HWFindLinkP', function()
        M.find_link(true)
    end, { desc = 'hugowiki: go to previous link' })

    vim.keymap.set('n', '<Plug>HWFindLinkN', function()
        M.find_link(false)
    end, { desc = 'hugowiki: go to next link' })

    vim.keymap.set('n', '<Plug>HWShiftTitlesInc', function()
        M.shift_titles(true)
    end, { desc = 'hugowiki: increase heading level' })

    vim.keymap.set('n', '<Plug>HWShiftTitlesDec', function()
        M.shift_titles(false)
    end, { desc = 'hugowiki: decrease heading level' })

    vim.keymap.set('n', '<Plug>HWPuncConv', function()
        M.punc_conv()
    end, { desc = 'hugowiki: normalize Chinese punctuation' })
end

--- Initialize commands, <Plug> mappings and the current buffer.
--- Safe to call more than once.
function M.load()
    if M.loaded then
        return M
    end
    M.loaded = true

    -- Compatibility shim for `exists('*hugowiki#at_home')` and friends.
    -- It must be sourced eagerly because `exists()` does not trigger autoload.
    vim.cmd('runtime! autoload/hugowiki.vim')

    setup_commands()
    setup_plugs()

    local group = vim.api.nvim_create_augroup('hugowiki', { clear = true })
    -- Also set up buffers from a FileType autocmd.  This keeps the plugin
    -- working even when Lua ftplugin files are not sourced (and is a no-op
    -- when ftplugin/hugowiki.lua already ran, thanks to the buffer guard).
    vim.api.nvim_create_autocmd('FileType', {
        group = group,
        pattern = { 'markdown', 'rmd' },
        desc = 'hugowiki: set up markdown/Rmd buffer',
        callback = function(args)
            require('hugowiki.ftplugin').setup(args.match)
        end,
    })
    vim.api.nvim_create_autocmd({ 'BufDelete', 'BufWipeout' }, {
        group = group,
        desc = 'hugowiki: drop fold cache',
        callback = function(args)
            fold.clear(args.buf)
        end,
    })

    require('hugowiki.ftplugin').setup_current()
    return M
end

--- Optional configuration helper.  Existing `vim.g.hugowiki_*` configuration
--- continues to work; keys here may omit the `hugowiki_` prefix.
function M.setup(opts)
    config.setup(opts)
    return M.load()
end

--- True when the current buffer lives below `g:hugowiki_home`.
function M.at_home()
    local cfg = config.get()
    if cfg.home == '' then
        return false
    end
    return util.path_under(vim.fn.expand('%:p:h'), cfg.home)
end

M.foldexpr = fold.foldexpr
M.foldtext = fold.foldtext
M.update_modtime = headings.update_modtime
M.change_heading_level = headings.change_level
M.shift_titles = headings.shift
M.conv = punct.conv
M.punc_conv = punct.punc_conv
M.new = commands.new
M.complete_dirs = commands.complete_dirs
M.follow_link = links.follow
M.find_link = links.find
M.resolve = links.resolve
M.jump_to_anchor = links.jump_to_anchor
M.get_ref = links.get_ref
M.rmd_writepost = rmd.write_post

return M
