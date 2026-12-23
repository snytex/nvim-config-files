return { -- Highlight, edit, and navigate code
  -- The `main` branch is a rewrite: it only installs parsers. It ignores the
  -- old `highlight`/`indent`/`ensure_installed` opts, so highlighting and
  -- indent are started per buffer in the FileType autocmd below.
  -- Building parsers needs the tree-sitter CLI (`pacman -S tree-sitter-cli`).
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  event = { "BufReadPre", "BufNewFile", "VeryLazy" },
  build = ":TSUpdate",
  config = function()
    local ts = require("nvim-treesitter")

    -- Anything else gets its parser the first time such a file is opened
    -- stylua: ignore
    local languages = {
      "c", "cpp", "glsl", "rust", "c_sharp", "asm", "make", "cmake",
      "lua", "vim", "vimdoc", "regex", "bash", "python", "java", "groovy", "go",
      "javascript", "typescript", "tsx", "css", "html", "graphql", "sql",
      "json", "yaml", "toml", "terraform", "dockerfile", "gitignore",
      "markdown", "markdown_inline",
    }

    local function attach(buf, lang)
      if not pcall(vim.treesitter.start, buf, lang) then
        return false
      end
      -- Only where there is no indent script (core/style.lua brings its own for
      -- C and friends). Treesitter needs code that parses, and what you are
      -- typing doesn't yet: `if x then<CR>` came out unindented.
      if vim.bo[buf].indentexpr == "" then
        vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end
      return true
    end

    -- For files that were open before their parser (or this plugin) was there
    local function attach_all()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        local ft = vim.bo[buf].filetype
        if vim.api.nvim_buf_is_loaded(buf) and ft ~= "" and not vim.treesitter.highlighter.active[buf] then
          local lang = vim.treesitter.language.get_lang(ft)
          if lang then
            attach(buf, lang)
          end
        end
      end
    end

    -- Without the CLI every startup would re-download all grammars and then
    -- fail to compile them, so warn once instead.
    local have_cli = vim.fn.executable("tree-sitter") == 1
    local function install(wanted)
      if have_cli then
        ts.install(wanted, { force = true }):await(vim.schedule_wrap(attach_all))
      else
        vim.notify("treesitter: install tree-sitter-cli to build parsers", vim.log.levels.WARN)
      end
    end

    vim.api.nvim_create_autocmd("FileType", {
      group = vim.api.nvim_create_augroup("treesitter-start", { clear = true }),
      callback = function(ev)
        local lang = vim.treesitter.language.get_lang(ev.match)
        if lang and not attach(ev.buf, lang) and have_cli and vim.list_contains(ts.get_available(), lang) then
          install({ lang })
        end
      end,
    })
    attach_all()

    -- Compiling the C++ highlight queries takes over 0.1 s. When Neovim starts
    -- without a file, get that done before the first one opens. The upvalue
    -- keeps Neovim from throwing them away again.
    local warm
    if vim.fn.argc() == 0 then
      vim.defer_fn(function()
        warm = warm or { vim.treesitter.query.get("cpp", "highlights"), vim.treesitter.query.get("cpp", "injections") }
      end, 200)
    end

    vim.schedule(function()
      local installed = ts.get_installed("parsers")
      local missing = vim.tbl_filter(function(lang)
        return not vim.list_contains(installed, lang)
      end, languages)
      if #missing > 0 then
        install(missing)
      end
    end)
  end,
}
