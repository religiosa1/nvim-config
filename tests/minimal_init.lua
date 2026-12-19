-- Bare init for specs: only this config's lua/ and plenary, no user config or plugins.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local plenary = vim.fn.stdpath("data") .. "/lazy/plenary.nvim"
vim.opt.rtp:prepend { root, plenary }
vim.cmd.runtime("plugin/plenary.vim")
