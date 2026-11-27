# frozen_string_literal: true

require "base64"
require "nokogiri"
require "openssl"
require_relative "error"

module Nfce
  class Signer
    DS = "http://www.w3.org/2000/09/xmldsig#"
    NFE = "http://www.portalfiscal.inf.br/nfe"
    NS = {"ds" => DS}.freeze
    C14N = "http://www.w3.org/TR/2001/REC-xml-c14n-20010315"
    NODES = {"infNFe" => "NFe", "infEvento" => "evento", "infInut" => "inutNFe"}.freeze

    def initialize(certificado)
      @certificado = certificado
    end

    def sign(xml, node:)
      parent_name = NODES.fetch(node) { raise ArgumentError, "Nó de assinatura não suportado: #{node.inspect}" }
      doc = Nokogiri::XML(xml) { |config| config.strict.nonet.noblanks }
      targets = doc.xpath("//*[local-name()='#{node}']")
      raise Error, "#{node} ausente ou duplicado" unless targets.size == 1
      target = targets.first
      unless target.parent.name == parent_name && target.parent.namespace&.href == NFE
        raise Error, "#{node} fora de #{parent_name} no namespace NF-e"
      end
      id = target["Id"]
      raise Error, "#{node} sem Id" if id.nil? || id.empty?
      raise Error, "Id de assinatura duplicado" unless doc.xpath("//*[@Id]").count { |element| element["Id"] == id } == 1
      if target.xpath(".//text()").any? { |text| text.content.match?(/\A[\x20\t\r\n]+\z/) }
        raise Error, "#{node} contém espaços em branco entre tags"
      end

      target.parent.xpath("ds:Signature", NS).remove
      digest = Base64.strict_encode64(OpenSSL::Digest::SHA1.digest(canonicalize(target)))
      signature = Nokogiri::XML::Builder.new do |builder|
        builder.Signature(xmlns: DS) do
          builder.SignedInfo do
            builder.CanonicalizationMethod(Algorithm: C14N)
            builder.SignatureMethod(Algorithm: "#{DS}rsa-sha1")
            builder.Reference(URI: "##{id}") do
              builder.Transforms do
                builder.Transform(Algorithm: "#{DS}enveloped-signature")
                builder.Transform(Algorithm: C14N)
              end
              builder.DigestMethod(Algorithm: "#{DS}sha1")
              builder.DigestValue(digest)
            end
          end
          builder.SignatureValue
          builder.KeyInfo do
            builder.X509Data { builder.X509Certificate(Base64.strict_encode64(@certificado.certificate.to_der)) }
          end
        end
      end.doc.root
      target.parent.add_child(signature)
      signature = target.parent.at_xpath("ds:Signature", NS)
      signed_info = signature.at_xpath("ds:SignedInfo", NS)
      signature.at_xpath("ds:SignatureValue", NS).content = Base64.strict_encode64(
        @certificado.key.sign(OpenSSL::Digest.new("SHA1"), canonicalize(signed_info))
      )
      doc.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML | Nokogiri::XML::Node::SaveOptions::NO_DECLARATION)
    rescue Nokogiri::XML::SyntaxError
      raise Error, "XML inválido para assinatura"
    end

    private

    def canonicalize(node)
      node.canonicalize(Nokogiri::XML::XML_C14N_1_0, nil, false)
    end
  end
end
