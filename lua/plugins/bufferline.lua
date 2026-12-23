return {
  "akinsho/bufferline.nvim",
  version = "*",
  event = "VeryLazy",
  dependencies = "nvim-tree/nvim-web-devicons",
  init = function()
    -- Reserve the line from the start, so loading late doesn't push the text down
    vim.o.showtabline = 2
    vim.o.tabline = " "
  end,
  opts = {
    options = {
      themable = false, -- otherwise the theme's own tab colours win over the ones below
      close_command = "Bdelete! %d",
      right_mouse_command = "Bdelete! %d",
      buffer_close_icon = "\u{f0156}",
      hover = { enabled = true, reveal = { "close" } }, -- a close button on the current tab only
      diagnostics = "nvim_lsp",
      offsets = {
        {
          filetype = "neo-tree",
          text = "File Explorer",
          text_align = "center",
          separator = true,
        },
      },
    },
    highlights = {
      fill = { bg = "NONE" }, -- removes the grey slab behind all tabs
      background = { bg = "NONE", fg = "#555555" }, -- inactive tabs: dimmed, blend into the editor
      buffer_visible = { bg = "NONE", fg = "#555555" },
      buffer_selected = { fg = "#ffffff", bold = true, italic = false },
      separator = { bg = "NONE", fg = "NONE" },
      separator_selected = { bg = "NONE", fg = "NONE" },
      separator_visible = { bg = "NONE", fg = "NONE" },
      indicator_selected = { bg = "NONE", fg = "#569cd6" },
    },
  },
  config = function(_, opts)
    require("bufferline").setup(opts)

    -- Every time the completion menu moves, Neovim evaluates the tabline again:
    -- 2 to 5 ms per typed character with a dozen buffers open. Nothing in it
    -- changes while typing except the modified mark, so reuse it until then.
    local render = _G.nvim_bufferline
    local line, state
    _G.nvim_bufferline = function()
      local typing = vim.api.nvim_get_mode().mode:find("^i") ~= nil
      local now = typing
        and table.concat({ vim.api.nvim_get_current_buf(), tostring(vim.bo.modified), vim.o.columns }, " ")
      if not typing or now ~= state then
        line, state = render(), now
      end
      return line
    end
    vim.api.nvim_create_autocmd({ "InsertLeave", "BufAdd", "BufDelete" }, {
      group = vim.api.nvim_create_augroup("bufferline-typing", { clear = true }),
      callback = vim.schedule_wrap(function() -- BufDelete comes before the file is off the list
        state = nil
        vim.cmd.redrawtabline()
      end),
    })
  end,
}
