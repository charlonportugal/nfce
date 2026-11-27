# frozen_string_literal: true

module Nfce
  # Composes the 44-digit NF-e/NFC-e access key and its modulo-11 check digit.
  module Chave
    module_function

    def gerar(cuf:, emitida_em:, cnpj:, modelo:, serie:, numero:, tp_emis:, codigo_numerico:)
      mes_brasilia = emitida_em.to_time.getlocal("-03:00").strftime("%y%m")
      campos = [
        campo(cuf, 2), mes_brasilia, campo(cnpj, 14), campo(modelo, 2),
        campo(serie, 3), campo(numero, 9), campo(tp_emis, 1), campo(codigo_numerico, 8)
      ]
      chave43 = campos.join
      chave43 + digito(chave43)
    end

    def digito(chave43)
      raise ArgumentError, "chave deve ter 43 dígitos" unless chave43.is_a?(String) && chave43.match?(/\A[0-9]{43}\z/)

      soma = chave43.reverse.each_char.with_index.sum { |algarismo, indice| algarismo.to_i * (2 + indice % 8) }
      resto = soma % 11
      ((resto < 2) ? 0 : 11 - resto).to_s
    end

    def campo(valor, tamanho)
      texto = valor.to_s
      unless texto.match?(/\A[0-9]{1,#{tamanho}}\z/)
        raise ArgumentError,
          "campo da chave deve ter até #{tamanho} dígitos"
      end

      texto.rjust(tamanho, "0")
    end
    private_class_method :campo
  end
end
