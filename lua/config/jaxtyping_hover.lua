local M = {}
local request_id = 0

-- Read loaded buffers first so unsaved annotations also appear in hover.
local function source_for(uri)
	if not uri:match("^file:") then
		return
	end
	local path = vim.uri_to_fname(uri)
	local buf = vim.fn.bufnr(path)
	local lines = buf ~= -1 and vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_buf_get_lines(buf, 0, -1, false)
		or vim.fn.readfile(path)
	return table.concat(lines, "\n"), lines
end

local function signature_at(location, encoding)
	local uri = location.targetUri or location.uri
	local range = location.targetSelectionRange or location.range
	local source, lines = source_for(uri)
	if not source or not range then
		return
	end
	local pos = range.start
	local col = vim.str_byteindex(lines[pos.line + 1] or "", encoding, pos.character, false)
	local parser = vim.treesitter.get_string_parser(source, "python")
	local tree = parser:parse()[1]
	local node = tree:root():named_descendant_for_range(pos.line, col, pos.line, col)
	while node and node:type() ~= "function_definition" do
		node = node:parent()
	end
	if not node then
		return
	end
	-- A variable inside a function must not inherit the enclosing signature.
	local name = node:field("name")[1]
	if not name or not vim.treesitter.is_in_node_range(name, pos.line, col) then
		return
	end
	for child in node:iter_children() do
		if child:type() == ":" then
			local signature = source:sub(select(3, node:start()) + 1, select(3, child:end_()))
			-- Quoted generic arguments include jaxtyping's shape strings.
			if signature:match("%[[^%]]*[\"']") then
				local _, indent = node:start()
				return signature:gsub("\n" .. string.rep(" ", indent), "\n")
			end
			return
		end
	end
end

---Python hover with the original shape annotations beside the LSP documentation.
---Requires the Python Tree-sitter parser; falls back to normal hover on failure.
function M.hover()
	request_id = request_id + 1
	local id = request_id
	local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
	local cursor = vim.api.nvim_win_get_cursor(win)
	local tick = vim.api.nvim_buf_get_changedtick(buf)
	local function current()
		return id == request_id
			and vim.api.nvim_get_current_win() == win
			and vim.api.nvim_get_current_buf() == buf
			and vim.api.nvim_buf_get_changedtick(buf) == tick
			and vim.deep_equal(vim.api.nvim_win_get_cursor(win), cursor)
	end
	local function params(client)
		return vim.lsp.util.make_position_params(win, client.offset_encoding)
	end

	vim.lsp.buf_request_all(buf, "textDocument/definition", params, function(results)
		if not current() then
			return
		end
		local signatures, seen = {}, {}
		for client_id, response in pairs(results) do
			local client = vim.lsp.get_client_by_id(client_id)
			local locations = response.result or {}
			if locations.uri then
				locations = { locations }
			end
			for _, location in ipairs(locations) do
				-- Missing files/parsers and malformed definitions must not break K.
				local ok, signature = pcall(signature_at, location, client and client.offset_encoding or "utf-16")
				if ok and signature and not seen[signature] then
					seen[signature] = true
					vim.list_extend(signatures, { "```python" })
					vim.list_extend(signatures, vim.split(signature, "\n"))
					table.insert(signatures, "```")
				end
			end
		end
		if #signatures == 0 then
			vim.lsp.buf.hover()
			return
		end

		vim.lsp.buf_request_all(buf, "textDocument/hover", params, function(hovers)
			if not current() then
				return
			end
			local contents = { "**Source annotations (jaxtyping)**", "" }
			vim.list_extend(contents, signatures)
			for _, response in pairs(hovers) do
				if response.result and response.result.contents then
					table.insert(contents, "---")
					vim.list_extend(contents, vim.lsp.util.convert_input_to_markdown_lines(response.result.contents))
				end
			end
			vim.lsp.util.open_floating_preview(contents, "markdown", {
				focus_id = "textDocument/hover",
				border = "rounded",
			})
		end)
	end)
end

return M
