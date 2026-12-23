-- Vulkan compile errors for GLSL shaders while you edit them, straight from
-- glslang (the compiler inside glslc). The buffer goes in through stdin, so it
-- doesn't have to be saved.
local M = {}

local ns = vim.api.nvim_create_namespace("glsl-check")
local DELAY = 200
local INCLUDE = '^%s*#%s*include%s*["<]([^">]+)'

local stages = {}
for stage in ("vert frag geom tesc tese comp mesh task rgen rint rahit rchit rmiss rcall"):gmatch("%S+") do
  stages[stage] = true
end

-- "sky.frag" and "sky.frag.glsl" are both fragment shaders
local function stage_of(path)
  local ext = path:gsub("%.glsl$", ""):match("%.(%w+)$")
  return stages[ext] and ext
end

-- A shared .glsl header has no stage, so it can only be checked as part of a
-- shader that includes it. Look for one next to it and up to two folders up.
local function find_includer(path)
  local name = vim.fs.basename(path)
  local dir = vim.fs.dirname(path)
  for _ = 1, 3 do
    for file, kind in vim.fs.dir(dir, { depth = 2 }) do
      if kind == "file" and stage_of(file) then
        for line in io.lines(vim.fs.joinpath(dir, file)) do
          local include = line:match(INCLUDE)
          if include and vim.fs.basename(include) == name then
            return vim.fs.joinpath(dir, file)
          end
        end
      end
    end
    if vim.uv.fs_stat(dir .. "/.git") then
      return nil
    end
    dir = vim.fs.dirname(dir)
  end
end

-- "ERROR: stdin:36:11: 'aUvX' : undeclared identifier", or a path instead of
-- "stdin" for problems inside an included file
local function parse(buf, main, output)
  local buf_path = vim.fs.normalize(vim.api.nvim_buf_get_name(buf))
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local diagnostics = {}
  for level, file, row, col, message in output:gmatch("(%u+): ([^\n]-):(%d+):(%d+): ([^\n]+)") do
    row, col = tonumber(row) - 1, tonumber(col) - 1
    message = vim.trim((message:gsub("^'' :%s*", ""):gsub("%s+", " ")))
    local path = file == "stdin" and main or vim.fs.normalize(vim.fs.abspath(file))
    if path ~= buf_path then
      -- Point at the #include that brought the broken file in
      message = ("%s:%d: %s"):format(vim.fs.basename(path), row + 1, message)
      row, col = nil, 0
      for i, line in ipairs(lines) do
        local include = line:match(INCLUDE)
        if include and (not row or vim.fs.basename(include) == vim.fs.basename(path)) then
          row = i - 1
        end
      end
    end
    if row then
      row = math.min(row, #lines - 1)
      -- glslang points at the "(" of a bad call, its name is what matters
      local name = message:match("^'([%w_]+)'")
      local start = name and lines[row + 1]:find("%f[%w_]" .. name .. "%f[^%w_]")
      col = start and start - 1 or col
      local word = lines[row + 1]:sub(col + 1):match("^[%w_]+")
      diagnostics[#diagnostics + 1] = {
        lnum = row,
        col = col,
        end_col = word and col + #word or nil,
        severity = level == "WARNING" and vim.diagnostic.severity.WARN or vim.diagnostic.severity.ERROR,
        source = "glslang",
        message = message,
      }
    end
  end
  return diagnostics
end

local jobs = {}

local function check(buf)
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
    return
  end
  local path = vim.fs.normalize(vim.api.nvim_buf_get_name(buf))
  local main = path
  local source
  if stage_of(path) then
    source = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
  else
    main = find_includer(path)
    if not main then
      return
    end
    source = assert(io.open(main)):read("*a")
  end

  if jobs[buf] then
    jobs[buf]:kill("sigterm")
  end
  local job
  job = vim.system({
    "glslangValidator",
    "--stdin",
    "-S",
    stage_of(main),
    "--target-env",
    "vulkan1.3",
    "--error-column",
    "-C", -- all errors, not just the first
    -- glslc allows #include without asking for it
    "-P#extension GL_GOOGLE_include_directive : enable",
    "-I" .. vim.fs.dirname(main),
  }, { stdin = source, text = true }, function(result)
    vim.schedule(function()
      if jobs[buf] == job and vim.api.nvim_buf_is_valid(buf) then
        jobs[buf] = nil
        vim.diagnostic.set(ns, buf, parse(buf, main, result.stderr .. result.stdout))
      end
    end)
  end)
  jobs[buf] = job
end

function M.setup()
  if vim.fn.executable("glslangValidator") == 0 then
    return
  end
  local timer = assert(vim.uv.new_timer())
  local group = vim.api.nvim_create_augroup("glsl-check", { clear = true })

  local function attach(buf)
    -- Headers are read from disk, so checking them while typing is no use
    local live = stage_of(vim.api.nvim_buf_get_name(buf))
    local events = live and { "BufEnter", "TextChanged", "TextChangedI" } or { "BufEnter", "BufWritePost" }
    vim.api.nvim_clear_autocmds({ group = group, buffer = buf })
    vim.api.nvim_create_autocmd(events, {
      group = group,
      buffer = buf,
      callback = function()
        timer:start(DELAY, 0, function()
          vim.schedule(function()
            check(buf)
          end)
        end)
      end,
    })
    check(buf)
  end

  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "glsl",
    callback = function(event)
      attach(event.buf)
    end,
  })
end

return M
