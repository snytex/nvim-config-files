-- rust-analyzer's cargo check / clippy diagnostics (source "rustc"/"clippy")
-- come from running cargo on the files on disk, so they only refresh on save.
-- Until then rust-analyzer keeps republishing them at their old line numbers:
-- delete an erroring line and the error stays, now on whatever moved up into
-- that line. This pins each one to its text with an extmark, so it follows
-- lines added/removed above it and vanishes once its lines are deleted (undo
-- brings it back). Saving still fetches fresh results as before.
local M = {}

local ns = vim.api.nvim_create_namespace("rust-check-diagnostics")
local anchors = {} -- bufnr -> { [key] = { id = extmark id, tail = rows } }
local latest = {} -- bufnr -> { result, ctx } of the last publish

local function key_of(d)
  local s, e = d.range.start, d.range["end"]
  return table.concat({ d.source or "", tostring(d.code), d.message, s.line, s.character, e.line, e.character }, "\0")
end

local function anchor(bufnr, d)
  local last_line = vim.api.nvim_buf_line_count(bufnr) - 1
  local row = math.min(d.range.start.line, last_line)
  local end_row = d.range["end"].line
  -- A range ending at column 0 doesn't really cover that last line
  if d.range["end"].character == 0 and end_row > row then
    end_row = end_row - 1
  end
  end_row = math.min(end_row, last_line)
  local end_line = vim.api.nvim_buf_get_lines(bufnr, end_row, end_row + 1, false)[1] or ""
  -- Whole lines, so the mark only goes invalid when the lines themselves go
  local id = vim.api.nvim_buf_set_extmark(bufnr, ns, row, 0, {
    end_row = end_row,
    end_col = #end_line,
    invalidate = true,
  })
  return { id = id, tail = d.range["end"].line - end_row }
end

local function remap(bufnr, diagnostics)
  local marks = anchors[bufnr]
  -- Fresh check results are in the coordinates of the file on disk, which
  -- only match the buffer while it's unmodified
  local modified = vim.bo[bufnr].modified
  local seen, out = {}, {}
  for _, d in ipairs(diagnostics) do
    if d.source == "rust-analyzer" then
      -- Native diagnostics are recomputed from the live buffer already
      table.insert(out, d)
    else
      local key = key_of(d)
      seen[key] = true
      if not marks[key] and not modified then
        marks[key] = anchor(bufnr, d)
      end
      local mark = marks[key]
      if not mark then
        table.insert(out, d)
      else
        local pos = vim.api.nvim_buf_get_extmark_by_id(bufnr, ns, mark.id, { details = true })
        if pos[1] and not pos[3].invalid then
          local moved = vim.deepcopy(d)
          moved.range.start.line = pos[1]
          moved.range["end"].line = pos[3].end_row + mark.tail
          -- A mark on an empty line covers nothing: typing there carries its
          -- start along but leaves the end behind, and vim.diagnostic errors
          -- on an end before the start
          local s, e = moved.range.start, moved.range["end"]
          if e.line < s.line or (e.line == s.line and e.character < s.character) then
            moved.range["end"] = { line = s.line, character = s.character }
          end
          table.insert(out, moved)
        end
      end
    end
  end
  -- Forget diagnostics rust-analyzer no longer reports
  for key, mark in pairs(marks) do
    if not seen[key] then
      vim.api.nvim_buf_del_extmark(bufnr, ns, mark.id)
      marks[key] = nil
    end
  end
  return out
end

local function publish(bufnr)
  local last = latest[bufnr]
  local result = vim.tbl_extend("force", last.result, {
    diagnostics = remap(bufnr, last.result.diagnostics),
  })
  vim.lsp.handlers["textDocument/publishDiagnostics"](nil, result, last.ctx)
end

local function track(bufnr)
  anchors[bufnr] = {}
  local group = vim.api.nvim_create_augroup("rust-check-diagnostics-" .. bufnr, { clear = true })
  -- rust-analyzer usually republishes after an edit anyway, but not always
  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    group = group,
    buffer = bufnr,
    callback = function()
      -- Nothing from cargo to keep in place, the usual case while typing
      if next(anchors[bufnr]) then
        publish(bufnr)
      end
    end,
  })
  vim.api.nvim_create_autocmd({ "BufUnload", "BufWipeout" }, {
    group = group,
    buffer = bufnr,
    callback = function()
      anchors[bufnr], latest[bufnr] = nil, nil
      vim.api.nvim_del_augroup_by_id(group)
    end,
  })
end

-- textDocument/publishDiagnostics handler for rust_analyzer
function M.handler(err, result, ctx)
  local bufnr = vim.fn.bufnr(vim.uri_to_fname(result.uri))
  -- Files that aren't open have nothing to drift against
  if err or bufnr == -1 or not vim.api.nvim_buf_is_loaded(bufnr) then
    return vim.lsp.handlers["textDocument/publishDiagnostics"](err, result, ctx)
  end
  if not anchors[bufnr] then
    track(bufnr)
  end
  latest[bufnr] = { result = result, ctx = ctx }
  publish(bufnr)
end

return M
