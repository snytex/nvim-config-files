return {
  "neovim/nvim-lspconfig",
  dependencies = {
    "williamboman/mason.nvim",
    "williamboman/mason-lspconfig.nvim",
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    "b0o/schemastore.nvim",
    { "j-hui/fidget.nvim", opts = {} },
    {
      "folke/lazydev.nvim",
      ft = "lua",
      opts = {
        library = {
          { path = "${3rd}/luv/library", words = { "vim%.uv" } },
        },
      },
    },
  },

  config = function()
    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("lsp-attach", { clear = true }),
      callback = function(event)
        local map = function(keys, func, desc)
          vim.keymap.set("n", keys, func, {
            buffer = event.buf,
            desc = "LSP: " .. desc,
            nowait = true,
          })
        end

        local client = vim.lsp.get_client_by_id(event.data.client_id)

        map("gd", require("telescope.builtin").lsp_definitions, "[G]oto [D]efinition")
        map("gr", require("telescope.builtin").lsp_references, "[G]oto [R]eferences")
        map("gI", require("telescope.builtin").lsp_implementations, "[G]oto [I]mplementation")
        map("<leader>D", require("telescope.builtin").lsp_type_definitions, "Type [D]efinition")
        map("<leader>ds", require("telescope.builtin").lsp_document_symbols, "Document [S]ymbols")
        map("<leader>ws", require("telescope.builtin").lsp_dynamic_workspace_symbols, "[W]orkspace [S]ymbols")
        map("<leader>rn", vim.lsp.buf.rename, "[R]e[n]ame")
        map("<leader>ca", vim.lsp.buf.code_action, "[C]ode [A]ction")
        map("K", vim.lsp.buf.hover, "Hover Documentation")
        map("gD", vim.lsp.buf.declaration, "[G]oto [D]eclaration")

        if client and client:supports_method("textDocument/signatureHelp") then
          require("core.signature").attach(event.buf)
        end

        -- Keep inlay hints disabled for OmniSharp: its InlayHintService
        -- was throwing ArgumentOutOfRangeException in this project.
        if client and client.name ~= "omnisharp"
          and client:supports_method("textDocument/inlayHint")
        then
          vim.lsp.inlay_hint.enable(true, { bufnr = event.buf })

          map("<leader>ih", function()
            vim.lsp.inlay_hint.enable(
              not vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf }),
              { bufnr = event.buf }
            )
          end, "Toggle [I]nlay [H]ints")
        end

        if client and client.name == "clangd" then
          map("<leader>ch", "<cmd>LspClangdSwitchSourceHeader<CR>", "Switch [C] source/[H]eader")
        end

        if client and client.server_capabilities.documentHighlightProvider then
          vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
            buffer = event.buf,
            callback = vim.lsp.buf.document_highlight,
          })

          vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
            buffer = event.buf,
            callback = vim.lsp.buf.clear_references,
          })
        end
      end,
    })

    local capabilities = vim.lsp.protocol.make_client_capabilities()
    capabilities = vim.tbl_deep_extend(
      "force",
      capabilities,
      require("cmp_nvim_lsp").default_capabilities()
    )

    local servers = {
      rust_analyzer = {
        cmd = {
          vim.fn.stdpath("data") .. "/mason/bin/rust-analyzer",
        },
        cmd_env = vim.uv.fs_stat(vim.fn.expand("~/.cargo/bin/rustup")) and {
          PATH = vim.fn.expand("~/.cargo/bin") .. ":" .. vim.env.PATH,
        } or nil,
        -- Keep save-only cargo check errors attached to their lines
        handlers = {
          ["textDocument/publishDiagnostics"] = require("core.rust_check_diagnostics").handler,
        },
        settings = {
          ["rust-analyzer"] = {
            cargo = {
              allFeatures = true,
              targetDir = true,
            },
            completion = {
              autoimport = { enable = true },
              fullFunctionSignatures = { enable = true },
            },
            imports = {
              granularity = { group = "module" },
              prefix = "self",
            },
            procMacro = { enable = true },
            checkOnSave = true,
            check = { command = "clippy" },
            inlayHints = {
              bindingModeHints = { enable = true },
              chainingHints = { enable = true },
              closureReturnTypeHints = { enable = "always" },
              parameterHints = { enable = true },
              typeHints = { enable = true },
            },
          },
        },
      },

      jdtls = {},

      jsonls = {
        settings = {
          json = {
            schemas = require("schemastore").json.schemas(),
            validate = { enable = true },
          },
        },
      },

      -- SchemaStore's catalog maps .github/workflows/*.yml to the GitHub
      -- workflow schema (also actions, dependabot, compose, ...).
      yamlls = {
        settings = {
          yaml = {
            schemaStore = { enable = false, url = "" },
            schemas = require("schemastore").yaml.schemas(),
            validate = true,
            keyOrdering = false,
          },
        },
      },

      clangd = {
        cmd = {
          "clangd",
          "--background-index",
          "--clang-tidy",
          "--header-insertion=never",
          "--completion-style=detailed",
          "--function-arg-placeholders=0",
          "--fallback-style=llvm",
          -- nvim logs all server stderr at ERROR; clangd's info chatter grew lsp.log to 420MB
          "--log=error",
          "--query-driver=/usr/bin/*,/usr/local/bin/*,/nix/store/*/bin/*",
        },
        init_options = {
          fallbackFlags = { "-std=c++23" },
          usePlaceholders = false,
          completeUnimported = true,
          clangdFileStatus = true,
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
            completion = {
              callSnippet = "Replace",
            },
            diagnostics = {
              globals = { "vim" },
            },
          },
        },
      },

      pyright = {
        settings = {
          python = {
            analysis = {
              typeCheckingMode = "basic",
              autoSearchPaths = true,
              useLibraryCodeForTypes = true,
            },
          },
        },
      },

      omnisharp = {
        -- Pin OmniSharp to the detected root (nearest .sln/.csproj). Without -s it
        -- scans nvim's cwd, which can walk into Wine prefixes (dosdevices/z: -> /)
        -- and kill the MSBuild project system, leaving no references loaded.
        cmd = function(dispatchers, config)
          local root = config.root_dir or vim.fn.getcwd()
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
        settings = {
          FormattingOptions = {
            EnableEditorConfigSupport = true,
            OrganizeImports = true,
          },
          MsBuild = {
            LoadProjectsOnDemand = false,
          },
          RoslynExtensionsOptions = {
            EnableAnalyzersSupport = true,
            EnableImportCompletion = true,

            -- Disable inlay hints to avoid the reported OmniSharp exception.
            InlayHintsOptions = {
              EnableForParameters = false,
              EnableForTypes = false,
            },
          },
        },
      },
    }

    require("mason").setup()

    local ensure_installed = vim.tbl_keys(servers)
    vim.list_extend(ensure_installed, {
      "rust-analyzer",
      "stylua",
      "clang-format",
      "google-java-format",
      "netcoredbg",
    })

    require("mason-tool-installer").setup({
      ensure_installed = ensure_installed,
    })

    vim.lsp.config("*", {
      capabilities = capabilities,
      flags = {
        debounce_text_changes = 300,
      },
    })

    for server, config in pairs(servers) do
      vim.lsp.config(server, config)
      vim.lsp.enable(server)
    end

    require("mason-lspconfig").setup({})

    vim.lsp.config("asm_lsp", {
      cmd = { vim.fn.expand("~/.cargo/bin/asm-lsp") },
      capabilities = capabilities,
      filetypes = { "asm", "s", "S" },
    })
    vim.lsp.enable("asm_lsp")

    vim.lsp.config("glsl_analyzer", {
      cmd = { "glsl_analyzer" },
      capabilities = capabilities,
      filetypes = { "glsl", "vert", "frag", "geom", "tesc", "tese", "comp" },
      on_attach = function(client, _)
        client.server_capabilities.signatureHelpProvider = nil
      end,
    })
    vim.lsp.enable("glsl_analyzer")
  end,
}
