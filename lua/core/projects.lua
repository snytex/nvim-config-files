-- Project picker (every folder in ~/Projects, most recently used first) and
-- finding the project a file belongs to.
local M = {}

local ROOT = vim.fn.expand("~/Projects")

-- Newest change to the folder or its git index, so projects you work on float up
local function last_used(dir)
  local newest = 0
  for _, path in ipairs({ dir, dir .. "/.git/index", dir .. "/build" }) do
    local stat = vim.uv.fs_stat(path)
    newest = math.max(newest, stat and stat.mtime.sec or 0)
  end
  return newest
end

function M.list()
  local projects = {}
  for name, type in vim.fs.dir(ROOT) do
    if type == "directory" and not vim.startswith(name, ".") then
      local path = vim.fs.joinpath(ROOT, name)
      table.insert(projects, { name = name, path = path, used = last_used(path) })
    end
  end
  table.sort(projects, function(a, b)
    return a.used > b.used
  end)
  return projects
end

--- Folder that "in project" searches cover: the working directory when the
--- current file is inside it, otherwise the project that file belongs to.
function M.root()
  local cwd = vim.fn.getcwd()
  local file = vim.api.nvim_buf_get_name(0)
  if vim.bo.buftype ~= "" or file == "" or (cwd ~= vim.env.HOME and vim.fs.relpath(cwd, file)) then
    return cwd
  end
  return vim.fs.root(0, { ".git", "CMakePresets.json", "CMakeLists.txt", "Cargo.toml", "Makefile" })
    or vim.fs.dirname(file)
end

function M.pick()
  vim.ui.select(M.list(), {
    prompt = "Projects",
    format_item = function(project)
      return project.name
    end,
  }, function(project)
    if project then
      vim.cmd.cd(vim.fn.fnameescape(project.path))
      require("telescope.builtin").find_files({ prompt_title = project.name })
    end
  end)
end

return M
