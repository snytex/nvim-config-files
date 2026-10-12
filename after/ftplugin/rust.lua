-- options.lua adds "-" to 'iskeyword' globally, which in Rust glues
-- `x-1`, `a->b` and `n-len` into one word: w/*/ciw jump too far and the
-- buffer completion source offers junk like "n-len".
vim.opt_local.iskeyword:remove("-")
