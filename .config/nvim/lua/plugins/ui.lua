return {
  {
    "folke/noice.nvim",
    opts = {
      -- Fully native command line/messages/confirm prompts (bottom, no overlap)
      cmdline = { enabled = false },
      messages = { enabled = false },
      popupmenu = { enabled = false },
      presets = {
        lsp_doc_border = true,
      },
    },
  },
  {
    "saghen/blink.cmp",
    opts = {
      cmdline = { enabled = false },
      completion = {
        menu = { border = "single" },
        documentation = { window = { border = "single" } },
      },
      signature = { window = { border = "single" } },
    },
  },
}
