-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Disable arrow keys to practice hjkl (insert mode keeps arrows enabled)
local modes = { "n", "v", "x", "o" }
for _, mode in ipairs(modes) do
  vim.keymap.set(mode, "<Left>", "<Nop>", { silent = true, desc = "Disabled (use h)" })
  vim.keymap.set(mode, "<Down>", "<Nop>", { silent = true, desc = "Disabled (use j)" })
  vim.keymap.set(mode, "<Up>", "<Nop>", { silent = true, desc = "Disabled (use k)" })
  vim.keymap.set(mode, "<Right>", "<Nop>", { silent = true, desc = "Disabled (use l)" })
end
