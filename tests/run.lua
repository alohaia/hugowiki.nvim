-- Headless regression tests for hugowiki.nvim.
-- Run with: tests/run.sh

local root = vim.fn.tempname() .. '-hugowiki'
local content = root .. '/content'

local function mkdir(path)
    vim.fn.mkdir(path, 'p')
end

local function write(relpath, lines)
    local path = content .. '/' .. relpath
    mkdir(vim.fn.fnamemodify(path, ':h'))
    vim.fn.writefile(lines, path)
    return path
end

local function edit(path)
    -- Drop any modified hidden buffer first so :edit always reloads from disk.
    local bufnr = vim.fn.bufnr(path)
    if bufnr ~= -1 then
        if vim.api.nvim_get_current_buf() == bufnr then
            vim.cmd('enew!')
        end
        vim.cmd('bwipeout! ' .. bufnr)
    end
    vim.cmd.edit(vim.fn.fnameescape(path))
end

local function lines(...)
    return { ... }
end

local passed = 0
local failed = 0

local function check(condition, label, detail)
    if condition then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write('FAIL: ' .. label .. (detail and ('\n      ' .. detail) or '') .. '\n')
    end
end

local function eq(actual, expected, label)
    check(
        actual == expected,
        label,
        'expected ' .. vim.inspect(expected) .. ', got ' .. vim.inspect(actual)
    )
end

local function starts_with(value, prefix)
    return type(value) == 'string' and value:sub(1, #prefix) == prefix
end

local function contains(actual, needle, label)
    check(
        type(actual) == 'string' and actual:find(needle, 1, true) ~= nil,
        label,
        'expected substring ' .. vim.inspect(needle) .. ' in ' .. vim.inspect(actual)
    )
end

mkdir(content)
vim.o.hidden = true
vim.o.swapfile = false
vim.g.hugowiki_home = root .. '/'
vim.g.hugowiki_auto_save = 0
vim.g.hugowiki_auto_update_lastmod = 1
vim.g.hugowiki_lastmod_under_date = 1

local foo = write(
    'foo.md',
    lines('---', 'title: Foo', 'date: 2020-01-01T00:00:00+08:00', '---', '', '# Foo heading', '')
)
write('bar/index.md', lines('# Bar', ''))
write('baz/_index.md', lines('# Baz', ''))
write('a/b/page.md', lines('# Page', ''))
write('a/b/sibling.md', lines('# Sibling', ''))
write('rmdpage.Rmd', lines('# Rmd', ''))
write('rmdpage.md', lines('# Rmd', ''))
write('dual/index.Rmd', lines('# Dual', ''))
write('dual/index.md', lines('# Dual', ''))
write('left/same.md', lines('# Left', ''))
write('right/same.Rmd', lines('# Right', ''))
write('x/ambiguous.md', lines('# X', ''))
write('y/ambiguous.md', lines('# Y', ''))
write('index.md', lines('# Home', ''))
write('a/_index.md', lines('# A', ''))
write('a/b/_index.md', lines('# B', ''))
write('with space/_index.md', lines('# Space', ''))
write('with space/child/_index.md', lines('# Child', ''))
write('diary/_index.md', lines('# Diary', ''))

local hugowiki = require('hugowiki')
local links = require('hugowiki.links')
local headings = require('hugowiki.headings')
local fold = require('hugowiki.fold')
local punct = require('hugowiki.punct')
local commands = require('hugowiki.commands')

hugowiki.setup({ wrap = 0 })
eq(vim.g.hugowiki_wrap, 0, 'setup() writes vim.g configuration')

-- ---------------------------------------------------------------- at_home
edit(foo)
eq(hugowiki.at_home(), true, 'at_home inside site')
eq(vim.fn['hugowiki#at_home'](), 1, 'compat at_home returns numeric 1')
edit(vim.fn.tempname())
eq(hugowiki.at_home(), false, 'at_home outside site')
eq(vim.fn['hugowiki#at_home'](), 0, 'compat at_home returns numeric 0')

-- ---------------------------------------------------------------- create links
edit(foo)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'Some text here' })
vim.api.nvim_win_set_cursor(0, { 1, 5 })
eq(links.create('n'), 'text', 'create returns the word')
eq(vim.api.nvim_get_current_line(), 'Some [text]({{< relref "text" >}}) here', 'create wraps word')

vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'Hello world' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
eq(links.create('n'), 'Hello', 'create at start returns the word')
eq(vim.api.nvim_get_current_line(), '[Hello]({{< relref "Hello" >}}) world', 'create at start')

vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'hello' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
eq(links.create('n'), 'hello', 'create at end returns the word')
eq(vim.api.nvim_get_current_line(), '[hello]({{< relref "hello" >}})', 'create at end')

vim.api.nvim_buf_set_lines(0, 0, -1, false, { '   ' })
vim.api.nvim_win_set_cursor(0, { 1, 1 })
eq(links.create('n'), nil, 'create does nothing on whitespace')

vim.api.nvim_buf_set_lines(0, 0, -1, false, { '中文文本' })
vim.api.nvim_win_set_cursor(0, { 1, 3 })
eq(links.create('n'), '中文文本', 'create keeps a multibyte word intact')
eq(
    vim.api.nvim_get_current_line(),
    '[中文文本]({{< relref "中文文本" >}})',
    'create wraps a multibyte word'
)

-- Visual <CR> mapping wraps the selection and leaves visual mode.
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'Some text here' })
vim.api.nvim_win_set_cursor(0, { 1, 5 })
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('v3l<CR>', true, false, true), 'mx', false)
eq(
    vim.api.nvim_get_current_line(),
    'Some [text]({{< relref "text" >}}) here',
    'visual <CR> wraps the selection'
)
eq(vim.fn.mode(), 'n', 'visual <CR> leaves visual mode')

-- Normal <CR> mapping uses the public <Plug> callback.
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'Hello' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<CR>', true, false, true), 'mx', false)
eq(vim.api.nvim_get_current_line(), '[Hello]({{< relref "Hello" >}})', 'normal <CR> creates a link')

local imap = vim.fn.maparg(':', 'i', false, true)
eq(imap.buffer, 1, 'insert-mode punctuation map is buffer-local')

-- ---------------------------------------------------------------- resolve
edit(foo)
eq(links.resolve('/foo'), foo, 'absolute relref resolves to content root')
eq(links.resolve('bar'), content .. '/bar/index.md', 'bare name resolves to bundle index')
eq(links.resolve('baz'), content .. '/baz/_index.md', 'bare name resolves to section _index')
eq(links.resolve('missing'), '', 'missing bare name resolves to empty')

edit(content .. '/a/b/page.md')
eq(
    links.resolve('sibling'),
    content .. '/a/b/sibling.md',
    'relative path resolves next to current file'
)

edit(foo)
eq(links.resolve('ambiguous'), '', 'ambiguous bare name resolves to empty')
eq(links.resolve('/missing.md'), content .. '/missing.md', 'explicit markdown path is preserved')
eq(links.resolve('foo.md'), foo, 'explicit basename resolves by suffix')
eq(links.resolve('bar/'), content .. '/bar/index.md', 'relative trailing slash resolves to index')
eq(links.resolve('/bar/'), content .. '/bar/index.md', 'absolute trailing slash resolves to index')
eq(
    links.resolve('rmdpage'),
    content .. '/rmdpage.Rmd',
    'Rmd source wins over generated md for a basename'
)
eq(
    links.resolve('dual'),
    content .. '/dual/index.md',
    'leaf index.md wins over index.Rmd for a bundle'
)
eq(links.resolve('same'), '', 'different pages with different suffixes stay ambiguous')

-- ---------------------------------------------------------------- link scanner and follow
local function scan(text)
    return links._find_link_at(text, 0)
end

local scanned = scan('[^1]')
eq(scanned and scanned.type, 1, 'scanner finds footnote reference')
eq(scanned and scanned.captures[1], '^1', 'scanner captures footnote label')

scanned = scan('[Foo]({{< relref "foo#bar" >}})')
eq(scanned and scanned.type, 2, 'scanner finds relref')
eq(scanned and scanned.captures[2], 'foo', 'scanner captures relref target')
eq(scanned and scanned.captures[3], '#bar', 'scanner captures relref anchor')

scanned = scan('[Foo](#bar)')
eq(scanned and scanned.type, 3, 'scanner finds anchor link')
eq(scanned and scanned.captures[1], 'bar', 'scanner captures anchor')

scanned = scan('[Foo](https://example.org)')
eq(scanned and scanned.type, 4, 'scanner finds generic link')
eq(scanned and scanned.captures[1], 'https://example.org', 'scanner captures generic target')

eq(scan('plain text'), nil, 'scanner ignores plain text')

-- Footnote follow moves to the definition.
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'Text[^1]', '', '[^1]: note' })
vim.api.nvim_win_set_cursor(0, { 1, 5 })
links.follow()
eq(vim.api.nvim_win_get_cursor(0)[1], 3, 'follow footnote jumps to definition')

-- Relref follow opens the target file.
write('target.md', lines('# Intro', '', '# Target heading', ''))
vim.api.nvim_buf_set_lines(0, 0, -1, false, { '[Target]({{< relref "target" >}})' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
links.follow()
eq(vim.api.nvim_buf_get_name(0), content .. '/target.md', 'follow relref opens target')

-- Relref with an anchor also jumps to the heading after opening the file.
write('target2.md', lines('# Intro', '', '# Another heading', ''))
vim.api.nvim_buf_set_lines(0, 0, -1, false, { '[T]({{< relref "target2.md#another-heading" >}})' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
links.follow()
eq(vim.api.nvim_buf_get_name(0), content .. '/target2.md', 'relref anchor opens target')
eq(vim.api.nvim_win_get_cursor(0)[1], 3, 'relref anchor jumps to heading')

-- Anchor matching is case-insensitive and accepts id attributes.
vim.api.nvim_buf_set_lines(0, 0, -1, false, { '# Mixed Case {#target-id}', '', 'plain' })
vim.api.nvim_win_set_cursor(0, { 3, 0 })
eq(
    links.jump_to_anchor('TARGET-ID', 's'),
    true,
    'jump_to_anchor matches explicit id case-insensitively'
)
eq(vim.api.nvim_win_get_cursor(0)[1], 1, 'jump_to_anchor moves to the matched heading')

-- Link navigation finds the next link.
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'plain', '[Foo](#bar)' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
eq(links.find(false)[1], 2, 'find moves to the next link')

-- Anchor-only link jumps inside the current buffer.
vim.api.nvim_buf_set_lines(0, 0, -1, false, { '[Jump](#target-heading)', '', '# Target heading' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
links.follow()
eq(vim.api.nvim_win_get_cursor(0)[1], 3, 'follow anchor jumps to heading')

-- Following text with no link creates one.
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'NewPage' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
links.follow()
eq(vim.api.nvim_get_current_line(), '[NewPage]({{< relref "NewPage" >}})', 'follow creates a link')

-- ---------------------------------------------------------------- get_ref
edit(foo)
vim.api.nvim_win_set_cursor(0, { 6, 0 })
eq(links.get_ref('r'), '/foo#Foo heading', 'get_ref heading text')
eq(vim.fn.getreg('r'), '/foo#Foo heading', 'get_ref stores register')

edit(content .. '/bar/index.md')
vim.api.nvim_win_set_cursor(0, { 1, 0 })
eq(links.get_ref('r'), '/bar#Bar', 'get_ref bundle path')

edit(content .. '/index.md')
vim.api.nvim_win_set_cursor(0, { 1, 0 })
eq(links.get_ref('r'), '/#Home', 'get_ref content root index')

write('custom.md', lines('# Custom heading {#custom-anchor}', ''))
edit(content .. '/custom.md')
vim.api.nvim_win_set_cursor(0, { 1, 0 })
eq(links.get_ref('r'), '/custom#custom-anchor', 'get_ref explicit id')

write('attr.md', lines('# Attr heading {id="attr-id"}', ''))
edit(content .. '/attr.md')
vim.api.nvim_win_set_cursor(0, { 1, 0 })
eq(links.get_ref('r'), '/attr#attr-id', 'get_ref id attribute')

write('attr2.md', lines("# Attr heading {id='attr-id-2'}", ''))
edit(content .. '/attr2.md')
vim.api.nvim_win_set_cursor(0, { 1, 0 })
eq(links.get_ref('r'), '/attr2#attr-id-2', 'get_ref single-quoted id attribute')

-- ---------------------------------------------------------------- heading level
vim.api.nvim_buf_set_lines(0, 0, -1, false, { '## Heading', 'plain text', '####### too many' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
headings.change_level(3)
eq(vim.api.nvim_get_current_line(), '### Heading', 'change heading level down')
vim.api.nvim_win_set_cursor(0, { 2, 0 })
headings.change_level(2)
eq(vim.api.nvim_get_current_line(), '## plain text', 'change plain line into heading')
vim.api.nvim_win_set_cursor(0, { 3, 0 })
headings.change_level(1)
eq(vim.api.nvim_get_current_line(), '# too many', 'clamp heading level')

-- ---------------------------------------------------------------- shift titles
vim.api.nvim_buf_set_lines(0, 0, -1, false, { '# A', '## B', '### C', '## D', '# E' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
headings.shift(true)
eq(vim.api.nvim_get_current_line(), '## A', 'shift current heading')
eq(vim.api.nvim_buf_get_lines(0, 1, 4, false)[1], '### B', 'shift first subordinate heading')
eq(vim.api.nvim_buf_get_lines(0, 2, 5, false)[1], '#### C', 'shift nested subordinate heading')
eq(vim.api.nvim_buf_get_lines(0, 3, 6, false)[1], '### D', 'shift same-level subordinate heading')
eq(vim.api.nvim_buf_get_lines(0, 4, 5, false)[1], '# E', 'do not shift next same-level heading')

vim.api.nvim_win_set_cursor(0, { 1, 0 })
headings.shift(false)
eq(vim.api.nvim_get_current_line(), '# A', 'shift headings back down')

vim.api.nvim_buf_set_lines(0, 0, -1, false, { '# only', '## child' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
headings.shift(false)
eq(vim.api.nvim_get_current_line(), '# only', 'do not decrement a level-1 heading')

-- ---------------------------------------------------------------- lastmod
local mod_buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(mod_buf, 0, -1, false, {
    '---',
    'title: Post',
    'date: 2020-01-01T00:00:00+08:00',
    '---',
    'body',
})
vim.g.hugowiki_lastmod_under_date = 1
headings.update_modtime(mod_buf)
local mod_lines = vim.api.nvim_buf_get_lines(mod_buf, 0, -1, false)
eq(mod_lines[3], 'date: 2020-01-01T00:00:00+08:00', 'lastmod keeps date line')
check(starts_with(mod_lines[4], 'lastmod: '), 'lastmod inserted after date', mod_lines[4])
eq(mod_lines[5], '---', 'lastmod stays inside front matter')

vim.api.nvim_buf_set_lines(mod_buf, 0, -1, false, {
    '---',
    'title: Post',
    'lastmod: old',
    'date: 2020-01-01T00:00:00+08:00',
    '---',
    'body',
})
headings.update_modtime(mod_buf)
mod_lines = vim.api.nvim_buf_get_lines(mod_buf, 0, -1, false)
eq(mod_lines[3], 'date: 2020-01-01T00:00:00+08:00', 'lastmod moved after date')
check(starts_with(mod_lines[4], 'lastmod: '), 'lastmod moved value', mod_lines[4])
eq(mod_lines[5], '---', 'lastmod moved inside front matter')

vim.api.nvim_buf_set_lines(mod_buf, 0, -1, false, {
    '---',
    'title: Post',
    'date: 2020-01-01T00:00:00+08:00',
    'lastmod: old',
    '---',
    'body',
})
headings.update_modtime(mod_buf)
mod_lines = vim.api.nvim_buf_get_lines(mod_buf, 0, -1, false)
eq(mod_lines[5], '---', 'lastmod in place stays inside front matter')
check(starts_with(mod_lines[4], 'lastmod: '), 'lastmod in place is replaced', mod_lines[4])

vim.api.nvim_buf_set_lines(mod_buf, 0, -1, false, {
    '---',
    'title: Post',
    '---',
    'body',
})
headings.update_modtime(mod_buf)
mod_lines = vim.api.nvim_buf_get_lines(mod_buf, 0, -1, false)
check(
    starts_with(mod_lines[3], 'lastmod: '),
    'lastmod without date goes before delimiter',
    mod_lines[3]
)
eq(mod_lines[4], '---', 'lastmod without date stays inside')

-- ---------------------------------------------------------------- folds
local fold_buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(fold_buf, 0, -1, false, {
    '---',
    'title: Post',
    '---',
    '# H1',
    '## H2',
    '```lua',
    '# not a heading',
    '```',
    '$$',
    'x',
    '$$',
})
vim.api.nvim_set_current_buf(fold_buf)
eq(fold.foldexpr(1), 'a1', 'fold front matter start')
eq(fold.foldexpr(2), '1', 'fold front matter body')
eq(fold.foldexpr(3), 's1', 'fold front matter end')
eq(fold.foldexpr(4), '>1', 'fold h1')
eq(fold.foldexpr(5), '>2', 'fold h2')
eq(fold.foldexpr(6), 'a1', 'fold code fence start')
eq(fold.foldexpr(7), '1', 'fold code fence body')
eq(fold.foldexpr(8), 's1', 'fold code fence end')
eq(fold.foldexpr(9), 'a1', 'fold math start')
eq(fold.foldexpr(10), '1', 'fold math body')
eq(fold.foldexpr(11), 's1', 'fold math end')
eq(vim.fn['hugowiki#foldexpr'](4), '>1', 'Vimscript foldexpr shim delegates to Lua')

vim.wo.foldmethod = 'expr'
vim.wo.foldexpr = "v:lua.require'hugowiki'.foldexpr(v:lnum)"
vim.wo.foldtext = "v:lua.require'hugowiki'.foldtext()"
vim.cmd('normal! zM')
local fold_text = vim.fn.foldtextresult(1)
contains(fold_text, 'lines:', 'foldtext contains line count')
contains(fold_text, 'Post', 'foldtext shows front matter title')

vim.api.nvim_buf_set_lines(fold_buf, 0, -1, false, { '```', '# comment', '```', '## H2', '' })
eq(fold.foldexpr(4), '>1', 'a # inside a code fence does not count as H1')

-- ---------------------------------------------------------------- punctuation
vim.api.nvim_buf_set_lines(0, 0, -1, false, { '中文abc, def.', '中 ， 文', 'a1。2' })
for i = 1, 3 do
    vim.api.nvim_win_set_cursor(0, { i, 0 })
    punct.punc_conv()
end
eq(
    vim.api.nvim_buf_get_lines(0, 0, 1, false)[1],
    '中文 abc，def。',
    'punc_conv normalizes Chinese punctuation'
)
eq(
    vim.api.nvim_buf_get_lines(0, 1, 2, false)[1],
    '中，文',
    'punc_conv removes spaces around Chinese punctuation'
)
eq(vim.api.nvim_buf_get_lines(0, 2, 3, false)[1], 'a1.2', 'punc_conv converts numeric decimal mark')

vim.api.nvim_buf_set_lines(0, 0, -1, false, {
    '++insert++ ==mark== ^sup^ ~sub~',
    '{{% note %}}',
    'date: 2020-01-01 00:00',
})
punct.conv()
local conv_lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
contains(conv_lines[1], '<ins>insert</ins>', 'conv converts ++ to ins')
contains(conv_lines[1], '<mark>mark</mark>', 'conv converts == to mark')
contains(conv_lines[1], '<sup>sup</sup>', 'conv converts ^ to sup')
contains(conv_lines[1], '<sub>sub</sub>', 'conv converts ~ to sub')
eq(conv_lines[2], '{{% tab %}}', 'conv converts note to tab')
eq(conv_lines[3], 'date: 2020-01-01T00:00+08:00', 'conv fixes date format')

vim.api.nvim_buf_set_lines(0, 0, -1, false, { '{% note %}' })
punct.conv()
eq(vim.api.nvim_get_current_line(), '{{% tab %}}', 'conv upgrades old shortcode delimiters')

-- ---------------------------------------------------------------- completion
local dirs = commands.complete_dirs()
check(vim.tbl_contains(dirs, 'a/'), 'completion includes top-level section')
check(vim.tbl_contains(dirs, 'a/b/'), 'completion includes nested section')
check(vim.tbl_contains(dirs, 'with\\ space/'), 'completion escapes spaces')

local cmdline_dirs = vim.fn.getcompletion('HWNew ', 'cmdline')
check(vim.tbl_contains(cmdline_dirs, 'a/'), 'HWNew cmdline completion exposes sections')

-- ---------------------------------------------------------------- ftplugin
write('ft.md', lines('---', 'title: FT', 'date: 2020-01-01T00:00:00+08:00', '---', '# FT', ''))
edit(content .. '/ft.md')
eq(vim.bo.filetype, 'markdown', 'markdown filetype detected')
eq(vim.b.did_ftplugin_markdown_hugowiki, 1, 'markdown ftplugin ran')
eq(vim.wo.foldmethod, 'expr', 'foldmethod set by ftplugin')
contains(vim.fn.maparg('<CR>', 'n'), '<Plug>HWFollowLinkN', 'default <CR> mapping')
check(vim.fn.exists(':HWConv') == 2, 'HWConv is buffer-local', tostring(vim.fn.exists(':HWConv')))

local lastmod_autocmds =
    vim.api.nvim_get_autocmds({ event = 'BufWritePre', buffer = vim.api.nvim_get_current_buf() })
check(#lastmod_autocmds > 0, 'lastmod BufWritePre autocmd registered')

local rmd_path = write('knit.Rmd', lines('---', 'title: Knit', '---', '# Knit', ''))
edit(rmd_path)
vim.bo.filetype = 'rmd'
eq(vim.bo.filetype, 'rmd', 'rmd filetype')
eq(vim.b.did_ftplugin_rmd_hugowiki, 1, 'rmd ftplugin ran')
eq(vim.b.did_ftplugin_markdown_hugowiki, 1, 'rmd also runs markdown ftplugin')

-- The autocmd must actually write lastmod before the file hits disk.
local lastmod_file = write(
    'lastmod-write.md',
    lines('---', 'title: Lastmod', 'date: 2020-01-01T00:00:00+08:00', '---', '')
)
edit(lastmod_file)
vim.cmd('write')
local disk_lines = vim.fn.readfile(lastmod_file)
local has_lastmod = false
for _, line in ipairs(disk_lines) do
    if line:match('^lastmod: ') then
        has_lastmod = true
        break
    end
end
check(has_lastmod, 'BufWritePre writes lastmod to disk')

-- ---------------------------------------------------------------- HWNew / Hugo
if vim.fn.executable('hugo') == 1 then
    local site = vim.fn.tempname() .. '-hugo'
    mkdir(site .. '/content')
    mkdir(site .. '/archetypes')
    vim.fn.writefile({
        'baseURL = "https://example.org/"',
        'languageCode = "en-us"',
        'title = "Test Site"',
    }, site .. '/hugo.toml')
    vim.fn.writefile({
        '---',
        'title: "{{ replace .File.ContentBaseName "-" " " | title }}"',
        'date: {{ .Date }}',
        '---',
        '',
    }, site .. '/archetypes/default.md')

    vim.g.hugowiki_home = site .. '/'
    vim.g.hugowiki_auto_update_lastmod = 1

    local created = commands.new('content', 'test-post')
    eq(created, site .. '/content/test-post.md', 'HWNew creates a markdown page')
    check(vim.fn.filereadable(created) == 1, 'HWNew page exists on disk')
    eq(vim.api.nvim_buf_get_name(0), created, 'HWNew opens the created page')

    local bundle = commands.new('content', 'bundle/')
    eq(bundle, site .. '/content/bundle/index.md', 'HWNew expands a trailing slash to index.md')
    check(vim.fn.filereadable(bundle) == 1, 'HWNew bundle exists on disk')

    local rmd_created = commands.new('content', 'post.Rmd')
    eq(rmd_created, site .. '/content/post.Rmd', 'HWNew creates an Rmd source')
    check(
        vim.fn.filereadable(site .. '/content/post.md') == 1,
        'HWNew leaves the Hugo markdown source'
    )

    local diary = commands.new('diary')
    check(diary ~= nil and vim.fn.filereadable(diary) == 1, "HWNewDiary creates today's entry")
    if diary then
        check(
            diary:find('/content/diary/%d%d%d%d/%d%d/%d%d/index%.md$') ~= nil,
            'HWNewDiary uses YYYY/MM/DD/index.md'
        )
    end

    local prefixed = commands.new('content', 'content/prefixed')
    eq(prefixed, site .. '/content/prefixed.md', 'HWNew strips a leading content/ prefix')

    eq(
        commands.unescape_args('with\\ space/cmdpage'),
        'with space/cmdpage',
        'command arguments are unescaped'
    )
    vim.cmd('HWNew with\\ space/cmdpage')
    check(
        vim.fn.filereadable(site .. '/content/with space/cmdpage.md') == 1,
        'HWNew handles escaped spaces from completion'
    )

    local vimshim = vim.fn['hugowiki#new']('content', 'vimshim')
    eq(vimshim, site .. '/content/vimshim.md', 'Vimscript new() shim delegates to Lua')
    check(vim.fn.filereadable(vimshim) == 1, 'Vimscript new() shim creates the page')

    local duplicate = commands.new('content', 'test-post')
    eq(duplicate, nil, 'HWNew refuses to overwrite an existing page')
else
    print('hugo not found; skipping HWNew integration tests')
end

-- ---------------------------------------------------------------- R Markdown knitting
if vim.fn.executable('Rscript') == 1 and vim.fn.executable('hugo') == 1 then
    local site = vim.fn.tempname() .. '-knit'
    mkdir(site .. '/content')
    vim.fn.writefile({
        'args <- commandArgs(trailingOnly = TRUE)',
        'writeLines("# Knitted by test", args[2])',
    }, site .. '/knit.R')

    vim.g.hugowiki_home = site .. '/'
    vim.g.hugowiki_rmd_auto_knit = {
        enable = true,
        cwd = site,
        r_script = site .. '/knit.R',
    }

    local knit_rmd_path = site .. '/content/knit.Rmd'
    vim.fn.writefile({ '---', 'title: Knit', '---', '# Knit', '' }, knit_rmd_path)
    edit(knit_rmd_path)
    if vim.bo.filetype ~= 'rmd' then
        vim.bo.filetype = 'rmd'
    end
    eq(vim.b.did_ftplugin_rmd_hugowiki, 1, 'rmd ftplugin ran for knitting test')

    local knit_autocmds = vim.api.nvim_get_autocmds({
        event = 'BufWritePost',
        buffer = vim.api.nvim_get_current_buf(),
    })
    check(#knit_autocmds > 0, 'rmd BufWritePost autocmd registered')

    require('hugowiki.rmd').write_post()
    local finished = vim.wait(10000, function()
        return not require('hugowiki.rmd').running
    end, 50)
    check(finished, 'R Markdown knitting job finished')
    check(
        vim.fn.filereadable(site .. '/content/knit.md') == 1,
        'knitting wrote the markdown output'
    )
    if vim.fn.filereadable(site .. '/content/knit.md') == 1 then
        contains(
            table.concat(vim.fn.readfile(site .. '/content/knit.md'), '\n'),
            '# Knitted by test',
            'knitting output content'
        )
    end
else
    print('Rscript or hugo not found; skipping knitting integration test')
end

-- ---------------------------------------------------------------- results
print(('hugowiki tests: %d passed, %d failed'):format(passed, failed))
if failed > 0 then
    vim.cmd('cquit 1')
end
vim.cmd('qa!')
