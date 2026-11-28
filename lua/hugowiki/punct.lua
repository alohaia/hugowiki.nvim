-- Chinese punctuation cleanup and legacy document conversions.
local M = {}

-- Buffer-local substitutions applied to the current line by <Plug>HWPuncConv.
local PUNC_COMMANDS = {
    [==[silent! s/\s*,\s*/，/ge]==],
    [==[silent! s/\s*\.\s*/。/ge]==],
    [==[silent! s/\s*(\s*/（/ge]==],
    [==[silent! s/\s*)\s*/）/ge]==],
    [==[silent! s/\s*:\s*/：/ge]==],
    [==[silent! s/\s*;\s*/；/ge]==],
    [==[silent! s/\s*!\s*/！/ge]==],
    [==[silent! s/\s*?\s*/？/ge]==],
    [==[silent! s/\s*[~～]\s*/--/ge]==],
    [==[silent! s/^\(\s*\d\+\)。/\1. /ge]==],
    [==[silent! s/\d\zs。\ze\d/./ge]==],
    [==[silent! s/"\(.\{-}\)"/“\1”/ge]==],
    [==[silent! s/\(\[.\{-}\]\)（\(.\{-}\)）/\1(\2)/ge]==],
    [==[silent! s/\([\u4e00-\u9fff]\)\ze\(\w\)/\1 /ge]==],
    [==[silent! s/\(\w\|%\)\ze\([\u4e00-\u9fff]\)/\1 /ge]==],
    [==[silent! s/\([\u4e00-\u9fff，。！？“”；：、（）]\)\s\+\ze\([\u4e00-\u9fff，。！？“”；：、（）]\)/\1/ge]==],
    [==[silent! s/\(\d\)\s\+%/\1%/ge]==],
    [==[silent! s/\(\d\)\s\+\ze\(\d\)/\1/ge]==],
    [==[silent! s/^：/: /e]==],
    [==[silent! s/\s\+$//e]==],
}

-- Whole-buffer conversions formerly provided by g:hugowiki#Conv().
local CONV_COMMANDS = {
    [==[silent! %s/{\@<!{%/{{%/g]==],
    [==[silent! %s/%}}\@!/%}}/g]==],
    [==[silent! %s/++\(.\{-}\)++/<ins>\1<\/ins>/g]==],
    [==[silent! %s/==\(.\{-}\)==/<mark>\1<\/mark>/g]==],
    [==[silent! %s/<a href="{{% post_path \(\S*\) %}}\(.\{-}\)">\(.\{-}\)<\/a>/[\3]({{< relref "\1\2" >}})/g]==],
    [==[silent! %s/?highlight=.\{-}"/"/g]==],
    [==[silent! %s/{{% note/{{% tab/g]==],
    [==[silent! %s/{{% endnote/{{% \/tab/g]==],
    [==[silent! %s/{{% end\(\S*\) %}}/{{% \/\1 %}}/g]==],
    [==[silent! %s/endhzl/\/hzl/g]==],
    [==[silent! %s/hzl \(\S\) %}}/hzl "\1" %}}/g]==],
    [==[silent! %s/\^\(.\{-}\)\^/<sup>\1<\/sup>/g]==],
    [==[silent! %s/\(\\\|\~\)\@<!\~\([^~ ]\{1,}\)\~\~\@!/<sub>\2<\/sub>/g]==],
    [==[silent! %s/\(\s*- .*\)：$/\1/g]==],
    [==[silent! %s/date: \(\S\+\) \(\S\+\)/date: \1T\2+08:00/g]==],
}

local function run(commands)
    for _, command in ipairs(commands) do
        vim.cmd(command)
    end
end

--- Normalize Chinese punctuation on the current line.
function M.punc_conv()
    run(PUNC_COMMANDS)
end

--- Run the historical whole-buffer Hugo/HTML conversions.
function M.conv()
    run(CONV_COMMANDS)
end

return M
