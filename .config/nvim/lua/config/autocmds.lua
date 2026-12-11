-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

-- Keep native cmdline visible (prevents overlap/hidden input)
local cmdheight_group = vim.api.nvim_create_augroup("user_cmdheight_fix", { clear = true })
local function ensure_cmdheight()
  if vim.o.cmdheight ~= 1 then
    vim.o.cmdheight = 1
  end
end

vim.api.nvim_create_autocmd({ "VimEnter", "UIEnter", "CmdlineEnter", "CmdlineLeave", "TermLeave", "BufWinEnter" }, {
  group = cmdheight_group,
  callback = function()
    vim.schedule(ensure_cmdheight)
  end,
})

vim.api.nvim_create_autocmd("OptionSet", {
  group = cmdheight_group,
  pattern = "cmdheight",
  callback = ensure_cmdheight,
})
