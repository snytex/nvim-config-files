-- Insert-mode signature help that stays put.
--
-- Neovim's built-in vim.lsp.buf.signature_help() closes on the next keypress,
-- jumps the cursor *into* the float when pressed a second time, and resets to
-- the server's guessed overload on every refresh. This version:
--
--   * stays open while you type arguments, following the cursor, and closes
--     once you leave the call (or leave insert mode),
--   * cycles overloads with <C-s> / <C-k> without ever focusing the float,
--   * remembers the overload you picked until you leave insert mode, so
--     refreshes (typing, `,`, nested calls and back) don't undo your choice.

local M = {}

local METHOD = "textDocument/signatureHelp"
local ns = vim.api.nvim_create_namespace("CoreSignature")

local win -- the float, if open
local sigs = {} -- { client, SignatureInformation }[] last shown
local idx = 1 -- index into sigs currently shown
local shown -- what the open float displays
local picked -- label of the overload chosen by cycling
local seq = 0 -- drops responses that arrive after a newer request

local function is_open()
  return win ~= nil and vim.api.nvim_win_is_valid(win)
end

local function close()
  if is_open() then
    vim.api.nvim_win_close(win, true)
  end
  win = nil
end

local function render(bufnr)
  local client, sig = sigs[idx][1], sigs[idx][2]

  -- Usually nothing changed but the cursor column. Drawing the float again
  -- costs ~10 ms a keystroke, moving it next to nothing.
  local content = table.concat({ sig.label, tostring(sig.activeParameter), idx, #sigs }, "\0")
  if is_open() and content == shown then
    local size = { vim.api.nvim_win_get_width(win), vim.api.nvim_win_get_height(win) }
    vim.api.nvim_win_set_config(win, vim.lsp.util.make_floating_popup_options(size[1], size[2], { focusable = false }))
    return
  end

  local triggers = vim.tbl_get(client.server_capabilities, "signatureHelpProvider", "triggerCharacters")
  local lines, hl = vim.lsp.util.convert_signature_help_to_markdown_lines(
    { signatures = { sig } },
    vim.bo[bufnr].filetype,
    triggers
  )
  if not lines then
    return
  end

  -- Same title as the built-in, drawn inside the window when there is no border.
  if #sigs > 1 then
    table.insert(lines, 1, string.format("# Signature Help: %s (%d/%d) (<C-s> to cycle)", client.name, idx, #sigs))
    if hl then
      hl[1] = hl[1] + 1
      hl[3] = hl[3] + 1
    end
  end

  close()
  local fbuf
  shown = content
  fbuf, win = vim.lsp.util.open_floating_preview(lines, "markdown", {
    focusable = false,
    focus = false,
    close_events = { "InsertLeave" },
  })
  if hl then
    vim.hl.range(fbuf, ns, "LspSignatureActiveParameter", { hl[1], hl[2] }, { hl[3], hl[4] })
  end
end

-- Ask the server for signatures at the cursor. With `explicit`, say so when
-- there are none; otherwise (auto open / refresh) just close quietly.
local function request(bufnr, explicit)
  seq = seq + 1
  local my_seq = seq
  vim.lsp.buf_request_all(bufnr, METHOD, function(client)
    return vim.lsp.util.make_position_params(0, client.offset_encoding)
  end, function(results)
    if my_seq ~= seq or vim.api.nvim_get_current_buf() ~= bufnr or vim.fn.mode():sub(1, 1) ~= "i" then
      return
    end

    local list, active = {}, 1
    for client_id, r in pairs(results) do
      local client = vim.lsp.get_client_by_id(client_id)
      local result = r.result
      if client and not r.err and result and result.signatures then
        for i, sig in ipairs(result.signatures) do
          sig.activeParameter = sig.activeParameter or result.activeParameter
          list[#list + 1] = { client, sig }
          if (result.activeSignature or 0) + 1 == i then
            active = #list
          end
        end
      end
    end

    if #list == 0 then
      close()
      if explicit then
        vim.notify("No signature help available", vim.log.levels.INFO)
      end
      return
    end

    sigs, idx = list, active
    for i, s in ipairs(list) do
      if s[2].label == picked then
        idx = i
        break
      end
    end
    render(bufnr)
  end)
end

-- <C-s>/<C-k>: open, or step to the next overload if already open.
local function cycle(bufnr)
  if is_open() and #sigs > 1 then
    idx = idx % #sigs + 1
    picked = sigs[idx][2].label
    render(bufnr)
  else
    request(bufnr, true)
  end
end

function M.attach(bufnr)
  for _, lhs in ipairs({ "<C-s>", "<C-k>" }) do
    vim.keymap.set("i", lhs, function()
      cycle(bufnr)
    end, { buffer = bufnr, desc = "LSP: Signature Help (next overload)" })
  end

  local group = vim.api.nvim_create_augroup("CoreSignature" .. bufnr, { clear = true })

  -- Auto open after `(` or `,`. Typing fires both events, so each does one job.
  vim.api.nvim_create_autocmd("TextChangedI", {
    group = group,
    buffer = bufnr,
    callback = function()
      local col = vim.api.nvim_win_get_cursor(0)[2]
      local char_before = vim.api.nvim_get_current_line():sub(col, col)
      if not is_open() and (char_before == "(" or char_before == ",") then
        request(bufnr, false)
      end
    end,
  })

  -- While open, follow the cursor.
  vim.api.nvim_create_autocmd("CursorMovedI", {
    group = group,
    buffer = bufnr,
    callback = function()
      if is_open() then
        request(bufnr, false)
      end
    end,
  })

  vim.api.nvim_create_autocmd("InsertLeave", {
    group = group,
    buffer = bufnr,
    callback = function()
      picked = nil
      close()
    end,
  })
end

return M
