-- Search and replace across the project, with a live preview
local function open(prefills)
  return function()
    require("grug-far").open({ transient = true, prefills = prefills and prefills() })
  end
end

return {
  "MagicDuck/grug-far.nvim",
  keys = {
    { "<leader>sR", open(), desc = "Replace in project" },
    {
      "<leader>sR",
      function()
        require("grug-far").with_visual_selection({ transient = true })
      end,
      mode = "x",
      desc = "Replace selection in project",
    },
    {
      "<leader>sW",
      open(function()
        return { search = vim.fn.expand("<cword>") }
      end),
      desc = "Replace word under cursor in project",
    },
  },
  opts = {},
}
