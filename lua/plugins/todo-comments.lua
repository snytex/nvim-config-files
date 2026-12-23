-- Highlights TODO / FIXME / HACK / WARN / PERF / NOTE / TEST in comments.
return {
  "folke/todo-comments.nvim",
  event = { "BufReadPost", "BufNewFile" },
  dependencies = { "nvim-lua/plenary.nvim" },
  keys = {
    { "<leader>st", "<cmd>TodoTelescope<CR>", desc = "TODO comments" },
  },
  opts = {
    signs = false, -- keep the sign column for gitsigns/diagnostics
  },
}
