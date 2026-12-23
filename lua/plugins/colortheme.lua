return {
  "Mofiqul/vscode.nvim",
  priority = 1000,
  config = function()
    require("vscode").setup({
      style = "dark",
      transparent = true,
      italic_comments = true,
    })
    vim.cmd.colorscheme("vscode")
    require("core.obsidian_syntax").setup()

    local hl = function(name, spec)
      vim.api.nvim_set_hl(0, name, spec)
    end
    hl("TabLineFill", { bg = "NONE" })
    hl("TabLine", { bg = "NONE" })
    -- Completion menu (plugins/autocompletion.lua)
    hl("CmpNormal", { bg = "NONE" })
    hl("CmpDocNormal", { bg = "NONE" })
    hl("CmpSelected", { bg = "#2a2a3a", bold = true })
    hl("CmpBorder", { fg = "#3a3a4a" })
    -- Don't grey out unused code. Has to come after the theme, which sets it.
    hl("DiagnosticUnnecessary", {})
  end,
}
