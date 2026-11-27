# frozen_string_literal: true

require_relative "test_helper"

class InutilizacaoTest < Minitest::Test
  CNPJ = "12345678000195"
  JUSTIFICATIVA = "Falha na sequencia"

  def test_zeros_a_esquerda_sao_decimais_no_id_e_no_xml
    document = xml(serie: "010", numero_inicial: "000000010", numero_final: "000000011", ano: "0026")

    assert_equal "ID53261234567800019565010000000010000000011", value(document, "infInut/@Id")
    assert_equal "26", value(document, "infInut/ano")
    assert_equal "10", value(document, "infInut/serie")
    assert_equal "10", value(document, "infInut/nNFIni")
    assert_equal "11", value(document, "infInut/nNFFin")
  end

  def test_08_em_todos_os_campos_numericos_e_decimal
    document = xml(serie: "08", numero_inicial: "08", numero_final: "09", ano: "08")

    assert_equal "ID53081234567800019565008000000008000000009", value(document, "infInut/@Id")
    assert_equal "08", value(document, "infInut/ano")
    assert_equal "8", value(document, "infInut/serie")
    assert_equal "8", value(document, "infInut/nNFIni")
    assert_equal "9", value(document, "infInut/nNFFin")
  end

  private

  def xml(serie:, numero_inicial:, numero_final:, ano:)
    result = Nfce::Inutilizacao.xml(cnpj: CNPJ, serie: serie, numero_inicial: numero_inicial,
      numero_final: numero_final, justificativa: JUSTIFICATIVA, ano: ano, ambiente: :homologacao)
    Nokogiri::XML(result)
  end

  def value(document, path)
    parts = path.split("/")
    xpath = "//*[local-name()='#{parts.shift}']"
    parts.each { |part| xpath += part.start_with?("@") ? "/#{part}" : "/*[local-name()='#{part}']" }
    document.at_xpath(xpath)&.text
  end
end
