return {
	"windwp/nvim-autopairs",
	event = "InsertEnter",
	dependencies = { "hrsh7th/nvim-cmp" },
	config = function()
		local autopairs = require("nvim-autopairs")
		autopairs.setup({
			check_ts = true, -- Enable treesitter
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
