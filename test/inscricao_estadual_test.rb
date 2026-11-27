# frozen_string_literal: true

require_relative "test_helper"
require "nfce/inscricao_estadual"

class NfceInscricaoEstadualTest < Minitest::Test
  def test_valida_exemplo_oficial_df
    assert Nfce::InscricaoEstadual.valida?("0730000100109")
  end

  def test_aceita_prefixo_08_com_mesmos_digitos_verificadores
    assert Nfce::InscricaoEstadual.valida?("0830000100172")
  end

  def test_recusa_prefixo_formato_e_digitos_invalidos
    refute Nfce::InscricaoEstadual.valida?("0630000100100")
    refute Nfce::InscricaoEstadual.valida?("0730000100108")
    refute Nfce::InscricaoEstadual.valida?("073000010010")
    refute Nfce::InscricaoEstadual.valida?(nil)
  end
end
