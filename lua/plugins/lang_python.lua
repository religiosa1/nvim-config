-- ty without a root uses nvim's cwd as its workspace and silently skips
-- diagnostics for files outside it (e.g. standalone scripts in ~/.local/bin),
-- so fall back to the file's own directory.
return {
  "neovim/nvim-lspconfig",
  opts = {
    servers = {
      ty = {
        root_dir = function(bufnr, on_dir)
          local markers = { "ty.toml", "pyproject.toml", "setup.py", "setup.cfg", "requirements.txt", ".git" }
          on_dir(vim.fs.root(bufnr, markers) or vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr)))
        end,
      },
    },
  },
}
