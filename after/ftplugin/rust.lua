-- options.lua adds "-" to 'iskeyword' globally, which in Rust glues
-- `x-1`, `a->b` and `n-len` into one word: w/*/ciw jump too far and the
-- buffer completion source offers junk like "n-len".
vim.opt_local.iskeyword:remove("-")

-- Rust Style Guide: comment lines stop at 80 columns. ftplugin/rust.vim sets
-- 100, the code limit, but its 'formatoptions' only auto-wrap comments while
-- typing (code wrapping is left to rustfmt), so match rustfmt's comment_width
-- instead. Otherwise comments typed past 80 get re-wrapped on save.
vim.opt_local.textwidth = 80

-- cargo check / clippy only reads files from disk, so most errors only show up
-- after a save. Save on our own once editing pauses (leaving insert mode, or a
-- normal-mode change like dd), without format-on-save so code doesn't jump
-- around under the cursor. A manual :w / Ctrl+S still formats.
local buf = vim.api.nvim_get_current_buf()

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
    if vim.api.nvim_get_mode().mode:match("^[iR]") then
      return
    end
    vim.api.nvim_buf_call(buf, function()
      local prev = vim.b.disable_autoformat
      vim.b.disable_autoformat = true
      vim.cmd("silent lockmarks update")
      vim.b.disable_autoformat = prev
    end)
  end, 500)
end

vim.api.nvim_create_autocmd({ "InsertLeave", "TextChanged" }, {
  group = vim.api.nvim_create_augroup("rust-autosave-" .. buf, { clear = true }),
  buffer = buf,
  callback = autosave,
})
