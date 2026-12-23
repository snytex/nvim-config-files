vim.o.hlsearch = false -- Set highlight on search
vim.wo.number = true -- Make line numbers default
vim.o.mouse = "a" -- Enable mouse mode
vim.o.clipboard = "unnamedplus" -- Sync clipboard between OS and Neovim.
vim.o.breakindent = true -- Enable break indent
vim.o.undofile = true -- Save undo history
vim.o.ignorecase = true -- Case-insensitive searching UNLESS \C or capital in search
vim.o.smartcase = true -- smart case
vim.wo.signcolumn = "yes" -- Keep signcolumn on by default
vim.o.updatetime = 250 -- Decrease update time
vim.o.timeoutlen = 300 -- time to wait for a mapped sequence to complete (in milliseconds)
vim.o.backup = false -- creates a backup file
vim.o.writebackup = false -- if a file is being edited by another program (or was written to file while editing with another program), it is not allowed to be edited
vim.o.fsync = false -- don't fsync on :w; on the DRAM-less SATA SSD it stalled saves 5-30s whenever something else was writing
vim.o.completeopt = "menuone,noselect" -- Set completeopt to have a better completion experience
vim.opt.termguicolors = true -- set termguicolors to enable highlight groups
vim.o.whichwrap = "bs<>[]hl" -- which "horizontal" keys are allowed to travel to prev/next line
vim.o.wrap = false -- display lines as one long line
vim.o.linebreak = true -- companion to wrap don't split words
vim.o.scrolloff = 4 -- minimal number of screen lines to keep above and below the cursor
vim.o.sidescrolloff = 8 -- minimal number of screen columns either side of cursor if wrap is `false`
vim.o.relativenumber = false -- set relative numbered lines
vim.o.numberwidth = 4 -- set number column width to 2 {default 4}
vim.o.shiftwidth = 2 -- the number of spaces inserted for each indentation
vim.o.tabstop = 2 -- insert n spaces for a tab
vim.o.softtabstop = 2 -- Number of spaces that a tab counts for while performing editing operations
vim.o.expandtab = true -- convert tabs to spaces
vim.o.cursorline = false -- highlight the current line
vim.o.splitbelow = true -- force all horizontal splits to go below current window
vim.o.splitright = true -- force all vertical splits to go to the right of current window
vim.o.swapfile = false -- creates a swapfile
vim.o.smartindent = true -- make indenting smarter again
vim.o.showmode = false -- we don't need to see things like -- INSERT -- anymore
vim.o.showtabline = 1 -- show if there are at least two tabs
vim.o.backspace = "indent,eol,start" -- allow backspace on
vim.o.pumheight = 10 -- pop up menu height
vim.o.conceallevel = 0 -- so that `` is visible in markdown files
vim.o.fileencoding = "utf-8" -- the encoding written to a file
vim.o.cmdheight = 1 -- more space in the neovim command line for displaying messages
vim.o.autoindent = true -- copy indent from current line when starting new one
vim.opt.shortmess:append("c") -- don't give |ins-completion-menu| messages
vim.opt.iskeyword:append("-") -- hyphenated words recognized by searches
vim.opt.formatoptions:remove({ "c", "r", "o" }) -- don't insert the current comment leader automatically for auto-wrapping comments using 'textwidth', hitting <Enter> in insert mode, or hitting 'o' or 'O' in normal mode.
vim.opt.runtimepath:remove("/usr/share/vim/vimfiles") -- separate vim plugins from neovim in case vim still in use
vim.opt.fillchars = { eob = " " }

-- Shader stages are all GLSL (glsl_analyzer + the glsl treesitter parser)
vim.filetype.add({
  extension = {
    vert = "glsl",
    frag = "glsl",
    geom = "glsl",
    tesc = "glsl",
    tese = "glsl",
    comp = "glsl",
  },
})

-- The globals above are only defaults: filetype plugins run afterwards and set
-- their own buffer-local widths (python forces 4, cs/sh 4, go/make hard tabs),
-- which is why only C/C++ came out at 2. This re-asserts 2 spaces after them.
local indent_group = vim.api.nvim_create_augroup("force-two-space-indent", { clear = true })

-- Filetypes where hard tabs are mandatory, not a style choice: make recipes
-- must start with a literal tab, and gofmt rewrites Go back to tabs on save.
-- These keep real tabs, just rendered two columns wide.
local hard_tab_filetypes = { go = true, gomod = true, gowork = true, make = true }

-- Filetypes whose official style guide fixes another width. Rust follows the
-- Rust Style Guide, which requires 4 spaces (as does rustfmt.toml), and
-- ~/.clang-format applies the same style to C/C++. GLSL shaders sit next to
-- that C++ (vkpad), so they match it.
local indent_widths = { rust = 4, c = 4, cpp = 4, glsl = 4 }

vim.api.nvim_create_autocmd("FileType", {
  group = indent_group,
  callback = function(ev)
    local bo = vim.bo[ev.buf]
    local width = indent_widths[ev.match] or 2
    bo.tabstop = width
    bo.shiftwidth = width
    bo.softtabstop = width
    bo.expandtab = not hard_tab_filetypes[ev.match]
  end,
})
vim.cmd("filetype plugin indent on")
