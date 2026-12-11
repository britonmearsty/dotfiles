return {
  -- Odin language server (ols)
  -- https://github.com/DanielGavin/ols
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        ols = {},
      },
    },
  },

  -- Let Mason manage the ols binary (also ships odinfmt)
  {
    "mason-org/mason.nvim",
    opts = {
      ensure_installed = { "ols" },
    },
  },

  -- Format with odinfmt (part of ols) through conform
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        odin = { "odinfmt" },
      },
    },
  },

  -- Syntax highlighting / indentation / folds for .odin files
  {
    "nvim-treesitter/nvim-treesitter",
    opts = {
      ensure_installed = { "odin" },
    },
  },
}
