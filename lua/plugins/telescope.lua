-- Fuzzy finder for files, text, symbols and everything else
local function builtin(name, opts)
  return function()
    require("telescope.builtin")[name](opts)
  end
end

-- The same, but searching the current file's project
local function in_project(name, opts)
  return function()
    local cwd = require("core.projects").root()
    require("telescope.builtin")[name](vim.tbl_extend("force", { cwd = cwd }, opts or {}))
  end
end

return {
  "nvim-telescope/telescope.nvim",
  branch = "master",
  cmd = "Telescope",
  dependencies = {
    "nvim-lua/plenary.nvim",
    {
      "nvim-telescope/telescope-fzf-native.nvim",
      build = "make",
      cond = function()
        return vim.fn.executable("make") == 1
      end,
    },
    "nvim-telescope/telescope-ui-select.nvim",
    "nvim-tree/nvim-web-devicons",
  },
  keys = {
    { "<F1>", builtin("keymaps"), desc = "Search all shortcuts" },
    { "<leader>t", "<cmd>Telescope<CR>", desc = "All searches (Telescope)" },
    { "<leader><leader>", builtin("buffers", { sort_mru = true, ignore_current_buffer = true }), desc = "Open files" },
    { "<leader>/", builtin("current_buffer_fuzzy_find", { previewer = false }), desc = "Search in this file" },
    { "<leader>sf", in_project("find_files"), desc = "Find file" },
    {
      "<leader>sF",
      in_project("find_files", { find_command = { "rg", "--files", "--no-ignore", "--color", "never" } }),
      desc = "Find file (also ignored: build, libraries)",
    },
    { "<leader>sg", in_project("live_grep"), desc = "Search text in project" },
    {
      "<leader>sG",
      in_project("live_grep", { additional_args = { "--no-ignore" } }),
      desc = "Search text (also ignored: build, libraries)",
    },
    { "<leader>sw", in_project("grep_string"), desc = "Search word under cursor" },
    {
      "<leader>s/",
      builtin("live_grep", { grep_open_files = true, prompt_title = "Search in open files" }),
      desc = "Search text in open files",
    },
    { "<leader>s.", builtin("oldfiles"), desc = "Recent files" },
    { "<leader>sr", builtin("resume"), desc = "Repeat last search" },
    { "<leader>sd", builtin("diagnostics"), desc = "Problems in project" },
    { "<leader>sh", builtin("help_tags"), desc = "Neovim help" },
    { "<leader>sk", builtin("keymaps"), desc = "Shortcuts" },
    { "<leader>gc", builtin("git_commits"), desc = "Commits" },
    { "<leader>gf", builtin("git_status"), desc = "Changed files" },
    { "<leader>gh", builtin("git_bcommits"), desc = "History of this file" },
  },
  init = function()
    -- Load Telescope for the first vim.ui.select(); its ui-select extension
    -- then takes over.
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.ui.select = function(...)
      require("lazy").load({ plugins = { "telescope.nvim" } })
      return vim.ui.select(...)
    end
  end,
  config = function()
    local telescope = require("telescope")
    local actions = require("telescope.actions")
    -- rg already skips what .gitignore lists, so build/ stays out of the results.
    -- These are for folders without one. ("!**/.git/*" keeps .github visible.)
    local rg_args = { "--hidden", "--no-require-git" }
    for _, dir in ipairs({ ".git", ".cache", "node_modules", ".venv", "CMakeFiles" }) do
      vim.list_extend(rg_args, { "--glob", "!**/" .. dir .. "/*" })
    end

    telescope.setup({
      defaults = {
        path_display = { "filename_first" },
        mappings = {
          i = {
            ["<C-k>"] = actions.move_selection_previous,
            ["<C-j>"] = actions.move_selection_next,
            ["<C-l>"] = actions.select_default,
          },
        },
      },
      pickers = {
        find_files = { find_command = vim.list_extend({ "rg", "--files", "--color", "never" }, rg_args) },
        live_grep = { additional_args = rg_args },
        grep_string = { additional_args = rg_args },
      },
      extensions = {
        ["ui-select"] = { require("telescope.themes").get_dropdown() },
      },
    })

    pcall(telescope.load_extension, "fzf")
    telescope.load_extension("ui-select")
  end,
}
