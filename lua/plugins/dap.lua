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
  { "<leader>mb", "build", "Build (F7)" },
  { "<leader>mr", "run", "Build and run (Ctrl-F5)" },
  { "<leader>ma", "set_args", "Set program arguments" },
  { "<leader>mt", "pick_target", "Choose which program to start" },
  { "<leader>mc", "pick_config", "Choose Debug, Release or Sanitizers" },
  { "<leader>mg", "reconfigure", "Run CMake again and build" },
  { "<leader>mx", "cancel", "Cancel the build" },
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
    { "<F5>", debugger("start"), desc = "Debug: build and start / continue" },
    { "<S-F5>", debugger("stop"), mode = { "n", "t" }, desc = "Debug: stop" },
    { "<C-S-F5>", debugger("restart"), desc = "Debug: rebuild and restart" },
    { "<F6>", debugger("pause"), desc = "Debug: pause the program" },
    { "<F9>", debugger("toggle_breakpoint"), desc = "Debug: breakpoint on / off" },
    { "<F10>", step("step_over"), desc = "Debug: next line" },
    { "<F11>", step("step_into"), desc = "Debug: step into the call" },
    { "<F12>", step("step_out"), desc = "Debug: step out to the caller" },
    { "<S-F11>", step("step_out"), desc = "Debug: step out to the caller" },
    { "<leader>db", debugger("toggle_breakpoint"), desc = "Breakpoint on / off (F9)" },
    { "<leader>dB", debugger("conditional_breakpoint"), desc = "Breakpoint with a condition" },
    { "<leader>dp", debugger("log_point"), desc = "Print here without stopping" },
    { "<leader>dx", debugger("clear_breakpoints"), desc = "Remove all breakpoints" },
    { "<leader>dc", debugger("start"), desc = "Build and start / continue (F5)" },
    { "<leader>dC", step("run_to_cursor"), desc = "Run to the cursor" },
    { "<leader>dl", step("run_last"), desc = "Start the last session again" },
    { "<leader>dn", step("step_over"), desc = "Next line (F10)" },
    { "<leader>di", step("step_into"), desc = "Step into the call (F11)" },
    { "<leader>dO", step("step_out"), desc = "Step out to the caller (F12)" },
    { "<leader>dk", step("up"), desc = "Look at the caller (up the stack)" },
    { "<leader>dj", step("down"), desc = "Back down the stack" },
    { "<leader>de", debugger("evaluate"), mode = { "n", "x" }, desc = "Evaluate an expression" },
    { "<leader>dw", debugger("watch"), mode = { "n", "x" }, desc = "Watch the variable under the cursor" },
    {
      "<leader>dr",
      function()
        dap().repl.open()
      end,
      desc = "Debugger console",
    },
    {
      "<leader>du",
      function()
        require("dap-view").toggle(true)
      end,
      desc = "Show / hide the debug panel",
    },
    { "<leader>da", debugger("attach"), desc = "Attach to a running program" },
    { "<leader>dR", debugger("restart"), desc = "Rebuild and restart" },
    { "<leader>dq", debugger("stop"), desc = "Stop debugging (Shift-F5)" },
  },
}
