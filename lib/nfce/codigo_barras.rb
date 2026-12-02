# frozen_string_literal: true

require_relative "error"

module Nfce
  # Code 128 subset C for the DANFE access key (MOC, Anexo II: "código de barras unidimensional padrão CODE-128C").
  # Each digit pair becomes one symbol. The widths table is ISO/IEC 15417 (bar, space, bar, space, bar, space).
  module CodigoBarras
    module_function

    LARGURAS = [
      "212222", "222122", "222221", "121223", "121322", "131222", "122213", "122312", "132212", "221213",
      "221312", "231212", "112232", "122132", "122231", "113222", "123122", "123221", "223211", "221132",
      "221231", "213212", "223112", "312131", "311222", "321122", "321221", "312212", "322112", "322211",
      "212123", "212321", "232121", "111323", "131123", "131321", "112313", "132113", "132311", "211313",
      "231113", "231311", "112133", "112331", "132131", "113123", "113321", "133121", "313121", "211331",
      "231131", "213113", "213311", "213131", "311123", "311321", "331121", "312113", "312311", "332111",
      "314111", "221411", "431111", "111224", "111422", "121124", "121421", "141122", "141221", "112214",
      "112412", "122114", "122411", "142112", "142211", "241211", "221114", "413111", "241112", "134111",
      "111242", "121142", "121241", "114212", "124112", "124211", "411212", "421112", "421211", "212141",
      "214121", "412121", "111143", "111341", "131141", "114113", "114311", "411113", "411311", "113141",
      "114131", "311141", "411131", "211412", "211214", "211232", "2331112"
    ].freeze
    INICIO_C = 105
    PARADA = 106
    ZONA_LIVRE = 10

    # Symbol values: start C, digit pairs, check symbol, stop.
    def simbolos(digitos)
      raise Error, "Code 128C precisa de um número par de dígitos" unless digitos.to_s.match?(/\A(?:\d\d)+\z/)

      dados = digitos.scan(/\d\d/).map(&:to_i)
      verificador = (INICIO_C + dados.each_with_index.sum { |valor, i| valor * (i + 1) }) % 103
      [INICIO_C, *dados, verificador, PARADA]
    end

    # [início, largura] of each bar in modules, after the 10-module quiet zone.
    def barras(digitos)
      posicao = ZONA_LIVRE
      simbolos(digitos).flat_map { |s| LARGURAS.fetch(s).chars.map(&:to_i) }.each_with_index.filter_map do |largura, i|
        barra = [posicao, largura] if i.even?
        posicao += largura
        barra
      end
    end

    def modulos(digitos) = simbolos(digitos).sum { |s| LARGURAS.fetch(s).chars.sum(&:to_i) } + 2 * ZONA_LIVRE
  end
end
