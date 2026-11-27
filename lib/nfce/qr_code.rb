# frozen_string_literal: true

require "nokogiri"
require "openssl"
require_relative "error"

module Nfce
  module QrCode
    NFE = "http://www.portalfiscal.inf.br/nfe"
    DS = "http://www.w3.org/2000/09/xmldsig#"
    URLS = {
      homologacao: "http://dec.fazenda.df.gov.br/ConsultarNFCe.aspx",
      producao: "http://www.fazenda.df.gov.br/nfce/qrcode"
    }.freeze
    URL_CHAVE = "www.fazenda.df.gov.br/nfce/consulta"

    def self.url(xml_assinado, ambiente:, csc: nil)
      doc = Nokogiri::XML(xml_assinado) { |config| config.strict.nonet }
      target = doc.at_xpath("//n:infNFe", "n" => NFE)
      raise Error, "infNFe ausente" unless target
      id = target["Id"]
      raise Error, "Id da NFC-e inválido" unless id&.match?(/\ANFe\d{44}\z/)
      tp_emis = target.at_xpath("n:ide/n:tpEmis", "n" => NFE)&.text
      raise ArgumentError, "contingência ainda não suportada" unless tp_emis == "1"
      tp_amb = target.at_xpath("n:ide/n:tpAmb", "n" => NFE)&.text
      raise Error, "tpAmb inválido" unless %w[1 2].include?(tp_amb)
      base = URLS.fetch(ambiente) { raise ArgumentError, "Ambiente inválido: #{ambiente.inspect}" }
      raise ArgumentError, "Ambiente não corresponde ao tpAmb da NFC-e" unless tp_amb == ((ambiente == :producao) ? "1" : "2")
      chave = id.delete_prefix("NFe")
      if csc
        csc_id = Integer(csc.fetch(:id).to_s, 10)
        raise ArgumentError, "Id do CSC inválido" unless csc_id.positive?
        payload = "#{chave}|2|#{tp_amb}|#{csc_id}"
        hash = OpenSSL::Digest::SHA1.hexdigest(payload + csc.fetch(:codigo).to_s).upcase
        "#{base}?p=#{payload}|#{hash}"
      else
        "#{base}?p=#{chave}|3|#{tp_amb}"
      end
    end

    def self.anexar(xml_assinado, ambiente:, csc: nil)
      qr_url = url(xml_assinado, ambiente: ambiente, csc: csc)
      doc = Nokogiri::XML(xml_assinado) { |config| config.strict.nonet }
      root = doc.root
      raise Error, "NFe ausente" unless root&.name == "NFe" && root.namespace&.href == NFE
      signature = root.at_xpath("ds:Signature", "ds" => DS)
      raise Error, "Signature ausente" unless signature
      supplement = Nokogiri::XML::Node.new("infNFeSupl", doc)
      supplement.namespace = root.namespace
      qr = Nokogiri::XML::Node.new("qrCode", doc)
      qr.namespace = root.namespace
      qr.content = qr_url
      supplement.add_child(qr)
      url_chave = Nokogiri::XML::Node.new("urlChave", doc)
      url_chave.namespace = root.namespace
      url_chave.content = URL_CHAVE
      supplement.add_child(url_chave)
      signature.add_previous_sibling(supplement)
      doc.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML | Nokogiri::XML::Node::SaveOptions::NO_DECLARATION)
    end
  end
end
