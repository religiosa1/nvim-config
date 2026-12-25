-- Configuration for OpenSCAD files.

vim.api.nvim_create_autocmd("FileType", {
  pattern = "openscad",
  callback = function(ev)
    vim.keymap.set("n", "<localleader>r", function()
      local run = require("util.run")
      run.file(ev.buf, { "openscad" }, run.detached)
    end, { buffer = ev.buf, desc = "Open current file in OpenSCAD" })
  end,
})

return {}
