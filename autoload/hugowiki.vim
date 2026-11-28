" Compatibility shim for the pre-1.0 Vimscript API.
"
" All implementation lives in Lua.  These wrappers are kept because external
" configuration may call `exists('*hugowiki#at_home')` (autoload functions are
" not discovered by exists() until the script is sourced, so plugin/hugowiki.lua
" sources this file eagerly).

function! hugowiki#at_home() abort
    return luaeval("require('hugowiki').at_home() and 1 or 0")
endfunction

function! hugowiki#foldexpr(lnum) abort
    return luaeval("require('hugowiki').foldexpr(_A[1])", [a:lnum])
endfunction

function! hugowiki#foldtext() abort
    return luaeval("require('hugowiki').foldtext()")
endfunction

function! hugowiki#UpdateModTime(buf) abort
    return luaeval("require('hugowiki').update_modtime(_A[1])", [a:buf])
endfunction

function! hugowiki#changeHeadingLevel(level) abort
    return luaeval("require('hugowiki').change_heading_level(_A[1])", [a:level])
endfunction

function! hugowiki#new(...) abort
    return luaeval("require('hugowiki').new(_A[1], _A[2])", a:000)
endfunction

function! hugowiki#Conv() abort
    return luaeval("require('hugowiki').conv()")
endfunction

function! hugowiki#get_ref(...) abort
    return luaeval("require('hugowiki').get_ref(_A[1])", a:000)
endfunction

function! hugowiki#rmd_writepost() abort
    return luaeval("require('hugowiki').rmd_writepost()")
endfunction