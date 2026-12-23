-- Supermaven was shut down for new users in November 2025 and its website, which
-- served the agent binary, is gone. An installed agent still gets completions,
-- but without one setup() fails with an error, so then it stays off.
local data = vim.env.XDG_DATA_HOME and vim.env.XDG_DATA_HOME .. "/supermaven" or "~/.supermaven"
local agent = vim.fn.glob(data .. "/binary/*/*/sm-agent")

return {
  "supermaven-inc/supermaven-nvim",
  cond = agent ~= "",
  event = "InsertEnter",
  config = function()
    -- Its own color option only takes effect on VimEnter, which is over by now
    vim.api.nvim_set_hl(0, "SupermavenSuggestion", { fg = "#6e6e6e", ctermfg = 244 })
    require("supermaven-nvim.completion_preview").suggestion_group = "SupermavenSuggestion"
    require("supermaven-nvim").setup({
      -- <Tab> belongs to plugins/autocompletion.lua. The mapping Supermaven sets
      -- itself puts a plain Tab behind the keys still waiting, so macros broke.
      keymaps = { accept_suggestion = "<Plug>(SupermavenAccept)" },
    })
  end,
}
