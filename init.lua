vim.loader.enable() -- caches compiled Lua; lazy.nvim turns it on too, but only for what comes after it

require("core.options")
require("core.keymaps")
require("core.cpp_autosemicolon").setup()
require("core.cursor_color").setup()

-- Remove underlines for warn/hint severity (keeps errors underlined)
vim.diagnostic.config({ underline = { severity = { min = vim.diagnostic.severity.ERROR } } })

local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  local repo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", repo, lazypath })
  if vim.v.shell_error ~= 0 then
    error("Error cloning lazy.nvim:\n" .. out)
  end
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({ import = "plugins" }, {
  install = { colorscheme = { "vscode" } },
  change_detection = { notify = false },
  -- Read package files that plugins ship; not needed, and a broken one stops the start
  pkg = { enabled = false },
  rocks = { enabled = false },
  performance = {
    rtp = {
      -- neo-tree opens directories, and nothing uses the others
      disabled_plugins = { "netrwPlugin", "rplugin", "tohtml", "tutor" },
    },
  },
})
