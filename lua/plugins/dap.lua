local CODELLDB = vim.fn.stdpath("data") .. "/mason/bin/codelldb"

-- lldb shows these as "{...}" on its own
local LLDB_SETUP = {
  "type summary add -x '^glm::vec<2,' -s '(${var.x}, ${var.y})'",
  "type summary add -x '^glm::vec<3,' -s '(${var.x}, ${var.y}, ${var.z})'",
  "type summary add -x '^glm::vec<4,' -s '(${var.x}, ${var.y}, ${var.z}, ${var.w})'",
  "type summary add -x '^glm::qua<' -s '(${var.x}, ${var.y}, ${var.z}, w ${var.w})'",
  "type summary add -x '^std::expected<' -o \"ok = valobj.GetChildMemberWithName('_M_has_value').GetValueAsUnsigned(); "
    .. "v = valobj.GetChildMemberWithName('_M_val' if ok else '_M_unex'); "
    .. "return ('value ' if ok else 'error ') + (v.GetSummary() or v.GetValue() or '{...}')\"",
}

local function dap() return require("dap") end

local function build() return require("core.build") end

--- Installs the debugger the first time it is needed
local function with_codelldb(fn)
  if vim.uv.fs_stat(CODELLDB) then
    return fn()
  end
  vim.notify("Installing the debugger (codelldb), this happens only once…")
  local registry = require("mason-registry")
  registry.refresh(vim.schedule_wrap(function()
    registry.get_package("codelldb"):install(
      {},
      vim.schedule_wrap(function(ok, err)
        if ok then
          fn()
        else
          vim.notify("Could not install codelldb: " .. tostring(err), vim.log.levels.ERROR)
        end
      end)
    )
  end))
end

local terminal -- buffer with the program's input and output

--- codelldb starts programs in the terminal through a helper that ends with an error
--- message instead of the exit code. Hide that and keep the terminal for our own line.
local function wrap_terminal(session)
  local handlers = session.handlers.reverse_requests
  local run_in_terminal = handlers.runInTerminal
  handlers.runInTerminal = function(self, request)
    if terminal and vim.api.nvim_buf_is_valid(terminal) then
      vim.api.nvim_buf_delete(terminal, { force = true })
    end
    local wrapper = { "sh", "-c", [[trap '' INT; "$@" 2>/dev/null; exec sleep infinity]], "sh" }
    request.arguments.args = vim.list_extend(wrapper, request.arguments.args)
    run_in_terminal(self, request)
    terminal = self.term_buf
    vim.keymap.set("n", "q", "<cmd>close<CR>", { buffer = terminal, desc = "Close the program's output" })
  end
end

local function show_exit_code(session, event)
  if session.term_buf and session.config.type == "codelldb" then
    local tty = vim.api.nvim_get_chan_info(vim.bo[session.term_buf].channel).pty
    vim.fn.writefile({ "", ("[Program exited with code %d]"):format(event.exitCode) }, tty)
  end
end

local function launch(program)
  with_codelldb(function()
    require("core.build.breakpoints").load_files(program.cwd)
    dap().run({
      name = program.name,
      type = "codelldb",
      request = "launch",
      program = program.path,
      args = program.args,
      cwd = program.cwd,
      env = program.env,
      terminal = "integrated", -- a real terminal, so std::cin works
      -- "rust" only for Rust: its formatters hang codelldb on some C++ values
      sourceLanguages = { program.lang },
      initCommands = LLDB_SETUP,
    })
  end)
end

local function start_or_continue()
  -- dap.configurations: languages that aren't built here (C#)
  if dap().session() or dap().configurations[vim.bo.filetype] then
    dap().continue()
  else
    build().build(launch)
  end
end

local function close_panel()
  require("dap-view").close(true)
end

local function stop()
  if build().cancel() then
    vim.notify("Build cancelled")
  elseif dap().session() then
    dap().terminate({ on_done = vim.schedule_wrap(close_panel) })
  else
    close_panel() -- what is left of the last session: the program's output
  end
end

local function restart() if dap().session() then
    dap().terminate({ on_done = vim.schedule_wrap(start_or_continue) })
  else
    start_or_continue()
  end end

local function attach()
  local ok, scope = pcall(vim.fn.readfile, "/proc/sys/kernel/yama/ptrace_scope")
  if ok and scope[1] ~= "0" then
    return vim.notify(
      "Linux only lets debuggers attach to programs they started. To allow it until the next reboot:\n"
        .. "sudo sysctl kernel.yama.ptrace_scope=0",
      vim.log.levels.WARN
    )
  end
  with_codelldb(
    function()
      dap().run({
        name = "Attach",
        type = "codelldb",
        request = "attach",
        pid = require("dap.utils").pick_process,
        sourceLanguages = { vim.bo.filetype == "rust" and "rust" or "cpp" },
        initCommands = LLDB_SETUP,
      })
    end
  )
end

--- codelldb's default expressions can't call functions; "/nat" goes to the real C++ parser
local function expression(text) return vim.bo.filetype ~= "rust" and text:find("[%w_]%s*%(") and "/nat " .. text or text end

--- The variable under the cursor with what it belongs to (mesh.vertices), or the selection
local function current_expression()
  if vim.fn.mode():find("^[vV\22]") then
    local text = table.concat(vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = vim.fn.mode() }), " ")
    vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
    return vim.trim(text)
  end
  local iskeyword = vim.bo.iskeyword
  vim.opt_local.iskeyword:remove("-") -- options.lua adds it, which would cut a->b apart
  local text = vim.fn.expand("<cexpr>")
  vim.bo.iskeyword = iskeyword
  return text
end

local function ask(prompt, default, fn)
  vim.ui.input({ prompt = prompt, default = default }, function(text)
    if text and text ~= "" then
      fn(text)
    end
  end)
end

local function show_value(text, enter)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "dap-view-hover" then
      vim.api.nvim_win_close(win, true) -- it would just get the focus, still showing the old value
    end
  end
  require("dap-view").hover(text, enter)
end

local function evaluate()
  local selected = vim.fn.mode() ~= "n"
  local text = current_expression()
  if selected then
    return show_value(expression(text), true)
  end
  ask("Evaluate: ", text, function(input) show_value(expression(input), true) end)
end

--- K while debugging: the value under the cursor, or the documentation if it has none
local function hover_value()
  local session, text = dap().session(), current_expression()
  local frame = session and session.current_frame
  if not frame or text == "" then
    return vim.lsp.buf.hover()
  end
  session:request("evaluate", { expression = text, frameId = frame.id, context = "hover" }, function(err)
    if err then
      vim.lsp.buf.hover()
    else
      require("dap-view").hover(text, false)
    end
  end)
end

local saved_k = {} -- buffer -> the K mapping it had

local function take_k(buf)
  if vim.bo[buf].buftype ~= "" then
    return
  end
  local map = vim.api.nvim_buf_call(buf, function() return vim.fn.maparg("K", "n", false, true) end)
  if map.callback ~= hover_value then
    saved_k[buf] = map
    vim.keymap.set("n", "K", hover_value, { buffer = buf, nowait = true, desc = "Debug: Show value under cursor" })
  end
end

local function return_k()
  for buf, map in pairs(saved_k) do
    if vim.api.nvim_buf_is_valid(buf) then
      vim.keymap.del("n", "K", { buffer = buf })
      if map.buffer == 1 then
        vim.api.nvim_buf_call(buf, function() vim.fn.mapset("n", false, map) end)
      end
    end
  end
  saved_k = {}
end

local function config()
  dap().adapters.codelldb = {
    type = "executable",
    command = CODELLDB,
    -- Code without source (libc after abort()) would open as assembly instead of your own frame
    args = { "--settings", vim.json.encode({ showDisassembly = "never" }) },
  }

  dap().adapters.coreclr = {
    type = "executable",
    command = vim.fn.stdpath("data") .. "/mason/bin/netcoredbg",
    args = { "--interpreter=vscode" },
  }
  dap().configurations.cs = {
    {
      type = "coreclr",
      name = "Launch (netcoredbg)",
      request = "launch",
      program = function()
        local root = vim.fs.root(0, function(name) return name:find("%.csproj$") ~= nil end) or vim.fn.getcwd()
        -- Only programs have a runtimeconfig next to their dll
        local found = vim.fn.glob(root .. "/bin/Debug/**/*.runtimeconfig.json", true, true)[1]
        return found and found:gsub("%.runtimeconfig%.json$", ".dll") or vim.fn.input("Path to dll: ", root .. "/bin/Debug/", "file")
      end,
    },
    { type = "coreclr", name = "Attach (netcoredbg)", request = "attach", processId = require("dap.utils").pick_process },
  }

  -- One panel along the bottom: the program's terminal, and tabs you can click
  require("dap-view").setup({
    auto_toggle = "keep_terminal", -- closes at the end, but leaves the program's output
    winbar = {
      sections = { "scopes", "threads", "watches", "breakpoints", "exceptions", "repl" },
      default_section = "scopes",
      base_sections = {
        scopes = { label = "Variables" },
        threads = { label = "Call stack" },
        watches = { label = "Watch" },
        exceptions = { label = "Stop on" },
        repl = { label = "Console" },
      },
    },
    windows = { size = 0.3, terminal = { size = 0.4 } },
    virtual_text = {
      enabled = true,
      position = "eol",
      format = function(variable)
        local value = variable.value:gsub("%s+", " ")
        return " " .. (#value > 60 and value:sub(1, 60) .. "…" or value)
      end,
    },
  })

  dap().listeners.before.event_exited.terminal = show_exit_code

  local group = vim.api.nvim_create_augroup("debugging", {})
  dap().listeners.on_session.keys = function(_, session)
    vim.api.nvim_clear_autocmds({ group = group })
    if not session then
      return return_k()
    end
    if session.config.type == "codelldb" then
      wrap_terminal(session)
    end
    take_k(0)
    vim.api.nvim_create_autocmd({ "BufEnter", "LspAttach" }, {
      group = group,
      callback = vim.schedule_wrap(function(ev)
        if dap().session() and vim.api.nvim_buf_is_valid(ev.buf) then
          take_k(ev.buf)
        end
      end),
    })
    -- Type right away when moving to the program's terminal
    vim.api.nvim_create_autocmd("WinEnter", {
      group = group,
      callback = vim.schedule_wrap(function()
        if vim.api.nvim_get_current_buf() == terminal then
          vim.cmd.startinsert()
        end
      end),
    })
  end

  -- Breakpoint styling (plain Unicode so it renders without a Nerd Font glyph)
  vim.fn.sign_define("DapBreakpointRejected", { text = "○", texthl = "DiagnosticHint", linehl = "", numhl = "" })
  vim.fn.sign_define("DapBreakpoint", { text = "●", texthl = "DiagnosticError", linehl = "", numhl = "" })
  vim.fn.sign_define("DapBreakpointCondition", { text = "◆", texthl = "DiagnosticWarn", linehl = "", numhl = "" })
  vim.fn.sign_define("DapLogPoint", { text = "◇", texthl = "DiagnosticInfo", linehl = "", numhl = "" })
  vim.fn.sign_define("DapStopped", { text = "▶", texthl = "DiagnosticInfo", linehl = "DiffAdd", numhl = "" })
end

-- Building and running needs no plugin, so these don't load nvim-dap
local BUILD_KEYS = {
  { "<F7>", "build", "Build" },
  { "<C-F5>", "run", "Run without debugging" },
  { "<leader>mb", "build", "[M]ake: [B]uild (F7)" },
  { "<leader>mr", "run", "[M]ake: build and [R]un (Ctrl-F5)" },
  { "<leader>ma", "set_args", "[M]ake: program [A]rguments" },
  { "<leader>mt", "pick_target", "[M]ake: choose which program [T]o start" },
  { "<leader>mc", "pick_config", "[M]ake: [C]hoose Debug, Release or Sanitizers" },
  { "<leader>mg", "reconfigure", "[M]ake: run CMake again (finds new files) and build" },
  { "<leader>mx", "cancel", "[M]ake: cancel the build" },
}

local function toggle_breakpoint() dap().toggle_breakpoint() end
local function step_over() dap().step_over() end
local function step_into() dap().step_into() end
local function step_out() dap().step_out() end

return {
  "mfussenegger/nvim-dap",
  -- Pinned: later commits have a pkg.json that crashes lazy.nvim 11.17.5 at startup
  dependencies = { { "igorlfs/nvim-dap-view", tag = "v1.4.0" } },
  init = function()
    require("core.build.breakpoints").setup()
    for _, key in ipairs(BUILD_KEYS) do
      vim.keymap.set("n", key[1], function() build()[key[2]]() end, { desc = key[3] })
    end
  end,
  config = config,
  -- <leader>do stays the diagnostics toggle (core/keymaps.lua), so step-out is <leader>dO
  keys = {
    { "<F5>", start_or_continue, desc = "Debug: Build and start / Continue" },
    { "<S-F5>", stop, desc = "Debug: Stop (also a running build)" },
    { "<C-S-F5>", restart, desc = "Debug: Rebuild and restart" },
    { "<F6>", function() dap().pause() end, desc = "Debug: Pause the running program" },
    { "<F9>", toggle_breakpoint, desc = "Debug: Toggle breakpoint" },
    { "<F10>", step_over, desc = "Debug: Step Over" },
    { "<F11>", step_into, desc = "Debug: Step Into" },
    { "<F12>", step_out, desc = "Debug: Step Out" },
    { "<S-F11>", step_out, desc = "Debug: Step Out" },
    { "<leader>db", toggle_breakpoint, desc = "[D]ebug [B]reakpoint" },
    {
      "<leader>dB",
      function()
        ask("Stop only if (e.g. i == 5): ", nil, function(text) dap().set_breakpoint(expression(text)) end)
      end,
      desc = "[D]ebug conditional [B]reakpoint",
    },
    {
      "<leader>dp",
      function()
        ask("Print without stopping (e.g. i is {i}): ", nil, function(text) dap().set_breakpoint(nil, nil, text) end)
      end,
      desc = "[D]ebug [P]rint: log a message here without stopping",
    },
    { "<leader>dx", function() dap().clear_breakpoints() end, desc = "[D]ebug: remove all breakpoints" },
    { "<leader>dc", start_or_continue, desc = "[D]ebug [C]ontinue" },
    { "<leader>dC", function() dap().run_to_cursor() end, desc = "[D]ebug: run to [C]ursor" },
    { "<leader>dl", function() dap().run_last() end, desc = "[D]ebug run [L]ast" },
    { "<leader>dn", step_over, desc = "[D]ebug [N]ext (step over)" },
    { "<leader>di", step_into, desc = "[D]ebug Step [I]nto" },
    { "<leader>dO", step_out, desc = "[D]ebug Step [O]ut" },
    { "<leader>dk", function() dap().up() end, desc = "[D]ebug: go to the caller (up the stack)" },
    { "<leader>dj", function() dap().down() end, desc = "[D]ebug: go back down the stack" },
    { "<leader>de", evaluate, mode = { "n", "x" }, desc = "[D]ebug [E]valuate an expression" },
    {
      "<leader>dw",
      function() require("dap-view").add_expr(expression(current_expression())) end,
      mode = { "n", "x" },
      desc = "[D]ebug [W]atch the variable under the cursor",
    },
    { "<leader>dr", function() dap().repl.open() end, desc = "[D]ebug [R]EPL" },
    { "<leader>du", function() require("dap-view").toggle(true) end, desc = "[D]ebug [U]I" },
    { "<leader>da", attach, desc = "[D]ebug: [A]ttach to a running program" },
    { "<leader>dR", restart, desc = "[D]ebug: rebuild and [R]estart" },
    { "<leader>dq", stop, desc = "[D]ebug [Q]uit" },
  },
}
