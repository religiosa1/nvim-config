-- Octo comes from the LazyVim util.octo extra (lazyvim.json); this only tweaks it.
-- PR review: picker is snacks (auto-picked by the extra), review threads/reactions/merge via :Octo.
return {
  "pwntester/octo.nvim",
  optional = true,
  init = function()
    -- Octo only binds its own named actions, so extra panel keys go on the buffer here
    vim.api.nvim_create_autocmd("FileType", {
      pattern = "octo_panel",
      group = vim.api.nvim_create_augroup("octo_panel_keys", { clear = true }),
      callback = function(ev)
        vim.keymap.set("n", "L", function()
          require("octo.mappings").select_entry()
          local layout = require("octo.reviews").get_current_layout()
          if layout then
            layout.file_panel:focus()
          end
        end, { buffer = ev.buf, desc = "Show file diff, keep focus" })
      end,
    })
  end,
  opts = {
    -- The extra turns it on, but the gh token lacks read:project, so Octo errors on every start
    default_to_projects_v2 = false,
  },
}
