# frozen_string_literal: true

require "nokogiri"

module Nfce
  module Soap
    NFE = "http://www.portalfiscal.inf.br/nfe"
    SOAP = "http://www.w3.org/2003/05/soap-envelope"
    SAVE = Nokogiri::XML::Node::SaveOptions::AS_XML | Nokogiri::XML::Node::SaveOptions::NO_DECLARATION

    def self.compact(xml)
      doc = Nokogiri::XML(xml) { |config| config.strict.nonet.noblanks }
      doc.xpath("//text()[normalize-space(.)='']").remove
      doc.to_xml(save_with: SAVE).strip
    end

    # A Distribuição DF-e põe o nfeDadosMsg dentro do elemento da operação (wrapper: "nfeDistDFeInteresse").
    def self.envelope(payload, service, wrapper: nil)
      namespace = "#{NFE}/wsdl/#{service}"
      message = %(<nfeDadosMsg xmlns="#{namespace}">#{compact(payload)}</nfeDadosMsg>)
      message = %(<#{wrapper} xmlns="#{namespace}">#{message}</#{wrapper}>) if wrapper
      %(<soap:Envelope xmlns:soap="#{SOAP}"><soap:Body>#{message}</soap:Body></soap:Envelope>)
    end

    def self.parse(body)
      doc = Nokogiri::XML(body) { |config| config.strict.nonet }
      return nil unless doc.root&.name == "Envelope" && doc.root.namespace&.href == SOAP
      return nil if doc.at_xpath("//soap:Fault", "soap" => SOAP)

      doc
    rescue Nokogiri::XML::SyntaxError
      nil
    end

    # Texto do soap:Fault (motivo do servidor), curto, para o log de quem chama; nil sem Fault.
    def self.fault(body)
      doc = Nokogiri::XML(body) { |config| config.nonet }
      text = doc.at_xpath("//*[local-name()='Fault']//*[local-name()='Text' or local-name()='faultstring']")&.text
      text&.gsub(/\s+/, " ")&.strip&.slice(0, 200)
    rescue Nokogiri::XML::SyntaxError
      nil
    end

    def self.find(node, name)
      node&.at_xpath(".//*[local-name()='#{name}']")
    end

    def self.text(node, name)
      find(node, name)&.text
    end

    def self.fragment(node)
      return unless node

      xml = node.to_xml(save_with: SAVE)
      namespace = node.namespace
      if namespace && namespace.prefix.nil? && !xml.match?(/\A<[^>]+\sxmlns=/)
        xml = xml.sub(/\A<([^\s>]+)/, %(<\\1 xmlns="#{namespace.href}"))
      end
      xml
    end
  end
end
