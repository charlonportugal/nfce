# frozen_string_literal: true

require "bigdecimal"

module Nfce
  # Decimal formatting, half-up monetary rounding, and proportional discounts.
  module Valores
    module_function

    def dinheiro(valor)
      decimal(valor).round(2, BigDecimal::ROUND_HALF_UP)
    end

    def formatar_dinheiro(valor)
      formatar_casas(dinheiro(valor).to_s("F"), 2, 2)
    end

    def produto(quantidade, valor_unitario)
      dinheiro(decimal(quantidade) * decimal(valor_unitario))
    end

    def quantidade(valor)
      decimal(valor).round(4, BigDecimal::ROUND_HALF_UP).to_s("F").then { |s| formatar_casas(s, 4, 4) }
    end

    def unitario(valor)
      decimal(valor).round(10, BigDecimal::ROUND_HALF_UP).to_s("F").then { |s| formatar_casas(s, 2, 10) }
    end

    def ratear_desconto(total, valores_linhas)
      desconto = centavos(total)
      linhas = valores_linhas.map { |valor| centavos(valor) }
      validar_rateio!(desconto, linhas.sum)
      return Array.new(linhas.size) { BigDecimal(0) } if desconto.zero?

      cotas_em_centavos(desconto, linhas).map { |cota| BigDecimal(cota.to_s) / 100 }
    end

    def cotas_em_centavos(desconto, linhas)
      cotas = linhas.map { |valor| desconto * valor / linhas.sum }
      distribuir_sobra!(cotas, desconto - cotas.sum, linhas)
      cotas
    end
    private_class_method :cotas_em_centavos

    def centavos(valor)
      (dinheiro(valor) * 100).to_i
    end
    private_class_method :centavos

    def validar_rateio!(desconto, total)
      if desconto.negative? || desconto > total
        raise ArgumentError, "desconto deve estar entre zero e o total dos produtos"
      end
      raise ArgumentError, "produtos devem somar valor positivo" if total.zero? && desconto.positive?
    end
    private_class_method :validar_rateio!

    def distribuir_sobra!(cotas, sobra, linhas)
      indices = linhas.each_index.sort_by { |indice| [-linhas[indice], indice] }
      sobra.times { |indice| cotas[indices[indice]] += 1 }
    end
    private_class_method :distribuir_sobra!

    def decimal(valor)
      BigDecimal(valor.to_s)
    end
    private_class_method :decimal

    def formatar_casas(texto, minimo, maximo)
      inteiro, fracao = texto.split(".", 2)
      fracao = (fracao || "").ljust(minimo, "0")
      fracao = fracao.sub(/0+\z/, "").ljust(minimo, "0")
      "#{inteiro}.#{fracao[0, maximo]}"
    end
    private_class_method :formatar_casas
  end
end
