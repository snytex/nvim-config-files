local dir = vim.fn.expand("~/nvim-plugins/scopebar.nvim")

return { -- Current scope (function / class / namespace) in the winbar, follows the cursor
  dir = dir,
  cond = vim.uv.fs_stat(dir) ~= nil, -- own plugin, not published: other machines may not have it
  event = "BufReadPost",
  config = function()
    require("scopebar").setup()
  end,
}
