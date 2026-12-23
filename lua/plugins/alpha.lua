-- Start screen
return {
  "goolord/alpha-nvim",
  event = "VimEnter",
  cond = function()
    return vim.fn.argc() == 0 -- not when opening a file
  end,
  config = function()
    local dashboard = require("alpha.themes.dashboard")

    dashboard.section.header.val = {
      "",
      "",
      "",
      " ██████   █████                                ███                 ",
      "░░██████ ░░███                                ░░░                  ",
      " ░███░███ ░███   ██████   ██████  █████ █████ ████  █████████████  ",
      " ░███░░███░███  ███░░███ ███░░███░░███ ░░███ ░░███ ░░███░░███░░███ ",
      " ░███ ░░██████ ░███████ ░███ ░███ ░███  ░███  ░███  ░███ ░███ ░███ ",
      " ░███  ░░█████ ░███░░░  ░███ ░███ ░░███ ███   ░███  ░███ ░███ ░███ ",
      " █████  ░░█████░░██████ ░░██████   ░░█████    █████ █████░███ █████",
      "░░░░░    ░░░░░  ░░░░░░   ░░░░░░     ░░░░░    ░░░░░ ░░░░░ ░░░ ░░░░░ ",
      "",
      "",
      "",
    }

    dashboard.section.buttons.val = {
      dashboard.button("p", "\u{f07b}  Projects", "<cmd>lua require('core.projects').pick()<CR>"),
      dashboard.button("r", "\u{f1da}  Recent files", "<cmd>Telescope oldfiles<CR>"),
      dashboard.button("f", "\u{f002}  Find file", "<cmd>Telescope find_files<CR>"),
      dashboard.button("g", "\u{f15c}  Find text", "<cmd>Telescope live_grep<CR>"),
      dashboard.button("n", "\u{f15b}  New file", "<cmd>enew | startinsert<CR>"),
      dashboard.button("k", "\u{f11c}  All shortcuts", "<cmd>Telescope keymaps<CR>"),
      dashboard.button("u", "\u{f021}  Update plugins", "<cmd>Lazy update<CR>"),
      dashboard.button("q", "\u{f011}  Quit", "<cmd>quitall<CR>"),
    }

    dashboard.section.footer.val = ("%s   %d plugins"):format(
      os.date("%d-%m-%Y   %H:%M"),
      require("lazy").stats().count
    )

    require("alpha").setup(dashboard.opts)
  end,
}
