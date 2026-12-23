vim.g.mapleader = " "

local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.mouse = "a"

-- Forward remote yanks to the local terminal clipboard over SSH.
if vim.env.SSH_CONNECTION or vim.env.SSH_TTY then
	local osc52 = require("vim.ui.clipboard.osc52")
	local copied = { {}, "v" }
	local function copy(lines, regtype)
		copied = { vim.deepcopy(lines), regtype }
		osc52.copy("+")(lines)
	end
	local function paste()
		-- Clipboard queries are unsupported by many terminals and can time out.
		return { vim.deepcopy(copied[1]), copied[2] }
	end
	vim.g.clipboard = {
		name = "OSC 52 (SSH)",
		copy = { ["+"] = copy, ["*"] = copy },
		paste = { ["+"] = paste, ["*"] = paste },
		cache_enabled = 0,
	}
end
opt.clipboard = "unnamedplus"

opt.tabstop = 4
opt.softtabstop = 4
opt.shiftwidth = 4
opt.expandtab = true

opt.wrap = false

opt.swapfile = false
opt.backup = false
opt.undofile = true

opt.hlsearch = false
opt.incsearch = true
opt.ignorecase = true
opt.smartindent = true

opt.scrolloff = 8
opt.updatetime = 250
