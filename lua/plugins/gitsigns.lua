-- Git changes in the sign column, and keys to walk, undo and stage them
local signs = {
  add = { text = "+" },
  change = { text = "~" },
  delete = { text = "_" },
  topdelete = { text = "‾" },
  changedelete = { text = "~" },
}

local function git(action, ...)
  local args = { ... }
  return function()
    require("gitsigns")[action](unpack(args))
  end
end

return {
  "lewis6991/gitsigns.nvim",
  event = { "BufReadPost", "BufNewFile" },
  keys = {
    { "<leader>gn", git("nav_hunk", "next"), desc = "Next change" },
    { "<leader>gN", git("nav_hunk", "prev"), desc = "Previous change" },
    { "<leader>gp", git("preview_hunk"), desc = "Show what changed here" },
    { "<leader>gr", git("reset_hunk"), desc = "Undo this change" },
    { "<leader>gs", git("stage_hunk"), desc = "Stage / unstage this change" },
    { "<leader>gb", git("blame_line", { full = true }), desc = "Who changed this line" },
    { "<leader>gd", git("diffthis"), desc = "Compare file with the last commit" },
  },
  opts = { signs = signs, signs_staged = signs },
}
