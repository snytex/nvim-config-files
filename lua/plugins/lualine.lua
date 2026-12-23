-- Set lualine as statusline
local function wide()
  return vim.fn.winwidth(0) > 100
end

return {
  "nvim-lualine/lualine.nvim",
  event = "VeryLazy",
  dependencies = "nvim-tree/nvim-web-devicons",
  init = function()
    vim.o.statusline = " " -- until it loads, instead of flashing the built-in one
  end,
  opts = {
    options = {
      theme = "nord",
      -- Icons are written as escapes so that pasting this file can't strip them
      section_separators = { left = "\u{e0bc}", right = "\u{e0ba}" },
      component_separators = { left = "\u{e0bb}", right = "\u{e0bb}" },
      disabled_filetypes = { "alpha", "neo-tree" },
    },
    sections = {
      lualine_a = {
        {
          "mode",
          fmt = function(mode)
            return "\u{e7c5} " .. (wide() and mode or mode:sub(1, 1))
          end,
        },
      },
      lualine_b = { "branch" },
      lualine_c = { "filename" },
      lualine_x = {
        {
          "diagnostics",
          sources = { "nvim_diagnostic" },
          sections = { "error", "warn" },
          symbols = { error = "\u{f188} ", warn = "\u{f071} " },
          colored = false,
          cond = wide,
        },
        {
          "diff",
          colored = false,
          symbols = { added = "\u{f457} ", modified = "\u{f459} ", removed = "\u{f458} " },
          cond = wide,
        },
        { "encoding", cond = wide },
        { "filetype", cond = wide },
      },
      lualine_y = { "location" },
      lualine_z = { "progress" },
    },
    inactive_sections = {
      lualine_c = { { "filename", path = 1 } },
      lualine_x = { { "location", padding = 0 } },
    },
  },
}
