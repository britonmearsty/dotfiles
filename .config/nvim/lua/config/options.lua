-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- Sharp borders for floating windows (Neovim 0.11+)
vim.o.winborder = "single"

vim.diagnostic.config({
  float = { border = "single" },
})

-- Keep native cmdline visible
vim.o.cmdheight = 1
