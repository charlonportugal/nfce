# frozen_string_literal: true

require "nokogiri"
require "time"
require_relative "soap"

module Nfce
  module Evento
    def self.cancelamento(chave:, protocolo:, cnpj:, justificativa:, quando:, ambiente:)
      just = justificativa.to_s.tr("‘’“”", %q(''"")).gsub(/[–—]/, "-").gsub(/[[:space:]]+/, " ").strip
      raise ArgumentError, "Justificativa deve ter de 15 a 255 caracteres" unless just.length.between?(15, 255)
      raise ArgumentError, "Chave inválida" unless chave.to_s.match?(/\A\d{44}\z/)
      raise ArgumentError, "CNPJ inválido" unless cnpj.to_s.match?(/\A[0-9A-Z]{12}\d{2}\z/)

      Nokogiri::XML::Builder.new do |xml|
        xml.envEvento(xmlns: Soap::NFE, versao: "1.00") do
          xml.idLote "#{Time.now.to_i}#{rand(1000)}"[0, 15]
          xml.evento(versao: "1.00") do
            xml.infEvento(Id: "ID110111#{chave}01") do
              xml.cOrgao "53"
              xml.tpAmb (ambiente == :producao) ? "1" : "2"
              xml.CNPJ cnpj
              xml.chNFe chave
              xml.dhEvento quando.getlocal("-03:00").iso8601
              xml.tpEvento "110111"
              xml.nSeqEvento "1"
              xml.verEvento "1.00"
              xml.detEvento(versao: "1.00") do
                xml.descEvento "Cancelamento"
                xml.nProt protocolo
                xml.xJust just
              end
            end
          end
        end
      end.to_xml(save_with: Soap::SAVE).strip
    end
  end
end
