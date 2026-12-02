# frozen_string_literal: true

require "nokogiri"
require_relative "soap"

module Nfce
  module Inutilizacao
    def self.xml(cnpj:, serie:, numero_inicial:, numero_final:, justificativa:, ano:, ambiente:, modelo: 65)
      just = justificativa.to_s.tr("‘’“”", %q(''"")).gsub(/[–—]/, "-").gsub(/[[:space:]]+/, " ").strip
      raise ArgumentError, "Justificativa deve ter de 15 a 255 caracteres" unless just.length.between?(15, 255)
      raise ArgumentError, "CNPJ inválido" unless cnpj.to_s.match?(/\A[0-9A-Z]{12}\d{2}\z/)
      year = Integer(ano.to_s, 10) % 100
      first = Integer(numero_inicial.to_s, 10)
      last = Integer(numero_final.to_s, 10)
      series = Integer(serie.to_s, 10)
      raise ArgumentError, "Faixa inválida" unless first.positive? && last >= first
      raise ArgumentError, "Modelo deve ser 55 ou 65" unless [55, 65].include?(modelo)
      id = format("ID53%02d%s%02d%03d%09d%09d", year, cnpj, modelo, series, first, last)
      Nokogiri::XML::Builder.new do |xml|
        xml.inutNFe(xmlns: Soap::NFE, versao: "4.00") do
          xml.infInut(Id: id) do
            xml.tpAmb (ambiente == :producao) ? "1" : "2"
            xml.xServ "INUTILIZAR"
            xml.cUF "53"
            xml.ano format("%02d", year)
            xml.CNPJ cnpj
            xml.mod modelo.to_s
            xml.serie series
            xml.nNFIni first
            xml.nNFFin last
            xml.xJust just
          end
        end
      end.to_xml(save_with: Soap::SAVE).strip
    end
  end
end
