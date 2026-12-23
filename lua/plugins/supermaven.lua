-- Supermaven stopped taking new users in November 2025, and the website that
-- served its agent answers with an error. setup() would try to download a missing
-- agent, wait for that and fail, so without an installed one it stays off.
return {
  "supermaven-inc/supermaven-nvim",
  event = "InsertEnter",
  config = function()
    local agent = require("supermaven-nvim.binary.binary_fetcher"):local_binary_path()
    if not vim.uv.fs_stat(agent) then
      return
    end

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
