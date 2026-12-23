-- Every outside program this config needs, by its Mason package name. Whatever
-- is missing gets installed in the background, so a fresh machine sets itself
-- up. Update them with <leader>cm, then U.
local M = {}

-- package = program. A program that is already on the system counts as
-- installed and is preferred, which keeps clangd, clang-format and clang-tidy
-- on the same LLVM version as the compiler.
local tools = {
  -- Language servers (configured in plugins/lsp.lua)
  ["clangd"] = "clangd",
  ["glsl_analyzer"] = "glsl_analyzer",
  ["rust-analyzer"] = vim.fn.stdpath("data") .. "/mason/bin/rust-analyzer",
  ["neocmakelsp"] = "neocmakelsp",
  ["lua-language-server"] = "lua-language-server",
  ["pyright"] = "pyright-langserver",
  ["json-lsp"] = "vscode-json-language-server",
  ["yaml-language-server"] = "yaml-language-server",
  ["jdtls"] = "jdtls",
  ["omnisharp"] = "OmniSharp",

  -- Formatters (configured in plugins/autoformatting.lua)
  ["clang-format"] = "clang-format",
  ["stylua"] = "stylua",
  ["shfmt"] = "shfmt",
  ["ruff"] = "ruff",
  ["prettier"] = "prettier",

  -- Debuggers (configured in plugins/dap.lua)
  ["codelldb"] = "codelldb",
  ["netcoredbg"] = "netcoredbg",
}

--- Installs packages by their Mason name. "User ToolInstalled" fires after each.
---@param missing string[]
function M.install(missing)
  local registry = require("mason-registry")
  registry.refresh(vim.schedule_wrap(function()
    vim.notify("Installing " .. table.concat(missing, ", "))
    for _, name in ipairs(missing) do
      local ok, pkg = pcall(registry.get_package, name)
      if ok and not pkg:is_installing() then
        pkg:install(
          {},
          vim.schedule_wrap(function(success)
            vim.notify(
              name .. (success and " is installed" or " could not be installed, see <leader>cm"),
              success and vim.log.levels.INFO or vim.log.levels.WARN
            )
            -- plugins/lsp.lua starts new servers in files that are already open
            vim.api.nvim_exec_autocmds("User", { pattern = "ToolInstalled" })
          end)
        )
      end
    end
  end))
end

function M.setup()
  -- Last, so the system's own programs win
  vim.env.PATH = vim.env.PATH .. ":" .. vim.fn.stdpath("data") .. "/mason/bin"

  vim.api.nvim_create_autocmd("User", {
    pattern = "VeryLazy",
    once = true,
    callback = function()
      vim.defer_fn(function()
        local missing = vim.tbl_filter(function(name)
          return vim.fn.executable(tools[name]) == 0
        end, vim.tbl_keys(tools))
        if #missing > 0 then
          table.sort(missing)
          M.install(missing)
        end
      end, 2000)
    end,
  })
end

return M
