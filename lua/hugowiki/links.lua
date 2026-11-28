-- Link creation, resolution and following.
local config = require('hugowiki.config')
local util = require('hugowiki.util')

local M = {}

local PAT_FOOTNOTE = [==[\\\@<!\[\(\^.\{-}\)\\\@<!\]:\@!]==]
local PAT_RELREF =
    [==[\\\@<!\[[^\]]\{-}\\\@<!\]({{<\s*\(rel\)\?ref\s\+"\([^#]\{-}\)\(#.\{-}\)\?"\s\+>}}\\\@<!)]==]
local PAT_ANCHOR = [==[\\\@<!\[[^\]]\{-}\\\@<!\](#\(.\{-}\)\\\@<!)]==]
local PAT_GENERIC = [==[\\\@<!\[[^\]]\{-}\\\@<!\](\(.\{-}\)\\\@<!)]==]

local LINK_PATTERNS = { PAT_FOOTNOTE, PAT_RELREF, PAT_ANCHOR, PAT_GENERIC }

-- Suffixes tried when a relref points at a page without an extension.
-- Order matters: an explicit .Rmd wins over the generated .md, and a leaf
-- bundle's index.md wins over its branch bundle _index.md.
local PLAIN_SUFFIXES = {
    '.Rmd',
    '.md',
    '/index.md',
    '/_index.md',
    '/index.Rmd',
    '/_index.Rmd',
}

local function is_visual_mode(mode)
    return mode == 'v' or mode == 'V'
end

local function visual_selection()
    local line = vim.api.nvim_get_current_line()
    local vbegin = vim.fn.col('v') - 1
    local vend = vim.fn.col('.') - 1

    if vbegin > vend then
        vbegin, vend = vend, vbegin
    end

    -- col('.') can point at the first byte of a multibyte character.  Include
    -- the remaining bytes so the link text is not cut in half.
    if vend >= 0 and vend < #line then
        local byte = line:byte(vend + 1)
        if byte and byte >= 0x80 then
            vend = vend + util.utf8_char_len(byte) - 1
        end
    end

    return line:sub(vbegin + 1, vend + 1), vbegin, vend
end

--- Bounds of the whitespace-delimited word under a zero-based byte column.
local function word_bounds(line, col)
    local start = col
    while start > 0 and not line:sub(start, start):match('%s') do
        start = start - 1
    end
    local finish = line:find('%s', col + 2) or (#line + 1)
    return start, finish
end

--- Wrap the word or visual selection under the cursor in a Hugo relref.
--- Returns the link text, or nil when the cursor is not on text.
function M.create(mode)
    local line = vim.api.nvim_get_current_line()
    local col = vim.fn.col('.') - 1
    local char = line:sub(col + 1, col + 1)

    if char == '' or char == ' ' or char == '\t' then
        return nil
    end

    local base
    local newline

    if is_visual_mode(mode) then
        local selection, vbegin, vend = visual_selection()
        base = selection
        if base == '' then
            return nil
        end
        newline = line:sub(1, vbegin)
            .. '['
            .. base
            .. ']({{< relref "'
            .. base
            .. '" >}})'
            .. line:sub(vend + 2)
    else
        local word_start, word_end = word_bounds(line, col)
        base = line:sub(word_start + 1, word_end - 1)
        if base == '' then
            return nil
        end
        newline = line:sub(1, word_start)
            .. '['
            .. base
            .. ']({{< relref "'
            .. base
            .. '" >}})'
            .. line:sub(word_end)
    end

    vim.api.nvim_set_current_line(newline)
    return base
end

local function file_exists(path)
    return vim.fn.filereadable(path) == 1
end

local function explicit_markdown_path(path)
    return path:match('%.R?md$') ~= nil
end

local function resolve_direct_path(path)
    -- Preserve the historical behaviour: an explicitly named markdown file is
    -- returned even when it does not exist yet, so following it can create a
    -- new buffer/page.
    if explicit_markdown_path(path) then
        return path
    end

    local candidates
    if path:sub(-1) == '/' then
        candidates = {
            path .. 'index.md',
            path .. '_index.md',
            path .. 'index.Rmd',
            path .. '_index.Rmd',
        }
    else
        candidates = {}
        for _, suffix in ipairs(PLAIN_SUFFIXES) do
            candidates[#candidates + 1] = path .. suffix
        end
    end

    for _, candidate in ipairs(candidates) do
        if file_exists(candidate) then
            return candidate
        end
    end
    return ''
end

local function find_by_name(target, content_root)
    local patterns = {}
    if explicit_markdown_path(target) then
        patterns[1] = '/' .. target
    else
        for _, suffix in ipairs(PLAIN_SUFFIXES) do
            patterns[#patterns + 1] = '/' .. target .. suffix
        end
    end

    local matches = vim.fs.find(function(name, dir)
        local full = dir .. '/' .. name
        for _, pattern in ipairs(patterns) do
            if #full >= #pattern and full:sub(-#pattern) == pattern then
                return true
            end
        end
        return false
    end, { path = content_root, type = 'file', limit = math.huge })

    if #matches == 0 then
        return ''
    end
    if explicit_markdown_path(target) then
        return #matches == 1 and matches[1] or ''
    end

    -- Group foo.Rmd/foo.md and foo/index.md/foo/index.Rmd as the same page.
    -- Distinct pages with the same basename remain ambiguous.
    local groups = {}
    local group_order = {}
    for _, full in ipairs(matches) do
        local key
        for _, suffix in ipairs(PLAIN_SUFFIXES) do
            local pattern = '/' .. target .. suffix
            if #full >= #pattern and full:sub(-#pattern) == pattern then
                key = full:sub(1, #full - #suffix)
                break
            end
        end
        if key ~= nil then
            if groups[key] == nil then
                groups[key] = {}
                group_order[#group_order + 1] = key
            end
            local group = groups[key]
            group[#group + 1] = full
        end
    end

    if #group_order ~= 1 then
        return ''
    end

    -- Within one page, prefer the same suffix order as resolve_direct_path().
    local group = groups[group_order[1]]
    for _, pattern in ipairs(patterns) do
        for _, full in ipairs(group) do
            if #full >= #pattern and full:sub(-#pattern) == pattern then
                return full
            end
        end
    end
    return ''
end

--- Resolve a relref target to an absolute file path.
--- Returns an empty string when the target is missing or ambiguous.
function M.resolve(target)
    if type(target) ~= 'string' or target == '' then
        return ''
    end

    local cfg = config.get()
    if cfg.home == '' then
        return ''
    end
    local content_root = cfg.home .. '/content'
    if vim.fn.isdirectory(content_root) ~= 1 then
        return ''
    end

    local path
    if target:sub(1, 1) == '/' then
        path = content_root .. target
    elseif target:find('/', 1, true) then
        local current = vim.api.nvim_buf_get_name(0)
        local base = current ~= '' and vim.fn.fnamemodify(current, ':h') or vim.fn.getcwd()
        path = vim.fn.simplify(vim.fn.fnamemodify(base .. '/' .. target, ':p'))
    else
        return find_by_name(target, content_root)
    end

    return resolve_direct_path(path)
end

--- Jump to a heading anchor in the current buffer.
--- flags are passed to :help search(), e.g. "s" for "start at cursor".
function M.jump_to_anchor(anchor, flags)
    if anchor == nil or anchor == '' then
        return false
    end

    local anc = anchor:lower()
    local parts = vim.split(anc, '-', { plain = true })
    for i, part in ipairs(parts) do
        parts[i] = util.escape_vim_pattern(part)
    end
    -- A hyphen in the link may correspond to either a hyphen or a space in the
    -- heading, matching the original plugin's behaviour.
    local pat = table.concat(parts, '[ -]')

    local pattern = '\\c'
        .. '^#\\+\\s\\+'
        .. pat
        .. '\\(\\s*{.*}\\)\\?$'
        .. '\\|^#\\+\\s\\+.*{.*\\<\\(alias\\|id\\)="[^"]*\\<'
        .. pat
        .. '\\>[^"]*".*}$'
        .. "\\|^#\\+\\s\\+.*{.*\\<\\(alias\\|id\\)='[^']*\\<"
        .. pat
        .. "\\>[^']*'.*}$"
        .. '\\|^#\\+\\s\\+.*{.*#'
        .. pat
        .. '.*}$'

    if vim.fn.search(pattern, flags) == 0 then
        return false
    end

    -- Move the cursor onto the anchor text itself.
    vim.fn.search('\\c' .. pat, 'cW')
    return true
end

local function open_external(target)
    if target == nil or target == '' then
        return
    end
    if vim.ui and vim.ui.open then
        local ok, proc, err = pcall(vim.ui.open, target)
        if not ok then
            util.err('Failed to open ' .. target .. ': ' .. tostring(proc))
        elseif proc == nil and err ~= nil then
            util.err('Failed to open ' .. target .. ': ' .. tostring(err))
        end
    else
        vim.fn.jobstart({ 'xdg-open', target }, { detach = true })
    end
end

local function find_link_at(line, col)
    for link_type, pattern in ipairs(LINK_PATTERNS) do
        local start = 0
        while true do
            local match = vim.fn.matchstrpos(line, pattern, start)
            if match[2] == -1 then
                break
            end
            if match[2] <= col and col < match[3] then
                local list = vim.fn.matchlist(match[1], pattern)
                local captures = {}
                -- vim.fn converts Vim lists 1:1: list[1] is the whole match,
                -- list[2] is the first capture group.
                for i = 2, #list do
                    captures[#captures + 1] = list[i]
                end
                return {
                    type = link_type,
                    start = match[2],
                    finish = match[3],
                    text = match[1],
                    captures = captures,
                }
            end
            -- Guard against a zero-width match causing an endless loop.
            start = match[3] > start and match[3] or (start + 1)
        end
    end
    return nil
end

local function follow_footnote(captures)
    local label = captures[1] or ''
    local pattern = '^\\V[' .. vim.fn.escape(label, '\\') .. ']:\\s'
    if vim.fn.search(pattern, 's') == 0 then
        util.info('Footnote definition ' .. label .. ' not found.')
    end
end

local function follow_relref(captures)
    local file = captures[2] or ''
    local anchor = captures[3] or ''
    local path = M.resolve(file)

    if path == '' then
        util.info('File not found or multiple files match: ' .. file)
        return
    end

    -- Following an anchor in the same file must not reload (and thereby
    -- discard) the current buffer.
    if vim.api.nvim_buf_get_name(0) ~= path then
        util.open(path)
    end
    if anchor ~= '' then
        if not M.jump_to_anchor(anchor:sub(2), '') then
            util.info('Anchor ' .. anchor .. ' not found.')
        end
    end
end

--- Follow the link under the cursor, or create one when there is none.
function M.follow()
    local line = vim.api.nvim_get_current_line()
    local col = vim.fn.col('.') - 1
    local link = find_link_at(line, col)

    if link == nil then
        local base = M.create(vim.fn.mode())
        if config.get().follow_after_create == 1 and base ~= nil and base ~= '' then
            local target = M.resolve(base)
            if target ~= '' then
                if vim.api.nvim_buf_get_name(0) ~= target then
                    util.open(target)
                end
            else
                util.open(base)
            end
        end
        return
    end

    if link.type == 1 then
        follow_footnote(link.captures)
    elseif link.type == 2 then
        follow_relref(link.captures)
    elseif link.type == 3 then
        if not M.jump_to_anchor(link.captures[1] or '', 's') then
            util.info('Anchor ' .. (link.captures[1] or '') .. ' not found.')
        end
    else
        open_external(link.captures[1] or '')
    end
end

--- Move to the next/previous link-like construct in the buffer.
--- `backward` maps to the old s:findLink(foreward) argument, but the name is
--- now the direction it actually searches.
function M.find(backward)
    local pos = vim.fn.searchpos(table.concat(LINK_PATTERNS, '\\|'), backward and 'sb' or 's')
    if pos[1] == 0 then
        util.info('No link found.')
    end
    return pos
end

--- Build the relref of the current file (and heading) and optionally store it.
function M.get_ref(reg)
    local cfg = config.get()
    if cfg.home == '' then
        util.err('g:hugowiki_home is not set.')
        return false
    end

    local path = vim.api.nvim_buf_get_name(0)
    local content_root = cfg.home .. '/content'
    if not util.path_under(path, content_root) then
        util.err('Current file is not under ' .. content_root)
        return false
    end

    local rel = path:sub(#content_root + 2)
    if not rel:match('%.R?md$') then
        util.err('Current file is not a markdown/Rmd file: ' .. path)
        return false
    end

    -- Remove the extension and, for bundles, the index/_index file name.
    local ref = ('/' .. rel):gsub('%.R?md$', ''):gsub('/_?index$', '')
    if ref == '' then
        ref = '/'
    end

    local line = vim.api.nvim_get_current_line()
    local heading = line:match('^#+%s+(.+)$')
    if heading then
        local anchor = heading:match('{#([^%s}]+)')
            or heading:match('id="([^"]*)"')
            or heading:match("id='([^']*)'")
            or util.trim(heading)
        if anchor ~= '' then
            ref = ref .. '#' .. anchor
        end
    end

    if type(reg) == 'string' and reg ~= '' then
        vim.fn.setreg(reg, ref)
    end

    if cfg.snippy_integration == 1 then
        local ok, snippy = pcall(require, 'snippy.shared')
        if ok and snippy then
            snippy.selected_text = ref
        end
    end

    print('ref:', ref)
    return ref
end

-- Exposed for tests and for callers that need the raw scanner.
M._find_link_at = find_link_at

return M
