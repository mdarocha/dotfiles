vim.diagnostic.config({
    float = { border = "rounded" },
})

local hover_method = "textDocument/hover"
local details_namespace = vim.api.nvim_create_namespace("lsp_details")
local severity_highlights = {
    [vim.diagnostic.severity.ERROR] = "DiagnosticFloatingError",
    [vim.diagnostic.severity.WARN] = "DiagnosticFloatingWarn",
    [vim.diagnostic.severity.INFO] = "DiagnosticFloatingInfo",
    [vim.diagnostic.severity.HINT] = "DiagnosticFloatingHint",
}

local function show_line_diagnostics()
    vim.diagnostic.open_float({ scope = "line", header = "", focusable = true })
end

local function line_diagnostics(bufnr, lnum)
    local diagnostics = vim.tbl_filter(function(diagnostic)
        return diagnostic.lnum <= lnum and lnum <= (diagnostic.end_lnum or diagnostic.lnum)
    end, vim.diagnostic.get(bufnr))
    table.sort(diagnostics, function(a, b)
        return a.severity < b.severity
    end)
    return diagnostics
end

local function hover_lines(results)
    local lines = {}
    for _, response in pairs(results) do
        local contents = response.result and response.result.contents
        local markdown = contents and vim.lsp.util.convert_input_to_markdown_lines(contents) or {}
        if contents and contents.kind == vim.lsp.protocol.MarkupKind.PlainText then
            table.insert(markdown, 1, "```")
            table.insert(markdown, "```")
        end

        if #markdown > 0 then
            if #lines > 0 then
                table.insert(lines, "---")
            end
            vim.list_extend(lines, markdown)
        end
    end
    return lines
end

-- Both share one float: a second LSP float would close the first.
-- Diagnostic lines skip blanks so markdown normalization keeps their row offsets for highlighting.
local function show_hover_with_diagnostics(bufnr, cursor, diagnostics, results)
    if vim.api.nvim_get_current_buf() ~= bufnr or not vim.deep_equal(vim.api.nvim_win_get_cursor(0), cursor) then
        return
    end

    local hover = hover_lines(results)
    if #hover == 0 then
        show_line_diagnostics()
        return
    end

    local lines, highlights = {}, {}
    for _, diagnostic in ipairs(diagnostics) do
        local first_row = #lines
        local message = diagnostic.source and ("%s (%s)"):format(diagnostic.message, diagnostic.source)
            or diagnostic.message
        for _, line in ipairs(vim.split(message, "\n")) do
            if line:match("%S") then
                table.insert(lines, line)
            end
        end
        table.insert(highlights, { first_row, #lines, severity_highlights[diagnostic.severity] })
    end
    table.insert(lines, "---")
    vim.list_extend(lines, hover)

    local float_buf = vim.lsp.util.open_floating_preview(lines, "markdown", { focus_id = hover_method })
    vim.api.nvim_buf_clear_namespace(float_buf, details_namespace, 0, -1)
    for _, highlight in ipairs(highlights) do
        local first_row, end_row, group = unpack(highlight)
        vim.api.nvim_buf_set_extmark(float_buf, details_namespace, first_row, 0, {
            end_row = end_row,
            hl_group = group,
            priority = vim.hl.priorities.user,
        })
    end
end

-- K shows the line's diagnostics above the LSP hover; clean lines retain the built-in hover.
local function show_lsp_details()
    local bufnr = vim.api.nvim_get_current_buf()
    local cursor = vim.api.nvim_win_get_cursor(0)
    local diagnostics = line_diagnostics(bufnr, cursor[1] - 1)
    if #diagnostics == 0 then
        vim.lsp.buf.hover()
        return
    end

    if #vim.lsp.get_clients({ bufnr = bufnr, method = hover_method }) == 0 then
        show_line_diagnostics()
        return
    end

    vim.lsp.buf_request_all(bufnr, hover_method, function(client)
        return vim.lsp.util.make_position_params(0, client.offset_encoding)
    end, function(results)
        show_hover_with_diagnostics(bufnr, cursor, diagnostics, results)
    end)
end

for _, key in ipairs({ "K", "<C-k>" }) do
    vim.keymap.set("n", key, show_lsp_details, { desc = "Diagnostics and hover" })
end
-- Falls back to the digraph key when no attached server offers signature help.
vim.keymap.set("i", "<C-k>", function()
    if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/signatureHelp" }) == 0 then
        return "<C-k>"
    end
    vim.lsp.buf.signature_help()
    return ""
end, { expr = true, desc = "Signature help" })

-- LSP messages keep their server name; DEBUG logs stay below Fidget's INFO filter.
local message_levels = {
    [vim.lsp.protocol.MessageType.Error] = vim.log.levels.ERROR,
    [vim.lsp.protocol.MessageType.Warning] = vim.log.levels.WARN,
    [vim.lsp.protocol.MessageType.Info] = vim.log.levels.INFO,
    [vim.lsp.protocol.MessageType.Log] = vim.log.levels.DEBUG,
}

vim.lsp.handlers["window/showMessage"] = function(_, params, ctx)
    local client = vim.lsp.get_client_by_id(ctx.client_id)
    require("fidget").notify(params.message, message_levels[params.type] or vim.log.levels.INFO, {
        group = client and client.name or "LSP",
    })
end

-- Pyright reads the interpreter path once at startup.
vim.api.nvim_create_autocmd("User", {
    pattern = "VenvSelectPostActivate",
    callback = function()
        vim.cmd("lsp restart pyright")
    end,
})
