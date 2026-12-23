-- Builds and runs the project the current file belongs to, without typing paths.
-- How each kind of project is built is in core/build/backends.lua. What you pick
-- once (program, arguments, build type) is remembered per project.
local M = {}

local backends = require("core.build.backends")
local STATE_FILE = vim.fs.joinpath(vim.fn.stdpath("state"), "build.json")
local LIST_TITLE = "Build errors"
local CONFIG_LABELS = {
  Debug = "Debug: for the debugger, slow",
  Release = "Release: fast, can't be debugged",
  RelWithDebInfo = "RelWithDebInfo: fast, and the debugger mostly works",
  Sanitize = "Sanitize: Debug that stops at memory errors and undefined behaviour",
}

local state -- project root -> { config, target, args, preset_dirs }
local job -- the running build
local last_project
local run_win -- shows the program started with Ctrl-F5

local function notify(msg, level)
  vim.notify(msg, vim.log.levels[level or "INFO"], { title = "Build" })
end

local function settings(root)
  if not state then
    local ok, saved = pcall(function()
      return vim.json.decode(vim.fn.readblob(STATE_FILE))
    end)
    state = ok and saved or {}
  end
  state[root] = state[root] or {}
  return state[root]
end

local function save_settings()
  vim.fn.writefile({ vim.json.encode(state) }, STATE_FILE)
end

--- { kind, root, file, ft } of the current file. In the file tree, a terminal and
--- files outside of any project: what was built last, else the working directory.
function M.project()
  local file = vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) or ""
  return backends.detect(file, vim.bo.filetype) or last_project or backends.detect(vim.fn.getcwd() .. "/.", "")
end

function M.root()
  return (M.project() or {}).root
end

-- Builds are coroutines, so they read top to bottom without blocking nvim ------

local function finish()
  if job then
    job.progress:cancel()
    vim.api.nvim_del_autocmd(job.autocmd)
    job = nil
  end
end

local function resume(co, ...)
  local ok, err = coroutine.resume(co, ...)
  if not ok then
    finish()
    notify(debug.traceback(co, err), "ERROR")
  end
end

--- vim.ui.select that returns the choice
local function ask(items, prompt, labels)
  local co, this = coroutine.running(), job
  local function format_item(item)
    return labels and labels[item] or item
  end
  vim.ui.select(items, { prompt = prompt, format_item = format_item }, function(choice)
    vim.schedule(function()
      if job == this then
        resume(co, choice)
      end
    end)
  end)
  return coroutine.yield()
end

--- Run a command, return its exit code and output lines
local function sh(cmd, cwd)
  local this, output = job, { "", "" }
  local function reader(i)
    return function(_, data)
      output[i] = output[i] .. (data or "")
      local message, percentage = backends.progress((data or ""):match("([^\n]+)\n?$") or "")
      if message then
        vim.schedule(function()
          this.progress:report({ message = message, percentage = percentage })
        end)
      end
    end
  end
  -- detach: its own process group, so cancelling reaches the compilers too
  local opts = { cwd = cwd, stdout = reader(1), stderr = reader(2), detach = true }
  local ok, proc = pcall(vim.system, cmd, opts, function(result)
    vim.schedule(function()
      if job == this then
        this.pid = nil
        local text = (output[1] .. output[2]):gsub("\27%[[%d;]*[mK]", "")
        resume(this.co, result.code, vim.split(text, "\n", { trimempty = true }))
      end
    end)
  end)
  if not ok then
    return 127, { "Cannot run " .. cmd[1] .. ", is it installed?" }
  end
  this.pid = proc.pid
  return coroutine.yield()
end

--- Quickfix list from compiler output, with the cursor on the first error
local function show_errors(lines, dir)
  table.insert(lines, 1, ("Entering directory '%s'"):format(dir))
  local seen, items, first, errors = {}, {}, nil, 0
  for _, item in ipairs(vim.fn.getqflist({ lines = lines, efm = backends.errorformat }).items) do
    -- A broken header is reported once per file that includes it
    local key = item.bufnr .. ":" .. item.lnum .. ":" .. item.text
    if item.lnum > 0 and not seen[key] then
      seen[key] = true
      table.insert(items, item)
      if item.type:lower() == "e" then
        errors, first = errors + 1, first or #items
      end
    end
  end
  if not first then -- nothing recognisable: show everything
    items = vim.tbl_map(function(line)
      return { text = line }
    end, lines)
  end
  vim.fn.setqflist({}, " ", { title = LIST_TITLE, items = items })

  local win = vim.api.nvim_get_current_win()
  local can_jump = first and vim.api.nvim_get_mode().mode == "n" and vim.bo.buftype == ""
  vim.cmd("botright copen " .. math.min(#items + 1, 10))
  vim.bo.buflisted = false -- or it shows up as a tab in the bufferline
  vim.api.nvim_set_current_win(win)
  if can_jump then
    vim.cmd("silent cc " .. first)
  end
  notify(errors > 0 and ("Build failed, errors: %d"):format(errors) or "Build failed", "ERROR")
end

local function progress(title)
  local ok, handle = pcall(require, "fidget.progress.handle")
  if ok then
    return handle.create({ title = title, lsp_client = { name = "Build" } })
  end
  return setmetatable({}, {
    __index = function()
      return function() end
    end,
  })
end

local function save_files(root)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].modified and vim.bo[buf].buftype == "" and vim.fs.relpath(root, vim.api.nvim_buf_get_name(buf)) then
      vim.api.nvim_buf_call(buf, function()
        vim.cmd("silent update")
      end)
    end
  end
end

--- Stop the running build. Returns false when there is none.
function M.cancel()
  if not job then
    return false
  end
  if job.pid then
    pcall(vim.uv.kill, -job.pid, "sigterm")
  end
  finish()
  return true
end

--- Save and build, then on_done({ name, path, args, cwd, lang, env }).
--- Without on_done everything gets built and nothing is started.
function M.build(on_done, reconfigure)
  local project = M.project()
  if not project then
    return notify("No CMake, Cargo or Make project here, and not a C, C++ or Rust file", "WARN")
  end
  last_project = project
  save_files(project.root)
  local s = settings(project.root)
  local config = backends.config(project, s)
  if job and job.root == project.root and job.config == config and not job.stale then
    job.on_done = on_done or job.on_done
    return notify("Still building")
  end
  M.cancel() -- it builds something that has changed since

  local started = vim.uv.hrtime()
  local this = { root = project.root, config = config, on_done = on_done }
  this.progress =
    progress(("%s (%s)"):format(vim.fs.basename(project.kind == "single" and project.file or project.root), config))
  this.autocmd = vim.api.nvim_create_autocmd("BufWritePost", {
    callback = function(ev)
      this.stale = this.stale or vim.fs.relpath(this.root, ev.match) ~= nil
    end,
  })
  this.co = coroutine.create(function()
    local ctx = { config = config, settings = s, reconfigure = reconfigure, need_program = on_done ~= nil }
    ctx.sh, ctx.ask, ctx.notify, ctx.save = sh, ask, notify, save_settings
    local program, lines, dir = backends[project.kind](project, ctx)
    if lines then
      finish()
      return show_errors(lines, dir)
    end
    this.progress:report({ message = ("done in %.1f s"):format((vim.uv.hrtime() - started) / 1e9) })
    this.progress:finish()
    finish()
    if vim.fn.getqflist({ title = 0 }).title == LIST_TITLE then
      vim.cmd.cclose()
    end
    if this.on_done and not ctx.need_program then
      return M.build(this.on_done) -- F5 was pressed during a plain build
    end
    if program and this.on_done then
      local args = s.args and require("dap.utils").splitstr(s.args) or {}
      this.on_done(vim.tbl_extend("keep", program, { args = args, cwd = project.root }))
    end
  end)
  job = this
  resume(this.co)
end

function M.reconfigure()
  M.build(nil, true)
end

--- Build, then run in a terminal along the bottom
function M.run()
  M.build(function(program)
    local previous = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe" -- closing or reusing the window ends the program
    if run_win and vim.api.nvim_win_is_valid(run_win) then
      vim.api.nvim_win_set_buf(run_win, buf)
      vim.api.nvim_set_current_win(run_win)
    else
      run_win = vim.api.nvim_open_win(buf, true, { split = "below", win = -1, height = 12 })
    end
    vim.wo[run_win].number, vim.wo[run_win].signcolumn = false, "no"
    vim.fn.jobstart({ program.path, unpack(program.args) }, {
      term = true,
      cwd = program.cwd,
      env = program.env,
      on_exit = function(_, code)
        if vim.api.nvim_get_current_buf() == buf then
          vim.cmd.stopinsert() -- typing into a finished terminal would close it
        end
        if code > 128 then
          notify(("%s crashed (exit code %d). F5 shows where."):format(program.name, code), "WARN")
        end
      end,
    })
    vim.keymap.set("n", "q", function()
      vim.api.nvim_win_close(0, true)
      pcall(vim.api.nvim_set_current_win, previous)
    end, { buffer = buf, desc = "Close the program" })
    vim.cmd.startinsert()
  end)
end

--- Close the terminal of M.run(), which also ends the program
function M.close_run()
  if run_win and vim.api.nvim_win_is_valid(run_win) then
    vim.api.nvim_win_close(run_win, true)
  end
end

local function change(name, fn)
  local project = M.project()
  if not project then
    return notify("No project here", "WARN")
  end
  local s = settings(project.root)
  resume(coroutine.create(function()
    local value = fn(project, s)
    if value then
      s[name] = value
      save_settings()
    end
  end))
end

function M.set_args()
  change("args", function(_, s)
    local co = coroutine.running()
    vim.ui.input({ prompt = "Program arguments: ", default = s.args }, function(args)
      vim.schedule_wrap(resume)(co, args)
    end)
    return coroutine.yield()
  end)
end

function M.pick_config()
  change("config", function(project, s)
    return ask(backends.configs(project), "Build type (now " .. backends.config(project, s) .. ")", CONFIG_LABELS)
  end)
end

function M.pick_target()
  change("target", function(_, s)
    s.target = nil
    M.build(function(program)
      notify("F5 and Ctrl-F5 now start " .. program.name)
    end)
  end)
end

vim.api.nvim_create_autocmd("VimLeavePre", { callback = M.cancel })

return M
