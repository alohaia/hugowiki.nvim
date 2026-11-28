-- Entry point for Neovim's plugin loader.
if vim.g.loaded_hugowiki == 1 then
    return
end
vim.g.loaded_hugowiki = 1

require('hugowiki').load()
