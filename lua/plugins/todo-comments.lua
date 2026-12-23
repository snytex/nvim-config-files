-- Highlights TODO / FIXME / HACK / WARN / PERF / NOTE / TEST in comments.
-- :TodoTelescope lists them across the project.
return {
	"folke/todo-comments.nvim",
	event = { "BufReadPost", "BufNewFile" },
	dependencies = { "nvim-lua/plenary.nvim" },
	opts = {
		signs = false, -- keep the sign column for gitsigns/diagnostics
	},
}
