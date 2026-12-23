-- cargo check / clippy only reads files from disk, so most errors only show up
-- after a save. Save on our own once editing pauses (leaving insert mode, or a
-- normal-mode change like dd), without format-on-save so code doesn't jump
-- around under the cursor. A manual :w / Ctrl+S still formats.
local buf = vim.api.nvim_get_current_buf()

-- What the file looked like when nvim last read or wrote it. If another program
-- changed it since, saving would stop and ask whether to overwrite that, in the
-- middle of typing. So don't save then and leave the question to a manual :w.
local function on_disk()
  local stat = vim.uv.fs_stat(vim.api.nvim_buf_get_name(buf))
  return stat and ("%d.%d %d"):format(stat.mtime.sec, stat.mtime.nsec, stat.size) or ""
end
local known = on_disk()

local function autosave()
  local tick = vim.b[buf].changedtick
  vim.defer_fn(function()
    -- Edited again since: a later event schedules its own save
    if not vim.api.nvim_buf_is_valid(buf) or vim.b[buf].changedtick ~= tick then
      return
    end
    local bo = vim.bo[buf]
    if not bo.modified or bo.readonly or bo.buftype ~= "" or vim.api.nvim_buf_get_name(buf) == "" then
      return
    end
    -- Back in insert mode: InsertLeave will save
    if vim.api.nvim_get_mode().mode:match("^[iR]") or on_disk() ~= known then
      return
    end
    vim.api.nvim_buf_call(buf, function()
      local prev = vim.b.disable_autoformat
      vim.b.disable_autoformat = true
      -- A failed save must not leave formatting switched off
      local ok, err = pcall(vim.cmd, "silent lockmarks update")
      vim.b.disable_autoformat = prev
      if not ok then
        vim.api.nvim_echo({ { "Autosave failed: " .. err:gsub("^.*Vim%([^)]*%):", ""), "WarningMsg" } }, true, {})
      end
    end)
  end, 500)
end

-- Cleared per buffer, so loading this again (:e, a new filetype) doesn't add up
local group = vim.api.nvim_create_augroup("rust-autosave-" .. buf, { clear = true })
vim.api.nvim_create_autocmd({ "InsertLeave", "TextChanged" }, { group = group, buffer = buf, callback = autosave })
vim.api.nvim_create_autocmd("BufWritePost", {
  group = group,
  buffer = buf,
  callback = function()
    known = on_disk()
  end,
})
