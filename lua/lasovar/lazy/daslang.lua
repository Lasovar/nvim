-- Parser and highlight queries shipped with daslang itself
local function setup_treesitter()
    local exe = vim.fn.exepath("daslang")
    if exe == "" then
        return false
    end
    -- <root>/bin/daslang -> <root>/tree-sitter-daslang
    local root = vim.fs.dirname(vim.fs.dirname(vim.uv.fs_realpath(exe) or exe))
    local dir = vim.fs.joinpath(root, "tree-sitter-daslang")
    for _, ext in ipairs({ "so", "dylib", "dll" }) do
        local parser = vim.fs.joinpath(dir, "daslang." .. ext)
        if vim.uv.fs_stat(parser) then
            if not pcall(vim.treesitter.language.add, "daslang", { path = parser }) then
                return false
            end
            local file = io.open(vim.fs.joinpath(dir, "queries", "highlights.scm"))
            if file then
                vim.treesitter.query.set("daslang", "highlights", file:read("*a"))
                file:close()
            end
            return true
        end
    end
    return false
end

return {
    "Lasovar/daScript-plugin",
    branch = "completion-ranking",
    build = "npm install && npm run compile",
    dev = false,
    lazy = false,
    config = function(plugin)
        vim.filetype.add({ extension = { das = "daslang" } })

        local has_parser = setup_treesitter()
        vim.api.nvim_create_autocmd("FileType", {
            pattern = "daslang",
            callback = function(args)
                vim.bo[args.buf].commentstring = "// %s"
                if has_parser then
                    vim.treesitter.start(args.buf, "daslang")
                end
            end,
        })

        -- uses `daslang` from PATH
        vim.lsp.config("dascript", {
            cmd = { "node", vim.fs.joinpath(plugin.dir, "server", "out", "server.js"), "--stdio" },
            filetypes = { "daslang" },
            root_markers = { ".git" },
        })
        vim.lsp.enable("dascript")

        -- Neovim hides inlay hints by default
        vim.api.nvim_create_autocmd("LspAttach", {
            callback = function(ev)
                local client = vim.lsp.get_client_by_id(ev.data.client_id)
                if client and client.name == "dascript" then
                    vim.lsp.inlay_hint.enable(true, { bufnr = ev.buf })
                end
            end,
        })
    end,
}
