-- Keeps lsp.log readable and small. Neovim logs everything a server prints at
-- ERROR and has no size limit: the log once reached 420 MB, and 15,000 of its
-- 21,000 lines were "document was modified", which only means that you kept
-- typing. Real failures still show up, just not hundreds of times.
local M = {}

local MAX_REPEATS = 3
local MAX_SIZE = 5 * 1024 * 1024

local function format(level, ...)
  if vim.log.levels[level] < vim.lsp.log.get_level() then
    return nil
  end
  local parts = {}
  for i = 1, select("#", ...) do
    local arg = select(i, ...)
    -- The LSP spec: clients should ignore this one
    if type(arg) == "table" and arg.code == vim.lsp.protocol.ErrorCodes.ContentModified then
      return nil
    end
    -- glsl_analyzer prints a debug line for every message it receives
    if type(arg) == "string" and vim.startswith(arg, "debug: ") and not arg:find("\n[^d\n]") then
      return nil
    end
    parts[i] = arg == nil and "nil" or vim.inspect(arg, { newline = " ", indent = "" })
  end
  local message = table.concat(parts, "\t")

  -- The same message apart from its times, line numbers and ids
  local key = level .. message:gsub("%d+", "")
  M.seen[key] = (M.seen[key] or 0) + 1
  if M.seen[key] > MAX_REPEATS then
    return nil
  end
  local note = M.seen[key] == MAX_REPEATS and "\t(not logging more of these)" or ""
  return ("[%s][%s] %s%s\n"):format(level, os.date("%F %H:%M:%S"), message, note)
end

function M.setup()
  M.seen = {}
  local file = vim.lsp.log.get_filename()
  local stat = vim.uv.fs_stat(file)
  if stat and stat.size > MAX_SIZE then
    vim.uv.fs_rename(file, file .. ".old")
  end
  vim.lsp.log.set_format_func(format)
end

return M
