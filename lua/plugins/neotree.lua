return {
  "nvim-neo-tree/neo-tree.nvim",
  branch = "v3.x",
  cmd = "Neotree",
  keys = { { "<leader>e", "<cmd>Neotree toggle<CR>", desc = "File tree" } },
  dependencies = {
    "nvim-lua/plenary.nvim",
    "nvim-tree/nvim-web-devicons",
    "MunifTanjim/nui.nvim",
  },
  init = function()
    -- Opening a directory (`nvim .`, the project picker) opens the tree
    vim.api.nvim_create_autocmd("BufEnter", {
      group = vim.api.nvim_create_augroup("neo-tree-directory", { clear = true }),
      callback = function(ev)
        if package.loaded["neo-tree"] then
          return true -- it handles directories itself from here on
        end
        if vim.fn.isdirectory(ev.file) == 1 then
          require("neo-tree.setup.netrw").hijack()
          return true
        end
      end,
    })
  end,
  opts = {
    close_if_last_window = true,
    popup_border_style = "rounded",
    filesystem = {
      filtered_items = {
        hide_dotfiles = false,
        hide_gitignored = false,
      },
    },
    window = { width = 30 },
  },
}
