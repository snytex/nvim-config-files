-- General keymaps. Keys that belong to a plugin live in that plugin's spec, so
-- the plugin only loads when one of them is pressed.
--
-- Press Space and wait to see every shortcut; <F1> searches them all.

vim.g.mapleader = " "
vim.g.maplocalleader = " "

local function map(mode, lhs, rhs, desc, opts)
  vim.keymap.set(mode, lhs, rhs, vim.tbl_extend("force", { silent = true, desc = desc }, opts or {}))
end

-- Space is the leader key, so it must not also move the cursor
map({ "n", "x" }, "<Space>", "<Nop>")

-- ── Moving around ────────────────────────────────────────────────────────────

-- j/k move by screen line on wrapped lines, but by real line with a count
map("n", "k", "v:count == 0 ? 'gk' : 'k'", "Up", { expr = true })
map("n", "j", "v:count == 0 ? 'gj' : 'j'", "Down", { expr = true })

-- Keep the cursor in the middle of the screen when jumping
map("n", "<C-d>", "<C-d>zz", "Half page down")
map("n", "<C-u>", "<C-u>zz", "Half page up")
map("n", "n", "nzzzv", "Next match")
map("n", "N", "Nzzzv", "Previous match")
map("n", "<Esc>", "<cmd>nohlsearch<CR>", "Clear search highlight")

-- ── Files and buffers ────────────────────────────────────────────────────────

map("n", "<C-s>", "<cmd>write<CR>", "Save")
map("n", "<leader>sn", "<cmd>noautocmd write<CR>", "Save without formatting")
map("n", "<C-q>", "<cmd>quit<CR>", "Close window / quit")

map("n", "<Tab>", "<cmd>bnext<CR>", "Next file tab")
map("n", "<S-Tab>", "<cmd>bprevious<CR>", "Previous file tab")
map("n", "<C-i>", "<C-i>", "Jump forward") -- the terminal sends it apart from <Tab>
map("n", "<leader>x", "<cmd>Bdelete!<CR>", "Close file")
map("n", "<leader>b", "<cmd>enew<CR>", "New file")

-- ── Windows and tabs ─────────────────────────────────────────────────────────

map("n", "<leader>v", "<C-w>v", "Split right")
map("n", "<leader>h", "<C-w>s", "Split below")
map("n", "<leader>se", "<C-w>=", "Make splits equal")
map("n", "<leader>X", "<cmd>close<CR>", "Close split") -- not <leader>xs: that made <leader>x wait

map("n", "<C-h>", "<C-w>h", "Go to left window")
map("n", "<C-j>", "<C-w>j", "Go to lower window")
map("n", "<C-k>", "<C-w>k", "Go to upper window")
map("n", "<C-l>", "<C-w>l", "Go to right window")

map("n", "<Up>", "<cmd>resize -2<CR>", "Shrink height")
map("n", "<Down>", "<cmd>resize +2<CR>", "Grow height")
map("n", "<Left>", "<cmd>vertical resize -2<CR>", "Shrink width")
map("n", "<Right>", "<cmd>vertical resize +2<CR>", "Grow width")

-- Capital T so <leader>t opens Telescope instantly instead of waiting
map("n", "<leader>To", "<cmd>tabnew<CR>", "New tab page")
map("n", "<leader>Tx", "<cmd>tabclose<CR>", "Close tab page")
map("n", "<leader>Tn", "<cmd>tabnext<CR>", "Next tab page")
map("n", "<leader>Tp", "<cmd>tabprevious<CR>", "Previous tab page")

-- ── Editing ──────────────────────────────────────────────────────────────────

-- Visual maps use "x", not "v": "v" also covers select mode, where a snippet
-- placeholder is active and typing one of these letters has to insert it.
map("n", "x", '"_x', "Delete character (keep clipboard)")
map("x", "p", "P", "Paste (keep clipboard)")
map("x", "<", "<gv", "Unindent")
map("x", ">", ">gv", "Indent")
map("x", "<A-j>", ":move '>+1<CR>gv=gv", "Move lines down")
map("x", "<A-k>", ":move '<-2<CR>gv=gv", "Move lines up")

map({ "n", "x" }, "<leader>y", [["+y]], "Copy to system clipboard")
map("n", "<leader>Y", [["+Y]], "Copy rest of line to system clipboard")
map("n", "<leader>+", "<C-a>", "Increase number")
map("n", "<leader>-", "<C-x>", "Decrease number")
map("n", "<leader>j", "*``cgn", "Replace word (. repeats on the next one)")

-- ── Problems (errors and warnings) ───────────────────────────────────────────

-- The message itself shows up next to the line (tiny-inline-diagnostic)
local function jump(count)
  return function()
    vim.diagnostic.jump({ count = count })
  end
end

map("n", "[d", jump(-1), "Previous problem")
map("n", "]d", jump(1), "Next problem")
-- The same without AltGr, for keyboards where [ and ] are hard to reach
map("n", "<F8>", jump(1), "Next problem")
map("n", "<S-F8>", jump(-1), "Previous problem")
map("n", "<leader>dd", vim.diagnostic.open_float, "Show problem under cursor")
map("n", "<leader>q", vim.diagnostic.setloclist, "List problems in this file")
map("n", "<leader>do", function()
  local on = not vim.diagnostic.is_enabled()
  vim.diagnostic.enable(on)
  vim.notify("Problems " .. (on and "shown" or "hidden"))
end, "Show / hide problems")

-- ── Toggles and sessions ─────────────────────────────────────────────────────

map("n", "<leader>lw", "<cmd>set wrap!<CR>", "Toggle line wrapping")
map("n", "<leader>ss", "<cmd>mksession! .session.vim<CR>", "Save session")
map("n", "<leader>sl", "<cmd>source .session.vim<CR>", "Load session")
map("n", "<leader>p", function()
  require("core.projects").pick()
end, "Open project")

-- ── Terminal ─────────────────────────────────────────────────────────────────

map({ "n", "t" }, "<F4>", function()
  require("core.terminal").toggle()
end, "Toggle terminal")
map("t", "<Esc><Esc>", "<C-\\><C-n>", "Leave terminal typing mode")
map("n", "<leader>gg", function()
  require("core.terminal").lazygit()
end, "Git overview (lazygit)")

-- ── ASCII art and LeetCode helpers ───────────────────────────────────────────

-- "<Esc>" first, so the '< and '> marks point at the current selection
map("x", "<leader>av", "<Esc><cmd>lua require('core.ascii_vec').convert()<CR>", "ASCII art to std::vector<std::string>")
map("x", "<leader>ac", "<Esc><cmd>lua require('core.ascii_color').convert()<CR>", "Colorize ASCII art vector")

-- `!lc 42` + Enter inserts LeetCode problem 42. Any other Enter goes to
-- autopairs, which has map_cr = false so it doesn't map the key a second time.
map("i", "<CR>", function()
  local num = vim.api.nvim_get_current_line():match("^%s*!lc%s+(%d+)%s*$")
  if num then
    vim.schedule(function()
      require("core.leetcode").expand(num)
    end)
    return vim.keycode("<Esc>")
  end
  local ok, autopairs = pcall(require, "nvim-autopairs")
  return ok and autopairs.autopairs_cr() or vim.keycode("<CR>")
end, "New line", { expr = true, replace_keycodes = false })
