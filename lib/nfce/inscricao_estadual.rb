# frozen_string_literal: true

module Nfce
  # Validates the 13-digit Distrito Federal state registration number.
  module InscricaoEstadual
    module_function

    def valida?(valor)
      return false unless valor.is_a?(String) && valor.match?(/\A0[78][0-9]{11}\z/)

      primeiro = digito(valor[0, 11], [4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2])
      segundo = digito(valor[0, 12], [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2])
      valor[11].to_i == primeiro && valor[12].to_i == segundo
    end

    def digito(algarismos, pesos)
      soma = algarismos.chars.zip(pesos).sum { |algarismo, peso| algarismo.to_i * peso }
      resultado = 11 - soma % 11
      (resultado >= 10) ? 0 : resultado
    end
    private_class_method :digito
  end
end
