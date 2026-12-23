-- Keeps breakpoints when nvim closes: { [file] = { { line, condition, … }, … } }
local M = {}

local FILE = vim.fs.joinpath(vim.fn.stdpath("state"), "breakpoints.json")

local function read()
  local ok, saved = pcall(function()
    return vim.json.decode(vim.fn.readblob(FILE))
  end)
  return ok and saved or {}
end

--- Write down the breakpoints of the open files; those of other files stay saved
function M.save()
  local saved, current = read(), require("dap.breakpoints").get()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "" then
      saved[vim.api.nvim_buf_get_name(buf)] = current[buf]
    end
  end
  vim.fn.writefile({ vim.json.encode(saved) }, FILE)
end

local function restore(buf)
  for _, bp in ipairs(read()[vim.api.nvim_buf_get_name(buf)] or {}) do
    if bp.line <= vim.api.nvim_buf_line_count(buf) then
      local opts = { condition = bp.condition, log_message = bp.logMessage, hit_condition = bp.hitCondition }
      require("dap.breakpoints").set(opts, buf, bp.line)
    end
  end
end

--- Open the project's files that have breakpoints, so those count without visiting them
function M.load_files(root)
  for file in pairs(read()) do
    if vim.fs.relpath(root, file) and vim.uv.fs_stat(file) then
      vim.fn.bufload(vim.fn.bufadd(file))
    end
  end
end

--- Cheap enough for startup: nvim-dap only loads when an opened file has breakpoints
function M.setup()
  local group = vim.api.nvim_create_augroup("saved-breakpoints", {})
  vim.api.nvim_create_autocmd("BufReadPost", {
    group = group,
    callback = function(ev)
      if package.loaded["dap.breakpoints"] then
        restore(ev.buf)
      elseif read()[ev.match] then
        vim.defer_fn(function()
          if vim.api.nvim_buf_is_loaded(ev.buf) then
            restore(ev.buf)
          end
        end, 50)
      end
    end,
  })
  vim.api.nvim_create_autocmd({ "BufUnload", "VimLeavePre" }, {
    group = group,
    callback = function(ev)
      -- While exiting, VimLeavePre has saved already and then every buffer unloads
      if package.loaded["dap.breakpoints"] and (ev.event == "VimLeavePre" or vim.v.exiting == vim.NIL) then
        M.save()
      end
    end,
  })
end

return M
