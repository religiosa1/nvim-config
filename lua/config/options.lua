-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here
vim.opt.relativenumber = true
vim.opt.list = true
vim.opt.listchars = {
  space = "·",
  tab = "-->",
  trail = "·",
}
vim.opt.cc = "80,120,140"

-- setting terminal tab title
vim.opt.title = true
-- the most important part to avoid confusion -- when launching in just
-- directory (without a filename provided -- aka Scratch buffer), we're
-- displaying cwd folder name, which is most likely the project name
if vim.fn.argc() == 0 then
  vim.opt.titlestring = vim.fn.fnamemodify(vim.fn.getcwd(), ":t") .. " - Nvim"
end
-- Langmap for russian keybindings
vim.opt.langmap = "Ё~,ё`,ЙQ,йq,ЦW,цw,УE,уe,КR,кr,ЕT,еt,НY,нy,ГU,гu,ШI,шi,ЩO,щo,ЗP,зp,Х{,х[,Ъ},ъ],"
  .. "ФA,фa,ЫS,ыs,ВD,вd,АF,аf,ПG,пg,РH,рh,ОJ,оj,ЛK,лk,ДL,дl,Ж:,ж\\;,Э\",э',"
  .. "ЯZ,яz,ЧX,чx,СC,сc,МV,мv,ИB,иb,ТN,тn,ЬM,ьm,Б<,б\\,,Ю>,ю."

vim.cmd("cnoreabbrev й q")
vim.cmd("cnoreabbrev ц w")
vim.cmd("cnoreabbrev у e")
vim.cmd("cnoreabbrev k r")

vim.api.nvim_create_user_command("SudoWrite", function()
  require("util.sudo").write()
end, { desc = "Write current file with sudo" })
-- classic `w!!` sudo save; expands only when it's the whole command line
vim.cmd([[cnoreabbrev <expr> w!! getcmdtype() == ':' && getcmdline() == 'w!!' ? 'SudoWrite' : 'w!!']])

-- ty instead of pyright: understands PEP 723 script deps via uv
-- don't forget to install it with Mason or mise
vim.g.lazyvim_python_lsp = "ty"

-- TypeScript 7 native LSP (`tsc --lsp`) instead of vtsls; needs TS 7+ in the project or on $PATH
-- FIXME: disabled: TS 7.0.2 inferred projects get `types: []` and the LSP can't override that
-- (`js/ts.implicitProjectConfig` not wired yet), so files outside every tsconfig lose @types (e.g. jest globals)
-- vim.g.lazyvim_ts_lsp = "tsc"
