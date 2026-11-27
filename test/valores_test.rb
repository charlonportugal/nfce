# frozen_string_literal: true

require_relative "test_helper"
require "nfce/valores"

class NfceValoresTest < Minitest::Test
  def test_dinheiro_arredonda_metade_para_cima_em_centavos
    assert_equal BigDecimal("1.01"), Nfce::Valores.dinheiro("1.005")
    assert_equal BigDecimal("49.28"), Nfce::Valores.produto("1.235", "39.90")
  end

  def test_formatar_dinheiro_arredonda_e_mantem_duas_casas_para_xml
    assert_equal "1.01", Nfce::Valores.formatar_dinheiro("1.005")
    assert_equal "0.00", Nfce::Valores.formatar_dinheiro("0")
    assert_equal "12.30", Nfce::Valores.formatar_dinheiro(BigDecimal("12.3"))
  end

  def test_quantidade_e_unitario_formatam_para_xml
    assert_equal "1.2350", Nfce::Valores.quantidade("1.235")
    assert_equal "39.90", Nfce::Valores.unitario("39.9")
    assert_equal "0.1234567891", Nfce::Valores.unitario("0.1234567891")
    assert_equal "0.1234567891", Nfce::Valores.unitario("0.12345678906")
  end

  def test_ratear_desconto_soma_exata_e_desempata_pela_primeira_linha
    assert_equal %w[0.34 0.33 0.33].map { |v| BigDecimal(v) },
      Nfce::Valores.ratear_desconto("1.00", %w[10.00 10.00 10.00])
  end

  def test_ratear_desconto_entrega_sobra_a_maior_linha
    assert_equal %w[0.16 0.33 0.51].map { |v| BigDecimal(v) },
      Nfce::Valores.ratear_desconto("1.00", %w[10.00 20.00 30.00])
  end

  def test_ratear_desconto_recusa_total_acima_dos_produtos
    assert_raises(ArgumentError) { Nfce::Valores.ratear_desconto("10.01", ["10.00"]) }
  end
end
