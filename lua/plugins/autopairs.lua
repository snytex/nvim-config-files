return {
	"windwp/nvim-autopairs",
	event = "InsertEnter",
	dependencies = { "hrsh7th/nvim-cmp" },
	config = function()
		local autopairs = require("nvim-autopairs")

		-- autopairs also turns itself off while v:count is set. It needs that for
		-- `2o` and `3i`, which repeat the insert on <Esc> and would nest the pairs,
		-- but it also catches counts that don't repeat anything, so `c2w`, `3cc` or
		-- `<C-o>2j` left you with no pairs. The check has no option and v:count is
		-- read-only, so hide it from the handlers in those cases. Has to wrap them
		-- before setup() because that's what binds them to keys.
		local repeats_insert = false
		vim.api.nvim_create_autocmd("ModeChanged", {
			group = vim.api.nvim_create_augroup("AutopairsCount", { clear = true }),
			pattern = "*:i",
			callback = function()
				local from = vim.v.event.old_mode
				if not from:match("^ni") then -- `<C-o>` coming back to the same insert
					repeats_insert = from == "n" and vim.v.count > 0
				end
			end,
		})

		local vim_v = vim.v
		local no_count = setmetatable({ count = 0 }, { __index = vim_v, __newindex = vim_v })
		for _, name in ipairs({ "autopairs_map", "autopairs_insert", "autopairs_cr", "autopairs_bs" }) do
			local handler = autopairs[name]
			autopairs[name] = function(...)
				if repeats_insert then
					return handler(...)
				end
				vim.v = no_count
				local ok, result = pcall(handler, ...)
				vim.v = vim_v
				if not ok then
					error(result, 0)
				end
				return result
			end
		end

		autopairs.setup({
			check_ts = true, -- Enable treesitter
			disable_in_macro = false, -- Recording a macro shouldn't kill pairs
			map_cr = false, -- CR is handled manually in core/keymaps.lua
			ts_config = {
				lua = { "string" }, -- Don't add pairs in lua string treesitter nodes
				javascript = { "template_string" },
				java = false, -- Don't check treesitter on java
			},
		})

		-- Always type over a closing bracket that's next to the cursor. By default
		-- that only happens if the whole line balances, so `outer(inner(x|), [] {`
		-- or a "(" in a string made `)` insert a new bracket instead.
		local cond = require("nvim-autopairs.conds")
		for _, bracket in ipairs({ "(", "[", "{" }) do
			for _, rule in ipairs(autopairs.get_rules(bracket)) do
				rule.move_cond = { cond.move_right() }
			end
		end

		-- Make autopairs work with nvim-cmp
		local cmp_autopairs = require("nvim-autopairs.completion.cmp")
		local cmp = require("cmp")
		cmp.event:on("confirm_done", cmp_autopairs.on_confirm_done())
	end,
}
