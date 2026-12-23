-- Diagnostics as a wrapped box next to the line the cursor is on, instead of
-- Neovim's virtual text on every line
return {
  "rachartier/tiny-inline-diagnostic.nvim",
  event = "LspAttach",
  opts = {
    preset = "modern",
    options = {
      show_source = true,
      throttle = 20,
      softwrap = 15,
      multiple_diag_under_cursor = true,
      multilines = true,
      overflow = { mode = "wrap" },
    },
  },
}
