-- A terminal along the bottom that one key shows and hides (the shell keeps
-- running while hidden), and lazygit in a floating window.
local M = {}

local buf, win

local function is_open()
  return win ~= nil and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf
end

function M.toggle()
  if is_open() then
    -- The last window can't be closed; leave the shell on screen then
    if #vim.api.nvim_tabpage_list_wins(0) > 1 then
      vim.api.nvim_win_close(win, true)
    end
    return
  end
  local exists = buf ~= nil and vim.api.nvim_buf_is_valid(buf)
  if not exists then
    buf = vim.api.nvim_create_buf(false, true)
  end
  win = vim.api.nvim_open_win(buf, true, { split = "below", win = -1, height = math.floor(vim.o.lines * 0.3) })
  if not exists then
    vim.fn.jobstart(vim.o.shell, {
      term = true,
      on_exit = function()
        if vim.api.nvim_buf_is_valid(buf) then
          vim.api.nvim_buf_delete(buf, { force = true })
        end
      end,
    })
  end
  vim.wo[win].number = false
  vim.wo[win].signcolumn = "no"
  vim.cmd.startinsert()
end

function M.lazygit()
  if vim.fn.executable("lazygit") == 0 then
    return vim.notify("lazygit is not installed", vim.log.levels.WARN)
  end
  local file_dir = vim.fn.expand("%:p:h")
  local root = vim.fs.root(vim.uv.fs_stat(file_dir) and file_dir or 0, ".git") or vim.fn.getcwd()
  local width, height = math.floor(vim.o.columns * 0.9), math.floor(vim.o.lines * 0.9)
  local git_buf = vim.api.nvim_create_buf(false, true)
  local git_win = vim.api.nvim_open_win(git_buf, true, {
    relative = "editor",
    width = width,
    height = height,
    col = math.floor((vim.o.columns - width) / 2),
    row = math.floor((vim.o.lines - height) / 2) - 1,
    style = "minimal",
    border = "rounded",
  })
  vim.fn.jobstart({ "lazygit" }, {
    term = true,
    cwd = root,
    on_exit = function()
      if vim.api.nvim_win_is_valid(git_win) then
        vim.api.nvim_win_close(git_win, true)
      end
      if vim.api.nvim_buf_is_valid(git_buf) then
        vim.api.nvim_buf_delete(git_buf, { force = true })
      end
      vim.cmd.checktime() -- pick up files git changed, e.g. after a checkout
    end,
  })
  vim.cmd.startinsert()
end

return M
