-- One style for every language, and the only place that says what it is.
--
-- `apply` turns these numbers into buffer options, so they hold while typing.
-- The formatters (plugins/autoformatting.lua) get their widths back out of
-- those same options, so saving can't disagree with typing.
--
-- A project's own style file (.clang-format, rustfmt.toml, stylua.toml, ruff,
-- prettier) comes first, then its .editorconfig, then this file.
--
-- ~/.clang-format and ~/.config/rustfmt/rustfmt.toml repeat the widths for
-- clangd, cargo fmt and the command line. Copies of both are in extras/.

local M = {}

M.width = 4 -- one indentation step
M.columns = 120 -- code lines
M.comment_columns = 80 -- comment lines, wrapped while typing

local function set(...)
  local t = {}
  for _, ft in ipairs({ ... }) do
    t[ft] = true
  end
  return t
end

-- Data and markup nest deeper than code and are written with 2 everywhere.
-- Names in them are hyphenated too (`font-size`, `runs-on`), so "-" counts as
-- part of a word here. In code it would glue `a->b` and `x-1` into one word.
local MARKUP_WIDTH = 2
local MARKUP = set(
  "css",
  "scss",
  "less",
  "html",
  "xml",
  "svg",
  "vue",
  "svelte",
  "json",
  "jsonc",
  "json5",
  "yaml",
  "toml",
  "markdown"
)

-- Not a choice: make needs a literal tab and gofmt always writes tabs.
local HARD_TABS = set("make", "go", "gomod", "gowork")

-- Text people write in: comment settings make no sense there.
local PROSE = set("", "text", "markdown", "gitcommit", "gitrebase", "help", "mail", "tex", "typst")

-- What nvim does with comments in code: wrap them at the comment width (c),
-- carry the leader over on <CR> (r) and o/O (o), except after a comment behind
-- code (/), format with gq (q), leave long lines alone (l), join cleanly (j).
-- Without r and o a new line after a comment starts empty.
local COMMENT_FLAGS = "croqlj/"

local function read(path)
  local file = io.open(path)
  local text = file and file:read("a") or ""
  if file then
    file:close()
  end
  return text
end

--- System LLVM first, so clang-format and clangd are the same version.
---@return string
function M.clang_format()
  local system = "/usr/bin/clang-format"
  return vim.uv.fs_stat(system) and system or "clang-format"
end

-- Each tool's own project file: its names, and how to get the indentation out.
-- `has` rejects a shared file (pyproject.toml) that doesn't mention the tool.
local TOOLS = {
  clang = {
    names = { ".clang-format", "_clang-format" },
    -- BasedOnStyle and inheritance make the file itself unreadable, so ask.
    indent = function(_, name)
      local cmd = { M.clang_format(), "--style=file", "--assume-filename=" .. name, "--dump-config" }
      local ok, job = pcall(vim.system, cmd, { text = true })
      local config = ok and "\n" .. (job:wait(2000).stdout or "") or ""
      local width = tonumber(config:match("\nIndentWidth:%s*(%d+)"))
      local tabs = config:match("\nUseTab:%s*(%w+)")
      return width, tabs ~= nil and tabs ~= "Never", tonumber(config:match("\nTabWidth:%s*(%d+)"))
    end,
  },
  rustfmt = {
    names = { "rustfmt.toml", ".rustfmt.toml" },
    indent = function(path)
      local config = "\n" .. read(path)
      return tonumber(config:match("\n%s*tab_spaces%s*=%s*(%d+)")) or 4, config:find("\n%s*hard_tabs%s*=%s*true") ~= nil
    end,
  },
  stylua = {
    names = { "stylua.toml", ".stylua.toml" },
    indent = function(path)
      local config = "\n" .. read(path)
      local spaces = config:find("\n%s*indent_type%s*=%s*[\"']Spaces") ~= nil
      return tonumber(config:match("\n%s*indent_width%s*=%s*(%d+)")) or 4, not spaces
    end,
  },
  ruff = {
    names = { "ruff.toml", ".ruff.toml", "pyproject.toml" },
    has = { ["pyproject.toml"] = "%[tool%.ruff" },
    indent = function(path)
      local config = read(path)
      return tonumber(config:match("indent%-width%s*=%s*(%d+)")) or 4,
        config:find("indent%-style%s*=%s*[\"']tab") ~= nil
    end,
  },
  prettier = {
    names = {
      ".prettierrc",
      ".prettierrc.json",
      ".prettierrc.json5",
      ".prettierrc.yaml",
      ".prettierrc.yml",
      ".prettierrc.toml",
      ".prettierrc.js",
      ".prettierrc.cjs",
      ".prettierrc.mjs",
      "prettier.config.js",
      "prettier.config.cjs",
      "prettier.config.mjs",
      "package.json",
    },
    has = { ["package.json"] = '"prettier"%s*:%s*{' },
    indent = function(path)
      local config = read(path)
      return tonumber(config:match("tabWidth[\"']?%s*[:=]%s*(%d+)")) or 2,
        config:find("useTabs[\"']?%s*[:=]%s*true") ~= nil
    end,
  },
}

local TOOL_OF = {
  c = "clang",
  cpp = "clang",
  glsl = "clang",
  cs = "clang",
  java = "clang",
  rust = "rustfmt",
  lua = "stylua",
  python = "ruff",
  javascript = "prettier",
  javascriptreact = "prettier",
  typescript = "prettier",
  typescriptreact = "prettier",
  html = "prettier",
  css = "prettier",
  scss = "prettier",
  less = "prettier",
}

local cache = {}

---@class core.style.Project
---@field path string
---@field width integer
---@field tabs boolean
---@field tab_width integer?

--- The style file the project itself has for this buffer's formatter. Personal
--- ones (in $HOME or ~/.config) don't count, they hold the style above.
---@param buf integer
---@return core.style.Project?
function M.project(buf)
  local tool = TOOLS[TOOL_OF[vim.bo[buf].filetype]]
  local name = vim.api.nvim_buf_get_name(buf)
  if not tool or name == "" then
    return nil
  end
  local found = vim.fs.find(tool.names, {
    path = vim.fs.dirname(name),
    upward = true,
    stop = vim.env.HOME,
    limit = math.huge,
  })
  for _, path in ipairs(found) do
    local needs = tool.has and tool.has[vim.fs.basename(path)]
    local personal = vim.fs.dirname(path) == vim.env.HOME -- `stop` doesn't cover files right in there
    if not personal and (not needs or read(path):find(needs)) then
      local key = path .. "\0" .. (name:match("%.(%w+)$") or "")
      local stat = vim.uv.fs_stat(path)
      local stamp = stat and stat.mtime.sec .. "." .. stat.mtime.nsec
      if not cache[key] or cache[key].stamp ~= stamp then
        local width, tabs, tab_width = tool.indent(path, name)
        cache[key] = { stamp = stamp, path = path, width = width or M.width, tabs = tabs, tab_width = tab_width }
      end
      return cache[key]
    end
  end
end

--- Indentation and line length a formatter has to use for this buffer.
---@param buf integer
---@return integer width, boolean tabs, integer columns
function M.current(buf)
  local bo = vim.bo[buf]
  local editorconfig = vim.b[buf].editorconfig
  local columns = type(editorconfig) == "table" and tonumber(editorconfig.max_line_length)
  return bo.shiftwidth > 0 and bo.shiftwidth or bo.tabstop, not bo.expandtab, columns or M.columns
end

-- nvim applies .editorconfig after the FileType event. Formatters prefer their
-- own project file over it, so with both present the indentation has to as well.
local INDENT_PROPERTIES = { "indent_style", "indent_size", "tab_width" }
local patched = false
local function prefer_project_over_editorconfig()
  if patched then
    return
  end
  patched = true
  local properties = require("editorconfig").properties
  for _, name in ipairs(INDENT_PROPERTIES) do
    local original = properties[name]
    properties[name] = function(buf, ...)
      if not M.project(buf) then
        original(buf, ...)
      end
    end
  end
end

---@param buf integer
function M.apply(buf)
  local bo = vim.bo[buf]
  local ft = bo.filetype
  if bo.buftype ~= "" then
    return
  end

  local project = M.project(buf)
  local width = project and project.width or MARKUP[ft] and MARKUP_WIDTH or M.width
  bo.shiftwidth = width
  bo.softtabstop = width
  bo.tabstop = project and project.tabs and project.tab_width or width
  bo.expandtab = not HARD_TABS[ft] and not (project and project.tabs)

  if MARKUP[ft] then
    vim.api.nvim_buf_call(buf, function()
      vim.opt_local.iskeyword:append("-")
    end)
  elseif not PROSE[ft] then
    bo.formatoptions = COMMENT_FLAGS
    bo.textwidth = M.comment_columns
  end

  if TOOL_OF[ft] == "clang" then
    require("core.block_indent").attach(buf)
  elseif ft == "rust" then
    bo.indentexpr = "v:lua.require'core.block_indent'.rust()"
    bo.indentkeys = bo.indentkeys .. ",0."
  elseif ft:find("^javascript") or ft:find("^typescript") then
    bo.indentkeys = bo.indentkeys .. ",0." -- `.then()` on its own line
  end

  if project then
    prefer_project_over_editorconfig()
  end
  -- Filetype set again later: all of the above just undid the .editorconfig
  local applied = vim.b[buf].editorconfig
  if type(applied) == "table" then
    local properties = require("editorconfig").properties
    for _, name in ipairs(vim.list_extend({ "max_line_length" }, INDENT_PROPERTIES)) do
      if applied[name] then
        properties[name](buf, applied[name], applied)
      end
    end
  end
end

function M.setup()
  vim.o.shiftwidth = M.width
  vim.o.tabstop = M.width
  vim.o.softtabstop = M.width
  vim.o.expandtab = true

  -- Brackets in Python: one step in, and back out for the closing one
  vim.g.python_indent = {
    open_paren = "shiftwidth()",
    nested_paren = "shiftwidth()",
    continue = "shiftwidth()",
    closed_paren_align_last_line = false,
  }

  -- Filetype plugins set widths of their own and run before this
  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("style", { clear = true }),
    callback = function(ev)
      M.apply(ev.buf)
    end,
  })
end

return M
