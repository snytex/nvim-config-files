return { -- Current scope (function / class / namespace) in the winbar, follows the cursor
	dir = "~/nvim-plugins/scopebar.nvim",
	event = "BufReadPost",
	config = function()
		require("scopebar").setup()
	end,
}
