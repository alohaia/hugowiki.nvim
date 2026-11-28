# hugowiki.nvim

Neovim helpers for writing Hugo content as a wiki:

- create and follow `{{< relref >}}` links, anchors and footnotes
- fold headings, front matter, code blocks and math blocks
- maintain `lastmod` in YAML front matter
- normalize Chinese punctuation
- create new pages/diary entries with `hugo new`
- optionally knit R Markdown sources with `Rscript`

This version is a Lua rewrite of the original Vimscript plugin. Existing
`vim.g.hugowiki_*` configuration, commands, default mappings and `<Plug>`
mappings are preserved.

## Requirements

- Neovim 0.9 or newer
- [Hugo](https://gohugo.io/) for `:HWNew` / `:HWNewDiary`
- `Rscript` only if you use automatic R Markdown knitting

## Installation

With lazy.nvim (the configuration style used by the original plugin):

```lua
{
    'alohaia/hugowiki.nvim',
    config = function()
        vim.g.hugowiki_home = '~/homepage/'
        vim.g.hugowiki_auto_update_lastmod = 1
        vim.g.hugowiki_lastmod_under_date = 1
        vim.g.hugowiki_rmd_auto_knit = {
            enable = true,
            cwd = vim.g.hugowiki_home,
            r_script = vim.g.hugowiki_home .. 'utils/R/build_one.R',
        }
    end,
}
```

`require('hugowiki').setup()` is optional. Keys may be written with or without
the `hugowiki_` prefix:

```lua
require('hugowiki').setup({
    home = '~/homepage',
    wrap = 0,
    auto_save = 0,
    rmd_auto_knit = {
        enable = true,
        cwd = '~/homepage',
        r_script = '~/homepage/utils/R/build_one.R',
    },
})
```

## Configuration

All options can also be set through `vim.g.hugowiki_*`.

| Option | Default | Meaning |
| --- | --- | --- |
| `hugowiki_home` | required | Hugo site root; `~` is expanded |
| `hugowiki_follow_after_create` | `0` | open the new relref target after creating a link |
| `hugowiki_use_imaps` | `1` | install the insert-mode punctuation/heading maps |
| `hugowiki_disable_fold` | `0` | do not set `foldmethod=expr` |
| `hugowiki_wrap` | `1` | enable `wrap` in markdown buffers |
| `hugowiki_auto_save` | `1` | save on `InsertLeave` |
| `hugowiki_auto_update_lastmod` | `1` | update `lastmod` before writing |
| `hugowiki_lastmod_under_date` | `1` | keep `lastmod` immediately below `date:` |
| `hugowiki_snippy_integration` | `0` | hand the current relref to `snippy.shared` |
| `hugowiki_rmd_auto_knit.enable` | `false` | knit `.Rmd` files on `BufWritePost` |
| `hugowiki_rmd_auto_knit.cwd` | site root | working directory for `Rscript` |
| `hugowiki_rmd_auto_knit.r_script` | — | path to the build script |

`hugowiki_try_init_file` and `hugowiki_spellcheck_ignore_upcase` are accepted
for configuration compatibility. They were already unused by the old code (the
old `s:createFile()` had no caller, and the old syntax groups no longer exist),
so they are no-ops here as well.

## Commands

| Command | Description |
| --- | --- |
| `:HWNew [path]` | create a page under `content/`; without a path it prompts |
| `:HWNewDiary` | create `content/diary/YYYY/MM/DD/index.md` |
| `:HWConv` | convert legacy shortcode/HTML markup in the current buffer |

`:HWNew` normalizes the path before calling Hugo:

- `foo` → `content/foo.md`
- `foo/` → `content/foo/index.md`
- `foo.Rmd` → creates `foo.md` with Hugo and copies it to `foo.Rmd`
- a leading `content/` is stripped
- completion candidates and command arguments with spaces are handled correctly

## Default mappings

Buffer-local mappings are installed by the markdown/Rmd ftplugins.

| Mode | Mapping | Action |
| --- | --- | --- |
| `n`, `x` | `<CR>` | follow the link under the cursor, or wrap the word/selection in a relref |
| `n` | `<Leader>>>` | increase the current heading and its children |
| `n` | `<Leader><<` | decrease the current heading and its children |
| `n` | `<Leader>.` | normalize Chinese punctuation on the current line |
| `n` | `<C-1>` … `<C-6>` | set the heading level |
| `n`, `x`, `i` | `<C-,>` / `<C-.>` | wrap in `<sub>` / `<sup>` |
| `n` | `<Leader>J` | join the next line without a space |
| `n`, `x`, `i` | `<C-b>` / `<C-i>` | bold / italic |
| `x` | `<C-k>` | insert a markdown link, using the clipboard as URL when possible |
| `n`, `x` | `<M-h>` | wrap in a Hugo `hdt` shortcode |
| `n` | `<C-g>` | yank the current page/heading relref into register `r` |

With `hugowiki_use_imaps = 1`, `:`, `：`, `>` and `》` are smart at the start
of a line (turning into list/heading prefixes).

Public `<Plug>` mappings: `<Plug>HWFollowLinkN`, `<Plug>HWFollowLinkV`,
`<Plug>HWFindLinkP`, `<Plug>HWFindLinkN`, `<Plug>HWShiftTitlesInc`,
`<Plug>HWShiftTitlesDec`, `<Plug>HWPuncConv`.

## Lua API

```lua
local hw = require('hugowiki')

hw.setup(opts)                  -- optional
hw.at_home()                    -- boolean
hw.new(kind, path)              -- "content" or "diary"
hw.follow_link()
hw.find_link(backward)
hw.resolve(target)              -- relref target -> absolute path
hw.jump_to_anchor(anchor, flags)
hw.get_ref(reg)                 -- page#heading, optionally into a register
hw.change_heading_level(n)
hw.shift_titles(increase)
hw.update_modtime(buf)
hw.foldexpr(lnum)
hw.foldtext()
hw.punc_conv()
hw.conv()
hw.rmd_writepost()
```

## Link resolution

For a relref target:

- `/foo` resolves from `content/foo` (absolute content path)
- `foo/bar` resolves relative to the current file
- `foo` searches all of `content/` for a unique match
- `.Rmd`, `.md`, `index.md`, `_index.md` and their `.Rmd` variants are tried
- an explicitly named `.md`/`.Rmd` path is preserved, even if it does not exist yet
- ambiguous basenames are rejected instead of guessing

Following a link to a heading uses the heading text, `{#id}`, `id="..."`,
`id='...'` or `alias="..."` and treats `-` as either `-` or a space.

## Project layout

```text
plugin/hugowiki.lua          startup: commands, <Plug> maps, shim loading
ftplugin/markdown/hugowiki.lua
ftplugin/rmd/hugowiki.lua
lua/hugowiki/init.lua        public API
lua/hugowiki/config.lua      vim.g config + setup()
lua/hugowiki/links.lua       relrefs, footnotes, anchors, navigation
lua/hugowiki/headings.lua    heading levels, shift, lastmod
lua/hugowiki/fold.lua        fold expression/text with a per-buffer cache
lua/hugowiki/punct.lua       punctuation and legacy conversions
lua/hugowiki/commands.lua    :HWNew and completion
lua/hugowiki/rmd.lua         asynchronous Rscript knitting
lua/hugowiki/ftplugin.lua    buffer-local setup
autoload/hugowiki.vim        compatibility shim for hugowiki#...() callers
syntax/*.vim                 syntax definitions (declarative Vimscript)
```

The syntax files remain Vimscript because Neovim's syntax loader only loads
`syntax/*.vim`. They contain no plugin logic. `autoload/hugowiki.vim` is a thin
shim so existing calls such as `exists('*hugowiki#at_home')` and
`hugowiki#at_home()` keep working; all implementation is in Lua.

## Behavior changes from the Vimscript version

- Relative relrefs (`foo/bar`) now resolve relative to the current file; the old
  branch was unreachable because it tested an empty variable.
- `:HWNew` adds the missing `.md` / `index.md` suffix required by modern Hugo.
- Folding no longer depends on the removed `HWH*`/`HWCodeDelimiter*` syntax
  groups; it scans and caches the buffer instead.
- `lastmod` is written on `BufWritePre`, so it is actually saved with the file.
- Autocommands use per-buffer groups instead of a global `augroup autosave` that
  cleared every autosave command.
- R Markdown knitting uses `jobstart()`, captures stdout and stderr, and resets
  its running flag on failure.
- Plugin errors and warnings use `vim.notify()` instead of a mix of `echo`,
  `echomsg` and `echoerr`.

## Tests

```bash
./tests/run.sh
```

The suite is headless and uses a temporary Hugo site. Hugo and R Markdown
integration tests are skipped automatically when `hugo`/`Rscript` are not
installed.

## License

MIT, see [LICENSE](LICENSE).