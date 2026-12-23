-- Starting, stopping and looking around in the debugger. Keys are in plugins/dap.lua.
local M = {}

local dap = require("dap")
local build = require("core.build")

local CODELLDB = vim.fn.stdpath("data") .. "/mason/bin/codelldb"

-- lldb shows these as "{...}" on its own. Python, one line each (-o), -x: pattern of the type name
local LLDB_SETUP = {
  -- glm vectors, quaternions (x, y, z, w) and matrices (column by column)
  "type summary add -x '^glm::(vec|qua|mat)<.*[^]]$' -o \""
    .. "f = lambda v: '(' + ', '.join('%g' % float(m.GetValue()) for m in map(v.GetChildMemberWithName, 'xyzw') if m.IsValid()) + ')'; "
    .. "c = valobj.GetChildMemberWithName('value'); "
    .. "return ' '.join(f(c.GetChildAtIndex(i)) for i in range(c.GetNumChildren())) if c.IsValid() else f(valobj)\"",
  "type summary add -x '^std::array<.*>$' -o \"return 'size=%d' % valobj.GetChildAtIndex(0).GetNumChildren()\"",
  "type summary add -x '^std::expected<.*>$' -o \"ok = valobj.GetChildMemberWithName('_M_has_value').GetValueAsUnsigned(); "
    .. "v = valobj.GetChildMemberWithName('_M_val' if ok else '_M_unex'); "
    .. "return ('value ' if ok else 'error ') + (v.GetSummary() or v.GetValue() or '{...}')\"",
}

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
    dap.run({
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

function M.start()
  -- dap.configurations: languages that aren't built here (C#)
  if dap.session() or dap.configurations[vim.bo.filetype] then
    dap.continue()
  else
    build.build(launch)
  end
end

local function close_panel()
  require("dap-view").close(true)
end

function M.stop()
  if build.cancel() then
    vim.notify("Build cancelled")
  elseif dap.session() and dap.session().config.request == "attach" then
    dap.disconnect({ terminateDebuggee = false }, vim.schedule_wrap(close_panel))
  elseif dap.session() then
    dap.terminate({ on_done = vim.schedule_wrap(close_panel) })
  else
    build.close_run()
    close_panel() -- what is left of the last session: the program's output
  end
end

--- Without a thread nvim-dap asks which one, with an empty list: codelldb names none while
--- the program runs. It pauses all of them, whatever number it gets.
function M.pause()
  local session = dap.session()
  if session then
    dap.pause(next(session.threads) or 0)
  end
end

function M.restart()
  if dap.session() then
    dap.terminate({ on_done = vim.schedule_wrap(M.start) })
  else
    M.start()
  end
end

function M.attach()
  local ok, scope = pcall(vim.fn.readfile, "/proc/sys/kernel/yama/ptrace_scope")
  if ok and scope[1] ~= "0" then
    return vim.notify(
      "Linux only lets debuggers attach to programs they started. To allow it until the next reboot:\n"
        .. "sudo sysctl kernel.yama.ptrace_scope=0",
      vim.log.levels.WARN
    )
  end
  with_codelldb(function()
    dap.run({
      name = "Attach",
      type = "codelldb",
      request = "attach",
      pid = require("dap.utils").pick_process,
      sourceLanguages = { vim.bo.filetype == "rust" and "rust" or "cpp" },
      initCommands = LLDB_SETUP,
    })
  end)
end

--- codelldb's default expressions can't call functions; "/nat" goes to the real C++ parser
local function expression(text)
  return vim.bo.filetype ~= "rust" and text:find("[%w_]%s*%(") and "/nat " .. text or text
end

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

function M.evaluate()
  local selected = vim.fn.mode() ~= "n"
  local text = current_expression()
  if selected then
    return show_value(expression(text), true)
  end
  ask("Evaluate: ", text, function(input)
    show_value(expression(input), true)
  end)
end

function M.watch()
  require("dap-view").add_expr(expression(current_expression()))
end

--- Every key that changes breakpoints ends here, so they are saved even if nvim gets killed
local function set_breakpoint(...)
  dap.set_breakpoint(...)
  require("core.build.breakpoints").save()
end

function M.toggle_breakpoint()
  dap.toggle_breakpoint()
  require("core.build.breakpoints").save()
end

function M.clear_breakpoints()
  dap.clear_breakpoints()
  require("core.build.breakpoints").save()
end

function M.conditional_breakpoint()
  ask("Stop only if (e.g. i == 5): ", nil, function(text)
    set_breakpoint(expression(text))
  end)
end

function M.log_point()
  ask("Print without stopping (e.g. i is {i}): ", nil, function(text)
    set_breakpoint(nil, nil, text)
  end)
end

--- K while debugging: the value under the cursor, or the documentation if it has none
local function hover_value()
  local session, text = dap.session(), current_expression()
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
  local map = vim.api.nvim_buf_call(buf, function()
    return vim.fn.maparg("K", "n", false, true)
  end)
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
        vim.api.nvim_buf_call(buf, function()
          vim.fn.mapset("n", false, map)
        end)
      end
    end
  end
  saved_k = {}
end

--- Runs once, when nvim-dap loads
function M.setup()
  dap.adapters.codelldb = {
    type = "executable",
    command = CODELLDB,
    -- Code without source (libc after abort()) would open as assembly instead of your own frame
    args = { "--settings", vim.json.encode({ showDisassembly = "never" }) },
  }

  dap.adapters.coreclr = {
    type = "executable",
    command = vim.fn.stdpath("data") .. "/mason/bin/netcoredbg",
    args = { "--interpreter=vscode" },
  }
  dap.configurations.cs = {
    {
      type = "coreclr",
      name = "Launch (netcoredbg)",
      request = "launch",
      program = function()
        local root = vim.fs.root(0, function(name)
          return name:find("%.csproj$") ~= nil
        end) or vim.fn.getcwd()
        -- Only programs have a runtimeconfig next to their dll
        local found = vim.fn.glob(root .. "/bin/Debug/**/*.runtimeconfig.json", true, true)[1]
        return found and found:gsub("%.runtimeconfig%.json$", ".dll")
          or vim.fn.input("Path to dll: ", root .. "/bin/Debug/", "file")
      end,
    },
    {
      type = "coreclr",
      name = "Attach (netcoredbg)",
      request = "attach",
      processId = require("dap.utils").pick_process,
    },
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

  dap.listeners.before.event_exited.terminal = show_exit_code
  -- Statics and globals are hundreds of VK_… constants, fetched again on every step.
  -- K, evaluate and watch still find them by name.
  dap.listeners.before.scopes.only_locals = function(session, _, response)
    if response and session.config.type == "codelldb" then
      response.scopes = vim.tbl_filter(function(scope)
        return scope.name == "Local"
      end, response.scopes)
    end
  end

  local group = vim.api.nvim_create_augroup("debugging", {})
  dap.listeners.on_session.keys = function(_, session)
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
        if dap.session() and vim.api.nvim_buf_is_valid(ev.buf) then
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

return M
