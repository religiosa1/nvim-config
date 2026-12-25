-- :!cmd / :w !cmd output goes to an editable scratch split instead of noice's
-- read-only view (noice forces nomodifiable and re-renders over edits)
local ShellOutput = require("util.shell_output")

local output_text = ""
local new_command = true

return {
  "folke/noice.nvim",
  opts = function(_, opts)
    opts.routes = opts.routes or {}
    table.insert(opts.routes, 1, {
      filter = { event = "msg_show", kind = { "shell_out", "shell_err" } },
      opts = { skip = true },
    })

    vim.api.nvim_create_autocmd("CmdlineLeave", {
      pattern = ":",
      callback = function()
        if not vim.v.event.abort and vim.fn.getcmdline():find("!") then
          new_command = true
        end
      end,
    })

    local ui_opts = { ext_messages = true, ext_cmdline = true }
    vim.ui_attach(vim.api.nvim_create_namespace("shell_output"), ui_opts, function(event, kind, content, ...)
      -- output already lives in the split; skip nvim's post-shell getchar prompt
      if event == "cmdline_show" and select(2, ...) == "Press any key to continue" then
        vim.api.nvim_input("<Esc>")
        return
      end
      if event ~= "msg_show" or (kind ~= "shell_out" and kind ~= "shell_err") then
        return
      end
      if new_command then
        output_text, new_command = "", false
      end
      -- output may arrive in several chunks, split mid-line
      for _, chunk in ipairs(content) do
        output_text = output_text .. chunk[2]
      end
      vim.schedule(function()
        ShellOutput.show(output_text)
      end)
    end)
  end,
}
