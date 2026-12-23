-- Line up the arguments of C++ constructor initializers:
--
--   Foo::Foo(Foo&& o) noexcept :
--       instance_      (std::exchange(o.instance_, nullptr)),
--       debugMessenger_(std::exchange(o.debugMessenger_, nullptr)) {}
--
-- clang-format aligns declarations and assignments but has no option for this,
-- so it runs right after clang-format in conform's chain and only adds padding.
-- Running clang-format on its own (CLI, clangd) takes the padding out again.
--
-- It is treesitter-driven, so only real initializer lists are touched. Lists
-- packed onto one line are left alone, and so is any list that alignment would
-- push past the column limit.

local M = {}

-- Same as ColumnLimit in ~/.clang-format.
local COLUMN_LIMIT = 120

local ARGUMENTS = { argument_list = true, initializer_list = true }

-- Byte columns of one initializer: where it starts, where its name ends and
-- where its arguments start. Nil unless it can be padded, which needs the
-- initializer to open its line and its name and arguments to sit on that line.
local function field_columns(field, lines)
  for child in field:iter_children() do
    if ARGUMENTS[child:type()] then
      local row, start_col = field:start()
      local name_end_row, name_end = child:prev_sibling():end_()
      local args_row, args_col = child:start()
      local opens_line = not lines[row + 1]:sub(1, start_col):find("%S")
      if opens_line and name_end_row == row and args_row == row then
        return { row = row, start_col = start_col, name_end = name_end, args_col = args_col }
      end
      return nil
    end
  end
end

local function align_list(list, lines, out)
  local fields, width = {}, 0
  for field in list:iter_children() do
    if field:type() == "field_initializer" then
      local columns = field_columns(field, lines)
      if not columns then
        return
      end
      table.insert(fields, columns)
      width = math.max(width, columns.name_end - columns.start_col)
    end
  end

  for _, f in ipairs(fields) do
    local padded = f.start_col + width + #lines[f.row + 1] - f.args_col
    if padded > COLUMN_LIMIT then
      return
    end
  end

  for _, f in ipairs(fields) do
    local line = lines[f.row + 1]
    local padding = (" "):rep(width - (f.name_end - f.start_col))
    out[f.row + 1] = line:sub(1, f.name_end) .. padding .. line:sub(f.args_col + 1)
  end
end

--- Returns `lines` with every multi-line initializer list aligned.
---@param lines string[]
---@return string[]
function M.align(lines)
  local text = table.concat(lines, "\n")
  local ok, parser = pcall(vim.treesitter.get_string_parser, text, "cpp")
  if not ok then
    return lines
  end

  local out = vim.list_slice(lines)
  local query = vim.treesitter.query.parse("cpp", "(field_initializer_list) @list")
  for _, list in query:iter_captures(parser:parse()[1]:root(), text) do
    align_list(list, lines, out)
  end
  return out
end

--- Whether clang-format resolves to the global style from `dirname`. Projects
--- with their own .clang-format keep their style, unaligned.
---@param dirname string
---@return boolean
function M.uses_global_style(dirname)
  local found = vim.fs.find({ ".clang-format", "_clang-format" }, { upward = true, path = dirname })[1]
  return found == vim.fn.expand("~/.clang-format")
end

return M
