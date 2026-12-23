-- Language servers. Nothing here loads until the first real file opens, and a
-- server only starts once a file of its type does. Servers, formatters and
-- debuggers get installed by themselves, see core/tools.lua.

local servers = {
  -- clangd's other flags are already right by default (background index,
  -- clang-tidy, detailed completions, giving memory back after indexing).
  clangd = {
    cmd = {
      "clangd",
      "--header-insertion=never",
      "--function-arg-placeholders=0",
      -- nvim logs all server stderr at ERROR; clangd's info chatter grew lsp.log to 420MB
      "--log=error",
      -- Ask gcc/mingw for their include paths instead of guessing them
      "--query-driver=/usr/bin/*,/usr/local/bin/*",
    },
    -- lspconfig also accepts .clang-format as a root, so ~/.clang-format made
    -- the home folder the root of every project.
    root_markers = { ".clangd", "compile_commands.json", "compile_flags.txt", "CMakeLists.txt", "Makefile", ".git" },
    root_dir = function(bufnr, start)
      if vim.api.nvim_buf_get_name(bufnr) ~= "" then -- it answers unnamed buffers with errors
        start() -- goes by root_markers
      end
    end,
    -- One clangd for everything: it finds the compile flags per file by itself,
    -- and jumping into a library header would otherwise start a second one that
    -- has no idea which project included it.
    reuse_client = function(client, config)
      return client.name == config.name and not client:is_stopped()
    end,
    -- lspconfig asks for clangd's own encoding extension, which clangd 23
    -- complains about on every start. The standard field already covers it.
    before_init = function(params)
      params.capabilities.offsetEncoding = nil
    end,
    init_options = {
      -- For loose files without a build system. See extras/clangd-config.yaml
      -- for how C files get rid of the C++ standard again.
      fallbackFlags = { "-std=c++23" },
    },
  },

  -- Completion, hover and go to definition for shaders. It knows no compile
  -- errors, those come from the real compiler in core/glsl_check.lua.
  glsl_analyzer = {},

  rust_analyzer = {
    -- The rustup shim of the same name fails when the component isn't installed
    cmd = { vim.fn.stdpath("data") .. "/mason/bin/rust-analyzer" },
    cmd_env = vim.uv.fs_stat(vim.fn.expand("~/.cargo/bin/rustup")) and {
      PATH = vim.fn.expand("~/.cargo/bin") .. ":" .. vim.env.PATH,
    } or nil,
    -- Keep save-only cargo check errors attached to their lines
    handlers = {
      ["textDocument/publishDiagnostics"] = function(...)
        return require("core.rust_check_diagnostics").handler(...)
      end,
    },
    settings = {
      ["rust-analyzer"] = {
        cargo = { allFeatures = true, targetDir = true },
        completion = { fullFunctionSignatures = { enable = true } },
        imports = { granularity = { group = "module" }, prefix = "self" },
        check = { command = "clippy" },
        inlayHints = {
          bindingModeHints = { enable = true },
          closureReturnTypeHints = { enable = "always" },
        },
      },
    },
  },

  neocmake = {
    init_options = {
      -- Off, or format-on-save's LSP fallback would rewrite every CMakeLists.txt
      format = { enable = false },
      lint = { enable = true },
      -- Completes targets/components inside find_package()
      scan_cmake_in_package = true,
    },
  },

  lua_ls = {
    settings = {
      Lua = {
        completion = { callSnippet = "Replace" },
        diagnostics = { globals = { "vim" } },
      },
    },
  },

  pyright = {
    settings = {
      python = {
        analysis = { typeCheckingMode = "basic", autoSearchPaths = true, useLibraryCodeForTypes = true },
      },
    },
  },

  jdtls = {},

  -- The schema catalog is big, so it is only read when one of these starts
  jsonls = {
    settings = { json = { validate = { enable = true } } },
    before_init = function(_, config)
      config.settings.json.schemas = require("schemastore").json.schemas()
    end,
  },

  -- SchemaStore's catalog maps .github/workflows/*.yml to the GitHub
  -- workflow schema (also actions, dependabot, compose, ...).
  yamlls = {
    settings = {
      yaml = { schemaStore = { enable = false, url = "" }, validate = true, keyOrdering = false },
    },
    before_init = function(_, config)
      config.settings.yaml.schemas = require("schemastore").yaml.schemas()
    end,
  },

  omnisharp = {
    -- Pin OmniSharp to the detected root (nearest .sln/.csproj). Without -s it
    -- scans nvim's cwd, which can walk into Wine prefixes (dosdevices/z: -> /)
    -- and kill the MSBuild project system, leaving no references loaded.
    -- Loose files get their own folder for the same reason.
    cmd = function(dispatchers, config)
      local file = vim.api.nvim_buf_get_name(0)
      local root = config.root_dir or (file ~= "" and vim.fs.dirname(file)) or vim.fn.stdpath("run")
      return vim.lsp.rpc.start({
        vim.fn.executable("OmniSharp") == 1 and "OmniSharp" or "omnisharp",
        "-z",
        "-s",
        root,
        "--hostPID",
        tostring(vim.fn.getpid()),
        "DotNet:enablePackageRestore=false",
        "--encoding",
        "utf-8",
        "--languageserver",
      }, dispatchers, { cwd = root })
    end,
    flags = { debounce_text_changes = 300 },
    settings = {
      FormattingOptions = { EnableEditorConfigSupport = true, OrganizeImports = true },
      MsBuild = { LoadProjectsOnDemand = false },
      RoslynExtensionsOptions = {
        EnableAnalyzersSupport = true,
        EnableImportCompletion = true,
        -- Disable inlay hints to avoid the reported OmniSharp exception.
        InlayHintsOptions = { EnableForParameters = false, EnableForTypes = false },
      },
    },
  },
}

local function telescope(picker)
  return function()
    require("telescope.builtin")[picker]()
  end
end

-- Shader servers can't list references, so search the project for the word
local function references()
  local builtin = require("telescope.builtin")
  if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/references" }) > 0 then
    builtin.lsp_references()
  else
    builtin.grep_string({ word_match = "-w" })
  end
end

-- Neovim only offers fixes for the exact word under the cursor, this takes any
-- on the line. A single fix is applied right away.
local function fix_line()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  vim.lsp.buf.code_action({
    context = { only = { "quickfix" } },
    range = { start = { row, 0 }, ["end"] = { row, #vim.api.nvim_get_current_line() } },
    apply = true,
  })
end

local function start_servers()
  vim.lsp.enable(vim.tbl_keys(servers))
end

local function restart_servers()
  if #vim.lsp.get_clients({ bufnr = 0 }) > 0 then
    vim.cmd("lsp restart")
  else
    start_servers() -- it crashed
  end
end

local function on_attach(event)
  local buf = event.buf
  local client = assert(vim.lsp.get_client_by_id(event.data.client_id))
  local function map(keys, func, desc, mode)
    vim.keymap.set(mode or "n", keys, func, { buffer = buf, desc = desc, nowait = true })
  end

  map("gd", telescope("lsp_definitions"), "Go to definition")
  map("gD", vim.lsp.buf.declaration, "Go to declaration")
  map("gr", references, "Find all uses")
  map("gI", telescope("lsp_implementations"), "Go to implementation")
  map("K", vim.lsp.buf.hover, "Show documentation")
  map("<leader>D", telescope("lsp_type_definitions"), "Go to the type's definition")
  map("<leader>ds", telescope("lsp_document_symbols"), "Symbols in this file")
  map("<leader>ws", telescope("lsp_dynamic_workspace_symbols"), "Symbols in the whole project")

  map("<leader>rn", vim.lsp.buf.rename, "Rename symbol")
  map("<F2>", vim.lsp.buf.rename, "Rename symbol")
  map("<leader>ca", vim.lsp.buf.code_action, "Fixes and refactorings here", { "n", "x" })
  map("<leader>cf", fix_line, "Fix the problem on this line")
  map("<leader>ci", telescope("lsp_incoming_calls"), "Who calls this function")
  map("<leader>co", telescope("lsp_outgoing_calls"), "What this function calls")
  map("<leader>cb", function()
    vim.lsp.buf.typehierarchy("supertypes")
  end, "Base classes")
  map("<leader>cd", function()
    vim.lsp.buf.typehierarchy("subtypes")
  end, "Derived classes")
  map("<leader>cR", restart_servers, "Restart the language server")

  if client.name == "clangd" then
    map("<leader>ch", "<cmd>LspClangdSwitchSourceHeader<CR>", "Switch between header and source")
    map("<M-o>", "<cmd>LspClangdSwitchSourceHeader<CR>", "Switch between header and source")
  end

  if client:supports_method("textDocument/signatureHelp") then
    require("core.signature").attach(buf)
  end

  -- Keep inlay hints disabled for OmniSharp: its InlayHintService
  -- was throwing ArgumentOutOfRangeException in this project.
  if client.name ~= "omnisharp" and client:supports_method("textDocument/inlayHint") then
    vim.lsp.inlay_hint.enable(true, { bufnr = buf })
    map("<leader>ih", function()
      vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = buf }), { bufnr = buf })
    end, "Toggle inlay hints")
  end

  -- Highlight the other uses of the word under the cursor. One group per
  -- buffer, so a second or restarted server doesn't add the same again.
  local highlight = "textDocument/documentHighlight"
  if client:supports_method(highlight) then
    local group = vim.api.nvim_create_augroup("lsp-highlight-" .. buf, { clear = true })
    vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
      group = group,
      buffer = buf,
      callback = function()
        if #vim.lsp.get_clients({ bufnr = buf, method = highlight }) > 0 then
          vim.lsp.buf.document_highlight()
        end
      end,
    })
    vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
      group = group,
      buffer = buf,
      callback = vim.lsp.buf.clear_references,
    })
  end
end

return {
  {
    "neovim/nvim-lspconfig",
    event = { "BufReadPre", "BufNewFile" },
    config = function()
      require("core.lsp_log").setup()
      require("core.glsl_check").setup()

      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("lsp-attach", { clear = true }),
        callback = on_attach,
      })

      for name, config in pairs(servers) do
        vim.lsp.config(name, config)
      end
      start_servers()
      -- Files that were open before their server got installed
      vim.api.nvim_create_autocmd("User", { pattern = "ToolInstalled", callback = start_servers })
    end,
  },

  { "b0o/schemastore.nvim", lazy = true },
  { "j-hui/fidget.nvim", event = "LspAttach", opts = {} },

  {
    "folke/lazydev.nvim",
    ft = "lua",
    opts = { library = { { path = "${3rd}/luv/library", words = { "vim%.uv" } } } },
  },

  {
    "williamboman/mason.nvim",
    cmd = "Mason",
    keys = { { "<leader>cm", "<cmd>Mason<CR>", desc = "Manage language servers and tools" } },
    init = function()
      require("core.tools").setup()
    end,
    -- PATH is set in core/tools.lua, so tools work before Mason is loaded
    opts = { PATH = "skip" },
  },
}
