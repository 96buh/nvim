return {
	"numToStr/Comment.nvim",
	config = function()
		require("Comment").setup({
			pre_hook = function()
				if vim.bo.filetype == "tex" then
					return "% %s"
				end
			end,
		})
	end,
}
