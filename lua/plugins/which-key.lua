-- Press Space (or any other prefix) and wait: a popup lists what comes next
return {
  "folke/which-key.nvim",
  event = "VeryLazy",
  opts = {
    preset = "helix",
    delay = 300,
    icons = { mappings = false },
    spec = {
      { "<leader>a", group = "ASCII art", mode = "x" },
      { "<leader>c", group = "Code" },
      { "<leader>d", group = "Debug / problems" },
      { "<leader>g", group = "Git" },
      { "<leader>l", group = "Lines" },
      { "<leader>m", group = "Make (build and run)" },
      { "<leader>s", group = "Search / session" },
      { "<leader>T", group = "Tab pages" },
      { "<leader>u", group = "Toggles" },
      { "<leader>w", group = "Workspace" },
    },
  },
}
