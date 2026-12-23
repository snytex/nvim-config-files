local style = require("core.style")

-- What to pass to a formatter: nothing if the project has a style file for it,
-- which would be overridden otherwise, else the widths the buffer is typed in.
local function widths(args)
  return function(_, ctx)
    if style.project(ctx.buf) then
      return {}
    end
    return args(style.current(ctx.buf))
  end
end

local function clang_format_style(ctx)
  if style.project(ctx.buf) then
    return "file"
  end
  local home = vim.env.HOME
  if not vim.startswith(ctx.filename, home .. "/") or not vim.uv.fs_stat(home .. "/.clang-format") then
    -- No ~/.clang-format on the way up from this file
    return "file:" .. vim.fn.stdpath("config") .. "/extras/.clang-format"
  end
  local width, tabs, columns = style.current(ctx.buf)
  local overrides = {
    "BasedOnStyle: InheritParentConfig",
    "IndentWidth: " .. width,
    "TabWidth: " .. width,
    "ContinuationIndentWidth: " .. width,
    "ConstructorInitializerIndentWidth: " .. width,
    "AccessModifierOffset: -" .. width,
    "UseTab: " .. (tabs and "ForIndentation" or "Never"),
    "ColumnLimit: " .. columns,
  }
  return "{" .. table.concat(overrides, ", ") .. "}"
end

-- The first error a formatter printed and its line, without the file name and
-- the source excerpt.
local function reason(err, buf)
  local text = err:gsub("^Formatter '.-' error: ", ""):gsub("%s+", " ")
  local line = text:match("(%d+):%d+")
  for _, noise in ipairs({
    vim.pesc(vim.api.nvim_buf_get_name(buf)) .. ":? ?",
    "^.-error parsing: %- ",
    "%[error%] ",
    "^error: ",
    " %-%-> .*$",
    " %[error%].*$",
  }) do
    text = text:gsub(noise, "", 1)
  end
  return (line and "line " .. line .. ": " or "") .. vim.trim(text)
end

-- One line at the bottom when a save goes through unformatted, and then quiet
-- until formatting that buffer has worked again: usually it's a half-written
-- line, and the next few saves would all say the same.
local function hint(buf)
  return function(err)
    if not vim.api.nvim_buf_is_valid(buf) then
      return
    elseif not err then
      vim.b[buf].format_failed = nil
      return
    end
    if err == "No formatters available for buffer" then
      local names = require("conform").list_formatters_for_buffer(buf)
      if #names == 0 then
        return
      end
      err = table.concat(names, ", ") .. " is not installed"
    end
    if vim.b[buf].format_failed then
      return
    end
    vim.b[buf].format_failed = true
    local text = "Not formatted, " .. reason(err, buf)
    vim.schedule(function()
      vim.cmd.redraw() -- so it replaces the "written" message instead of stacking up
      vim.api.nvim_echo({ { vim.fn.strcharpart(text, 0, vim.o.columns - 12), "WarningMsg" } }, true, {})
    end)
  end
end

return {
  "stevearc/conform.nvim",
  event = { "BufWritePre" },
  cmd = { "ConformInfo" },
  keys = {
    {
      "<leader>f",
      function()
        require("conform").format({ async = true }, hint(vim.api.nvim_get_current_buf()))
      end,
      mode = "",
      desc = "[F]ormat buffer",
    },
    {
      "<leader>uf",
      function()
        vim.g.disable_autoformat = not vim.g.disable_autoformat
        vim.notify("Format on save is " .. (vim.g.disable_autoformat and "off" or "on"))
      end,
      desc = "Turn format on save on/off",
    },
  },
  opts = {
    notify_on_error = false, -- see hint()
    notify_no_formatters = false,
    default_format_opts = { lsp_format = "fallback" },
    format_on_save = function(bufnr)
      -- Disable with a global or buffer-local variable
      if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat then
        return
      end
      return { timeout_ms = 3000 }, hint(bufnr)
    end,
    -- JSON and YAML are formatted by their language servers, which read the
    -- buffer's indentation.
    formatters_by_ft = {
      c = { "clang-format" },
      cpp = { "clang-format", "align-ctor-init" },
      -- clang-format has no GLSL mode, but its C++ parser handles shaders and
      -- applies the same ~/.clang-format style.
      glsl = { "clang-format", "glsl-block-instance" },
      cs = { "clang-format-cs" },
      java = { "clang-format" },
      -- Explicit, so loose .rs files format too instead of relying on the
      -- rust-analyzer LSP fallback, which needs a cargo workspace.
      rust = { "rustfmt" },
      lua = { "stylua" },
      python = { "ruff_format" },
      sh = { "shfmt" },
      bash = { "shfmt" },
      javascript = { "prettier" },
      typescript = { "prettier" },
      javascriptreact = { "prettier" },
      typescriptreact = { "prettier" },
      html = { "prettier" },
      css = { "prettier" },
      scss = { "prettier" },
    },
    formatters = {
      ["clang-format"] = {
        command = style.clang_format,
        prepend_args = function(_, ctx)
          return { "--style=" .. clang_format_style(ctx) }
        end,
      },
      ["clang-format-cs"] = {
        condition = function()
          return vim.fn.executable(style.clang_format()) == 1
        end,
        format = function(_, ctx, lines, callback)
          local raw = require("core.cs_raw_strings")
          local text = raw.hide(table.concat(lines, "\n") .. "\n")
          if not text then
            return callback('a """ string is not closed')
          end
          local cmd = {
            style.clang_format(),
            "--style=" .. clang_format_style(ctx),
            "--assume-filename=" .. ctx.filename,
          }
          vim.system(
            cmd,
            { stdin = text, text = true },
            vim.schedule_wrap(function(result)
              if result.code ~= 0 then
                return callback(result.stderr)
              end
              local formatted = raw.show(result.stdout):gsub("\n$", "")
              callback(nil, vim.split(formatted, "\n"))
            end)
          )
        end,
      },
      -- The comment options in rustfmt.toml are nightly-only, and /usr/bin/rustfmt
      -- is Arch's stable build, which silently warns and ignores them. This is
      -- the rustup shim; "+nightly" is explicit so it survives a default-
      -- toolchain change. Everything but the widths lives in
      -- ~/.config/rustfmt/rustfmt.toml.
      rustfmt = {
        command = vim.fn.expand("~/.cargo/bin/rustfmt"),
        prepend_args = { "+nightly" },
        append_args = widths(function(width, tabs, columns)
          return {
            "--config",
            ("tab_spaces=%d,hard_tabs=%s,max_width=%d,comment_width=%d"):format(
              width,
              tostring(tabs),
              columns,
              style.comment_columns
            ),
          }
        end),
      },
      stylua = {
        prepend_args = widths(function(width, tabs, columns)
          return {
            "--indent-type=" .. (tabs and "Tabs" or "Spaces"),
            "--indent-width=" .. width,
            "--column-width=" .. columns,
          }
        end),
      },
      ruff_format = {
        append_args = widths(function(width, tabs, columns)
          return {
            "--config=indent-width=" .. width,
            "--config=line-length=" .. columns,
            ('--config=format.indent-style="%s"'):format(tabs and "tab" or "space"),
          }
        end),
      },
      shfmt = {
        args = function(_, ctx)
          local width, tabs = style.current(ctx.buf)
          return { "-filename", "$FILENAME", "-i", tabs and "0" or tostring(width), "-ci" }
        end,
      },
      prettier = {
        prepend_args = widths(function(width, tabs, columns)
          return {
            "--tab-width=" .. width,
            "--use-tabs=" .. tostring(tabs),
            "--print-width=" .. columns,
          }
        end),
      },
      ["align-ctor-init"] = {
        condition = function(_, ctx)
          -- Projects with their own .clang-format keep their style, unaligned
          return not style.project(ctx.buf)
        end,
        format = function(_, ctx, lines, callback)
          local _, _, columns = style.current(ctx.buf)
          callback(nil, require("core.align_ctor_init").align(lines, columns))
        end,
      },
      -- clang-format doesn't know GLSL interface blocks, so it pushes the
      -- instance name of `uniform Push { ... } push;` onto its own line. Blocks
      -- only exist at file scope, and there a bare `name;` can't be anything
      -- else, so it goes back up next to the brace.
      ["glsl-block-instance"] = {
        format = function(_, _, lines, callback)
          local out = {}
          for _, line in ipairs(lines) do
            if out[#out] == "}" and line:match("^%s*[%a_][%w_]*%s*[%[%]%w_%s]*;$") then
              out[#out] = "} " .. vim.trim(line)
            else
              table.insert(out, line)
            end
          end
          callback(nil, out)
        end,
      },
    },
  },
}
