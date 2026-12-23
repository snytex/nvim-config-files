-- Glyphs are written as escapes because a paste once stripped half of them.
local kind_icons = {
  Text = "\u{f027f}",
  Method = "m",
  Function = "\u{f0295}",
  Constructor = "\u{f425}",
  Field = "\u{e716}",
  Variable = "\u{f01a7}",
  Class = "\u{f0317}",
  Interface = "\u{f0e8}",
  Module = "\u{f487}",
  Property = "\u{f0ad}",
  Unit = "\u{e21f}",
  Value = "\u{f03a0}",
  Enum = "\u{f15d}",
  Keyword = "\u{f030b}",
  Snippet = "\u{f0c4}",
  Color = "\u{f03d8}",
  File = "\u{f0219}",
  Reference = "\u{f481}",
  Folder = "\u{f024b}",
  EnumMember = "\u{f15d}",
  Constant = "\u{f01fd}",
  Struct = "\u{f1b3}",
  Event = "\u{f0e7}",
  Operator = "\u{f0195}",
  TypeParameter = "\u{f0284}",
}

-- Takes Supermaven's grey suggestion, if there is one
local function accept_suggestion()
  local preview = package.loaded["supermaven-nvim.completion_preview"]
  if preview and preview.has_suggestion() then
    vim.schedule(preview.on_accept_suggestion)
    return true
  end
end

-- glsl_analyzer sends every overload of a function as its own item, so
-- `smoothstep` would be listed four times. Not for other languages: their equal
-- labels can be different things, such as the same class from two namespaces.
local function one_per_overload(ctx, items)
  if vim.bo[ctx.bufnr].filetype ~= "glsl" then
    return items
  end
  local seen = {}
  return vim.tbl_filter(function(item)
    local new = not seen[item.label]
    seen[item.label] = true
    return new
  end, items)
end

local border = { border = "rounded", scrollbar = false }

return {
  "saghen/blink.cmp",
  version = "1.*", -- releases ship the prebuilt fuzzy matcher
  event = "InsertEnter",
  dependencies = { "rafamadriz/friendly-snippets" },

  ---@module "blink.cmp"
  ---@type blink.cmp.Config
  opts = {
    keymap = {
      preset = "default", -- <C-n>/<C-p>, <C-y> accept, <C-e> cancel, <C-b>/<C-f> docs, <C-Space>
      ["<Tab>"] = { "accept", "snippet_forward", accept_suggestion, "fallback" },
      ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
      ["<C-l>"] = { "snippet_forward" },
      ["<C-h>"] = { "snippet_backward" },
      ["<C-k>"] = false, -- signature help, see core/signature.lua
    },

    completion = {
      -- Deleting inside a word brings the candidates for what is left of it back
      trigger = { show_on_backspace_in_keyword = true },
      list = { selection = { preselect = true, auto_insert = false } },
      menu = vim.tbl_extend("error", border, {
        max_height = 12, -- ten items, the border counts too
        winhighlight = "Normal:CmpNormal,FloatBorder:CmpBorder,CursorLine:CmpSelected,Search:None",
        draw = {
          columns = { { "label" }, { "kind_icon" }, { "source_name" } },
          components = {
            label = {
              text = function(ctx)
                return ctx.label
              end,
            },
            -- The colours nvim-cmp used: the theme's own for some kinds, `Special` for the rest
            kind_icon = {
              highlight = function(ctx)
                local group = "CmpItemKind" .. ctx.kind
                return { { group = vim.fn.hlexists(group) == 1 and group or "Special", priority = 20000 } }
              end,
            },
            source_name = {
              text = function(ctx)
                return "[" .. ctx.source_name .. "]"
              end,
            },
          },
        },
      }),
      documentation = {
        auto_show = true,
        auto_show_delay_ms = 150,
        window = vim.tbl_extend("error", border, {
          winhighlight = "Normal:CmpDocNormal,FloatBorder:CmpBorder",
        }),
      },
    },

    appearance = { kind_icons = kind_icons },

    snippets = {
      expand = function(body)
        vim.snippet.expand(require("core.class_name").fill(body))
      end,
    },

    sources = {
      per_filetype = { lua = { inherit_defaults = true, "lazydev" } },
      providers = {
        -- Without fallbacks, buffer words show next to LSP results, not only instead of them
        lsp = { fallbacks = {}, transform_items = one_per_overload },
        snippets = { name = "Snippet" },
        lazydev = { name = "LazyDev", module = "lazydev.integrations.blink", score_offset = 100 },
      },
    },

    fuzzy = {
      -- Its database is fsynced, which takes seconds on this SSD when it is busy
      frecency = { enabled = false },
      -- Only forgive typos in long words, or `win` also lists `include`
      max_typos = function(keyword)
        return math.floor(#keyword / 8)
      end,
    },

    cmdline = { enabled = false },
  },
}
