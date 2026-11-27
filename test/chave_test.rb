# frozen_string_literal: true

require_relative "test_helper"
require "nfce/chave"

class NfceChaveTest < Minitest::Test
  # MOC, Manual de Orientação do Contribuinte, seção 5.4.1: soma 644, DV 5.
  def test_chave_dv_modulo_11
    assert_equal "5", Nfce::Chave.digito("5206043300991100250655012000000780026730161")
  end

  def test_chave_dv_resto_0_ou_1_vira_0
    assert_equal "0", Nfce::Chave.digito("0" * 43)
    assert_equal "0", Nfce::Chave.digito("#{"0" * 42}6")
  end

  def test_gerar_formata_campos_e_mes_de_brasilia
    chave = Nfce::Chave.gerar(
      cuf: 53, emitida_em: Time.utc(2026, 12, 1, 2, 30), cnpj: "12345678000195",
      modelo: 65, serie: 1, numero: 42, tp_emis: 1, codigo_numerico: "12345678"
    )

    assert_equal "5326111234567800019565001000000042112345678", chave[0, 43]
    assert_equal 44, chave.length
    assert_equal Nfce::Chave.digito(chave[0, 43]), chave[-1]
  end

  def test_digito_recusa_chave_sem_43_algarismos
    assert_raises(ArgumentError) { Nfce::Chave.digito("123") }
    assert_raises(ArgumentError) { Nfce::Chave.digito("a" * 43) }
  end
end
