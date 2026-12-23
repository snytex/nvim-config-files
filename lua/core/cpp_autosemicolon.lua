-- Auto-append `;` after the closing brace of C/C++ type definitions.
--
-- When nvim-autopairs completes a brace pair for a class/struct/union/enum
-- (e.g. typing `class Application {` produces `class Application {}`), this
-- turns it into `class Application {};` automatically, so you never have to
-- reach over and add the trailing semicolon yourself. If you then delete the
-- brace pair again, the semicolon we added is removed with it.
--
-- It is treesitter-driven, so it only fires for the constructs that actually
-- require a semicolon. Function bodies, control-flow blocks, brace
-- initializers and lambdas are left alone. Namespaces are intentionally
-- excluded too: `namespace ns {}` does NOT take a trailing `;` in C++ (and
-- adding one trips `-Wextra-semi`/`-Wpedantic`).

local M = {}

local ns = vim.api.nvim_create_namespace("CppAutoSemicolon")

-- Ids of the extmarks on the `;` we inserted, per buffer, so they can go again
-- when their braces are deleted (without touching semicolons you typed).
-- Asking the buffer for the namespace instead walks all of its extmarks on every
-- key, and semantic tokens and inlay hints put thousands of them there.
local inserted = {}

-- Treesitter node types whose `{ ... }` body must be terminated with `;`.
local NEEDS_SEMI = {
  class_specifier = true,
  struct_specifier = true,
  union_specifier = true,
  enum_specifier = true,
}

local function get_line(bufnr, row)
  return vim.api.nvim_buf_get_lines(bufnr, row, row + 1, false)[1] or ""
end

-- The character immediately before (row, col), looking onto the previous line
-- if we're at the start of a line.
local function char_before(bufnr, row, col)
  if col > 0 then
    return get_line(bufnr, row):sub(col, col)
  elseif row > 0 then
    return get_line(bufnr, row - 1):sub(-1)
  end
  return ""
end

-- Remove any semicolon we previously inserted whose closing `}` has since been
-- deleted, and stop tracking semicolons you've edited away yourself.
local function cleanup_orphaned_semis(bufnr)
  inserted[bufnr] = vim.tbl_filter(function(id)
    local row, col = unpack(vim.api.nvim_buf_get_extmark_by_id(bufnr, ns, id, {}))
    local ours = row and get_line(bufnr, row):sub(col + 1, col + 1) == ";"
    if ours and char_before(bufnr, row, col) == "}" then
      return true
    end
    vim.api.nvim_buf_del_extmark(bufnr, ns, id)
    if ours then
      vim.api.nvim_buf_set_text(bufnr, row, col, row, col + 1, {})
    end
    return false
  end, inserted[bufnr])
end

-- Cursor position if it is inside a freshly completed, empty brace pair `{|}`,
-- which is exactly the state autopairs leaves us in, and there is no `;` yet.
local function empty_braces_at_cursor()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0)) -- row: 1-indexed, col: 0-indexed byte
  local around = vim.api.nvim_get_current_line():sub(col, col + 2)
  if around:sub(1, 2) == "{}" and around:sub(3) ~= ";" then
    return row, col
  end
end

local function maybe_add_semicolon(bufnr)
  if not empty_braces_at_cursor() then
    return
  end
  local ok, parser = pcall(vim.treesitter.get_parser, bufnr)
  if not ok or not parser then
    return
  end

  -- Make sure the tree reflects the character we just typed, then ask what owns
  -- these braces. With a callback a huge header can't stall typing: it runs
  -- right away if parsing is quick (it nearly always is) and later if not.
  parser:parse(nil, function()
    local row, col
    if vim.api.nvim_get_current_buf() == bufnr then
      row, col = empty_braces_at_cursor()
    end
    if not row then
      return
    end
    local brace = vim.treesitter.get_node({ bufnr = bufnr, pos = { row - 1, col - 1 } })
    local owner = brace and brace:parent()
    if owner and NEEDS_SEMI[owner:type()] then
      -- Insert `;` right after the closing `}` without moving the cursor.
      vim.api.nvim_buf_set_text(bufnr, row - 1, col + 1, row - 1, col + 1, { ";" })
      local mark = vim.api.nvim_buf_set_extmark(bufnr, ns, row - 1, col + 1, { right_gravity = false })
      table.insert(inserted[bufnr], mark)
    end
  end)
end

function M.setup()
  local group = vim.api.nvim_create_augroup("CppAutoSemicolon", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = { "c", "cpp" },
    callback = function(args)
      inserted[args.buf] = inserted[args.buf] or {}
      -- Clear first to avoid duplicates on buffer reload.
      vim.api.nvim_clear_autocmds({ event = "TextChangedI", buffer = args.buf, group = group })
      vim.api.nvim_create_autocmd("TextChangedI", {
        group = group,
        buffer = args.buf,
        callback = function()
          cleanup_orphaned_semis(args.buf)
          maybe_add_semicolon(args.buf)
        end,
      })
    end,
  })
end

return M
