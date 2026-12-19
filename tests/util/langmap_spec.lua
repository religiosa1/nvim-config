local langmap = require("util.langmap")

local RU_LANGMAP = "Ё~,ё`,ЙQ,йq,ЦW,цw,УE,уe,КR,кr,ЕT,еt,НY,нy,ГU,гu,ШI,шi,ЩO,щo,ЗP,зp,Х{,х[,Ъ},ъ],"
  .. "ФA,фa,ЫS,ыs,ВD,вd,АF,аf,ПG,пg,РH,рh,ОJ,оj,ЛK,лk,ДL,дl,Ж:,ж\\;,Э\",э'"
  .. "ЯZ,яz,ЧX,чx,СC,сc,МV,мv,ИB,иb,ТN,тn,ЬM,ьm,Б<,б\\,,Ю>,ю."

describe("langmap", function()
  local original_langmap

  before_each(function()
    original_langmap = vim.o.langmap
    vim.o.langmap = RU_LANGMAP
  end)

  after_each(function()
    vim.o.langmap = original_langmap
  end)

  describe("to_latin", function()
    it("maps langmapped chars back to latin", function()
      assert.are.equal("w", langmap.to_latin("ц"))
      assert.are.equal("Q", langmap.to_latin("Й"))
      assert.are.equal("~", langmap.to_latin("Ё"))
    end)

    it("handles escaped chars from langmap", function()
      assert.are.equal(";", langmap.to_latin("ж"))
      assert.are.equal(",", langmap.to_latin("б"))
    end)

    it("returns nil for chars missing from langmap", function()
      assert.is_nil(langmap.to_latin("w"))
      assert.is_nil(langmap.to_latin("1"))
    end)

    it("supports pairs without commas between them", function()
      vim.o.langmap = "ФAфa"
      assert.are.equal("A", langmap.to_latin("Ф"))
      assert.are.equal("a", langmap.to_latin("ф"))
    end)

    it("picks up langmap option changes", function()
      vim.o.langmap = "ФA"
      assert.are.equal("A", langmap.to_latin("Ф"))
      vim.o.langmap = "ФB"
      assert.are.equal("B", langmap.to_latin("Ф"))
    end)

    it("errors on unsupported 'abc;xyz' form", function()
      vim.o.langmap = "фыв;asd"
      assert.has_error(function()
        langmap.to_latin("ф")
      end)
    end)
  end)
end)
