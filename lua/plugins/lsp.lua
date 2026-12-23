return {
	"neovim/nvim-lspconfig",
	dependencies = {
		{ "mason-org/mason.nvim", opts = {} },
		"mason-org/mason-lspconfig.nvim",
		"WhoIsSethDaniel/mason-tool-installer.nvim",
		{ "j-hui/fidget.nvim", opts = {} },
	},
	config = function()
		local clangd = require("config.clangd")
		clangd.setup_info_command()

		vim.api.nvim_create_autocmd("LspAttach", {
			group = vim.api.nvim_create_augroup("kickstart-lsp-attach", { clear = true }),
			callback = function(event)
				local map = function(keys, func, desc, mode)
					mode = mode or "n"
					vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = "LSP: " .. desc })
				end

				map("gd", vim.lsp.buf.definition, "[G]oto [D]efinition")
				map("grn", vim.lsp.buf.rename, "[R]e[n]ame the variable under your cursor")
				map("gra", vim.lsp.buf.code_action, "[G]oto Code [A]ction", { "n", "x" })
				map("grD", vim.lsp.buf.declaration, "[G]oto [D]eclaration")

				local client = vim.lsp.get_client_by_id(event.data.client_id)
				if vim.bo[event.buf].filetype == "python" then
					map("K", require("config.jaxtyping_hover").hover, "Hover with jaxtyping shapes")
				end
				if
					client
					and client.name == "pyrefly"
					and client:supports_method("textDocument/inlayHint", event.buf)
				then
					vim.lsp.inlay_hint.enable(true, { bufnr = event.buf })
				end
				if client and client:supports_method("textDocument/documentHighlight", event.buf) then
					local highlight_augroup = vim.api.nvim_create_augroup("kickstart-lsp-highlight", { clear = false })

					vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
						buffer = event.buf,
						group = highlight_augroup,
						callback = vim.lsp.buf.document_highlight,
					})

					vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
						buffer = event.buf,
						group = highlight_augroup,
						callback = vim.lsp.buf.clear_references,
					})

					vim.api.nvim_create_autocmd("LspDetach", {
						group = vim.api.nvim_create_augroup("kickstart-lsp-detach", { clear = true }),
						callback = function(detach_event)
							vim.lsp.buf.clear_references()
							vim.api.nvim_clear_autocmds({
								group = "kickstart-lsp-highlight",
								buffer = detach_event.buf,
							})
						end,
					})
				end

				if client and client.name == "ruff" then
					client.server_capabilities.hoverProvider = false
				end
			end,
		})

		local servers = {
			clangd = clangd.config(),
			nixd = {}, -- Installed through Nix; formatting is handled by Conform.
			pyrefly = {
				init_options = {
					pyrefly = {
						typeCheckingMode = "default",
					},
				},
				settings = {
					python = {
						analysis = {
							inlayHints = {
								variableTypes = true,
								functionReturnTypes = true,
							},
						},
					},
				},
			},
			ruff = {},
			rust_analyzer = {},
			ts_ls = {}, -- or use this plugin: https://github.com/pmizio/typescript-tools.nvim

			-- Special Lua Config, as recommended by neovim help docs
			lua_ls = {
				on_init = function(client)
					if client.workspace_folders then
						local path = client.workspace_folders[1].name
						if
							path ~= vim.fn.stdpath("config")
							and (vim.uv.fs_stat(path .. "/.luarc.json") or vim.uv.fs_stat(path .. "/.luarc.jsonc"))
						then
							return
						end
					end

					client.config.settings.Lua = vim.tbl_deep_extend("force", client.config.settings.Lua, {
						runtime = {
							version = "LuaJIT",
							path = { "lua/?.lua", "lua/?/init.lua" },
						},
						workspace = {
							checkThirdParty = false,
							-- NOTE: this is a lot slower and will cause issues when working on your own configuration.
							--  See https://github.com/neovim/nvim-lspconfig/issues/3189
							library = vim.tbl_extend("force", vim.api.nvim_get_runtime_file("", true), {
								"${3rd}/luv/library",
								"${3rd}/busted/library",
							}),
						},
					})
				end,
				settings = {
					Lua = {},
				},
			},
		}
		local ensure_installed = vim.tbl_filter(function(name)
			return name ~= "nixd" -- Managed by Nix instead of Mason.
		end, vim.tbl_keys(servers))
		vim.list_extend(ensure_installed, {
			-- You can add other tools here that you want Mason to install
			"alejandra",
			"clang-format",
			"stylua",
			"prettier",
			"prettierd",
		})

		require("mason-tool-installer").setup({ ensure_installed = ensure_installed })

		for name, server in pairs(servers) do
			vim.lsp.config(name, server)
			vim.lsp.enable(name)
		end
	end,
}
