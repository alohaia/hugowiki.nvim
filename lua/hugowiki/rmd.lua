-- Asynchronous R Markdown knitting.
local config = require('hugowiki.config')
local util = require('hugowiki.util')

local M = {}

M.running = false

--- Knit the current .Rmd file to .md with the configured R script.
function M.write_post()
    if M.running then
        util.warn('A knitting job is still running.')
        return
    end

    local cfg = config.get()
    local knit = cfg.rmd_auto_knit
    if not knit.enable then
        return
    end
    if knit.r_script == nil or knit.r_script == '' then
        util.err('g:hugowiki_rmd_auto_knit.r_script is not set.')
        return
    end

    local path = vim.api.nvim_buf_get_name(0)
    if path == '' then
        return
    end

    local relative = path
    if util.path_under(path, cfg.home) then
        relative = path:sub(#cfg.home + 2)
    end

    if not relative:match('%.Rmd$') then
        util.err('Not an R Markdown file: ' .. path)
        return
    end

    local output = relative:gsub('%.Rmd$', '.md')
    local cwd = knit.cwd ~= '' and knit.cwd or cfg.home

    util.info('Start knitting ' .. relative)
    M.running = true

    local stdout = {}
    local stderr = {}
    local options = {
        stdout_buffered = true,
        stderr_buffered = true,
        on_stdout = function(_, data)
            stdout = data or {}
        end,
        on_stderr = function(_, data)
            stderr = data or {}
        end,
        on_exit = function(_, code)
            vim.schedule(function()
                M.running = false

                local lines = util.clean_job_lines(stdout)
                vim.list_extend(lines, util.clean_job_lines(stderr))
                vim.fn.setqflist({}, 'r', {
                    title = '[hugowiki.nvim] RMarkdown knitting output',
                    lines = lines,
                })

                if code ~= 0 then
                    util.err('Knitting failed (exit ' .. code .. ').')
                else
                    util.info('Knitting completed.')
                end
            end)
        end,
    }
    if cwd ~= '' then
        options.cwd = cwd
    end

    local ok, job = pcall(vim.fn.jobstart, {
        'Rscript',
        knit.r_script,
        relative,
        output,
    }, options)

    if not ok or job <= 0 then
        M.running = false
        util.err('Failed to start Rscript.')
    end
end

return M
