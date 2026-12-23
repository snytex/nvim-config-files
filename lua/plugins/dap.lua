local function dap()
  return require("dap")
end

--- Calls a function of core/build/debugger.lua, which loads nvim-dap when first needed
local function debugger(action)
  return function()
    require("core.build.debugger")[action]()
  end
end

local function step(action)
  return function()
    dap()[action]()
  end
end

-- Building and running needs no plugin, so these don't load nvim-dap
local BUILD_KEYS = {
  { "<F7>", "build", "Build" },
  { "<C-F5>", "run", "Run without debugging", { "n", "t" } }, -- "t": also from the running program
  { "<leader>mb", "build", "[M]ake: [B]uild (F7)" },
  { "<leader>mr", "run", "[M]ake: build and [R]un (Ctrl-F5)" },
  { "<leader>ma", "set_args", "[M]ake: program [A]rguments" },
  { "<leader>mt", "pick_target", "[M]ake: choose which program [T]o start" },
  { "<leader>mc", "pick_config", "[M]ake: [C]hoose Debug, Release or Sanitizers" },
  { "<leader>mg", "reconfigure", "[M]ake: run CMake again (finds new files) and build" },
  { "<leader>mx", "cancel", "[M]ake: cancel the build" },
}

return {
  "mfussenegger/nvim-dap",
  -- Pinned: later commits have a pkg.json that crashes lazy.nvim 11.17.5 at startup
  dependencies = { { "igorlfs/nvim-dap-view", tag = "v1.4.0" } },
  init = function()
    require("core.build.breakpoints").setup()
    for _, key in ipairs(BUILD_KEYS) do
      vim.keymap.set(key[4] or "n", key[1], function()
        require("core.build")[key[2]]()
      end, { desc = key[3] })
    end
  end,
  config = function()
    require("core.build.debugger").setup()
  end,
  -- <leader>do stays the diagnostics toggle (core/keymaps.lua), so step-out is <leader>dO
  keys = {
    { "<F5>", debugger("start"), desc = "Debug: Build and start / Continue" },
    { "<S-F5>", debugger("stop"), mode = { "n", "t" }, desc = "Debug: Stop (also a build or a Ctrl-F5 program)" },
    { "<C-S-F5>", debugger("restart"), desc = "Debug: Rebuild and restart" },
    { "<F6>", debugger("pause"), desc = "Debug: Pause the running program" },
    { "<F9>", debugger("toggle_breakpoint"), desc = "Debug: Toggle breakpoint" },
    { "<F10>", step("step_over"), desc = "Debug: Step Over" },
    { "<F11>", step("step_into"), desc = "Debug: Step Into" },
    { "<F12>", step("step_out"), desc = "Debug: Step Out" },
    { "<S-F11>", step("step_out"), desc = "Debug: Step Out" },
    { "<leader>db", debugger("toggle_breakpoint"), desc = "[D]ebug [B]reakpoint" },
    { "<leader>dB", debugger("conditional_breakpoint"), desc = "[D]ebug conditional [B]reakpoint" },
    { "<leader>dp", debugger("log_point"), desc = "[D]ebug [P]rint: log a message here without stopping" },
    { "<leader>dx", debugger("clear_breakpoints"), desc = "[D]ebug: remove all breakpoints" },
    { "<leader>dc", debugger("start"), desc = "[D]ebug [C]ontinue" },
    { "<leader>dC", step("run_to_cursor"), desc = "[D]ebug: run to [C]ursor" },
    { "<leader>dl", step("run_last"), desc = "[D]ebug run [L]ast" },
    { "<leader>dn", step("step_over"), desc = "[D]ebug [N]ext (step over)" },
    { "<leader>di", step("step_into"), desc = "[D]ebug Step [I]nto" },
    { "<leader>dO", step("step_out"), desc = "[D]ebug Step [O]ut" },
    { "<leader>dk", step("up"), desc = "[D]ebug: go to the caller (up the stack)" },
    { "<leader>dj", step("down"), desc = "[D]ebug: go back down the stack" },
    { "<leader>de", debugger("evaluate"), mode = { "n", "x" }, desc = "[D]ebug [E]valuate an expression" },
    { "<leader>dw", debugger("watch"), mode = { "n", "x" }, desc = "[D]ebug [W]atch the variable under the cursor" },
    {
      "<leader>dr",
      function()
        dap().repl.open()
      end,
      desc = "[D]ebug [R]EPL",
    },
    {
      "<leader>du",
      function()
        require("dap-view").toggle(true)
      end,
      desc = "[D]ebug [U]I",
    },
    { "<leader>da", debugger("attach"), desc = "[D]ebug: [A]ttach to a running program" },
    { "<leader>dR", debugger("restart"), desc = "[D]ebug: rebuild and [R]estart" },
    { "<leader>dq", debugger("stop"), desc = "[D]ebug [Q]uit" },
  },
}
