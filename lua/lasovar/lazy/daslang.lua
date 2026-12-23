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

-- "dascript.*" settings from the project's .vscode/settings.json, the same ones VSCode uses
local function project_settings(root)
    local path = root and vim.fs.joinpath(root, ".vscode", "settings.json")
    if not path or not vim.uv.fs_stat(path) then
        return nil
    end
    if not table.concat(vim.fn.readfile(path), "\n"):find('"dascript.', 1, true) then
        return nil
    end
    -- the file chooses which compiler is run: open it and run `:trust` once
    local text = vim.secure.read(path)
    if type(text) ~= "string" then
        return nil
    end
    text = ("\n" .. text):gsub("(%s)//[^\n]*", "%1") -- comments
    text = text:gsub(",(%s*[}%]])", "%1") -- trailing commas
    local ok, json = pcall(vim.json.decode, text)
    if not ok then
        vim.notify("Can't read " .. path .. ": " .. json, vim.log.levels.WARN)
        return nil
    end
    local res = {}
    for key, value in pairs(json) do
        local keys = vim.split(key, ".", { plain = true })
        if table.remove(keys, 1) == "dascript" and #keys > 0 then
            local last = table.remove(keys)
            local target = res
            for _, k in ipairs(keys) do
                target[k] = target[k] or {}
                target = target[k]
            end
            target[last] = value
        end
    end
    return res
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

        -- uses `daslang` from PATH, unless the project has its own settings
        vim.lsp.config("dascript", {
            cmd = { "node", vim.fs.joinpath(plugin.dir, "server", "out", "server.js"), "--stdio" },
            filetypes = { "daslang" },
            settings = { dascript = {} },
            -- the nearest folder with .vscode/settings.json or .git
            root_dir = function(bufnr, on_dir)
                on_dir(vim.fs.root(bufnr, function(name, path)
                    return name == ".git"
                        or (name == ".vscode" and vim.uv.fs_stat(vim.fs.joinpath(path, name, "settings.json")) ~= nil)
                end))
            end,
            before_init = function(_, config)
                config.settings.dascript = project_settings(config.root_dir) or {}
            end,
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

