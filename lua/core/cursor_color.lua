-- Paint the cursor in the syntax color of the text under it.
--
-- Points 'guicursor' at a group whose bg is the foreground color at the cursor.
-- kitty applies the color to its own cursor (and its cursor_trail), so there's
-- no animation plugin involved.
local M = {}

local function hex(n)
  return n and string.format("#%06x", n) or nil
end

-- "@keyword.return.cpp" -> "@keyword.return" -> "@keyword", like Neovim's own
-- capture fallback, until one of them has a foreground.
local function fg_of(group)
  while group do
    local fg = hex(vim.api.nvim_get_hl(0, { name = group, link = false }).fg)
    if fg then
      return fg
    end
    group = group:match("^(.+)%.[^.]+$")
  end
end

local function color_at_cursor()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  row = row - 1

  -- LSP semantic tokens are drawn over treesitter, so they win here too
  local best, best_prio = nil, -1
  local marks = vim.api.nvim_buf_get_extmarks(0, -1, { row, col }, { row, col }, { details = true, overlap = true })
  for _, m in ipairs(marks) do
    local d = m[4]
    if d.hl_group and (d.priority or 0) > best_prio then
      local fg = fg_of(d.hl_group)
      if fg then
        best, best_prio = fg, d.priority or 0
      end
    end
  end
  if best then
    return best
  end

  if vim.b.ts_highlight then
    local captures = vim.treesitter.get_captures_at_pos(0, row, col)
    for i = #captures, 1, -1 do -- last capture is the most specific
      local fg = fg_of("@" .. captures[i].capture .. "." .. captures[i].lang)
      if fg then
        return fg
      end
    end
  end

  local syn = vim.fn.synIDtrans(vim.fn.synID(row + 1, col + 1, 1))
  return hex(tonumber(vim.fn.synIDattr(syn, "fg#"):sub(2), 16))
end

local SHAPES = "n-v-c-sm:block-%s,i-ci-ve:ver25-%s,r-cr-o:hor20-%s,t:block-blinkon500-blinkoff500-TermCursor"

-- One group per color, made on first use. Recoloring a single `Cursor` group
-- would be simpler, but any highlight change makes Neovim redraw every window.
local groups = {}

local function group_for(fg)
  if not groups[fg] then
    groups[fg] = "Cursor_" .. fg:sub(2)
    vim.api.nvim_set_hl(0, groups[fg], { bg = fg, fg = "#1e1e1e" })
  end
  return groups[fg]
end

local last

local function sync()
  local group = group_for(color_at_cursor() or fg_of("Normal") or "#d4d4d4")
  if group ~= last then
    last = group
    vim.o.guicursor = SHAPES:gsub("%%s", group)
  end
end

function M.setup()
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "ModeChanged", "BufEnter", "ColorScheme" }, {
    group = vim.api.nvim_create_augroup("syntax-cursor-color", { clear = true }),
    callback = function(ev)
      if ev.event == "ColorScheme" then -- cleared the groups
        groups, last = {}, nil
      end
      sync()
    end,
  })
end

return M
