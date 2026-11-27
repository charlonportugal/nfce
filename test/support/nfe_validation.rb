# frozen_string_literal: true

module NfeValidation
  # Apenas estrutura: nenhum destes nós assina ou autentica a nota.
  def validar_nota(nota)
    doc = Nokogiri::XML(nota.to_xml)
    chave = nota.chave
    doc.root.add_child(<<~XML)
      <infNFeSupl xmlns="http://www.portalfiscal.inf.br/nfe"><qrCode>https://example.org/nfce?p=#{chave}|3|2</qrCode><urlChave>www.fazenda.df.gov.br/nfce/consulta</urlChave></infNFeSupl>
    XML
    doc.root.add_child(<<~XML)
      <Signature xmlns="http://www.w3.org/2000/09/xmldsig#"><SignedInfo><CanonicalizationMethod Algorithm="http://www.w3.org/TR/2001/REC-xml-c14n-20010315"/><SignatureMethod Algorithm="http://www.w3.org/2000/09/xmldsig#rsa-sha1"/><Reference URI="#NFe#{chave}"><Transforms><Transform Algorithm="http://www.w3.org/2000/09/xmldsig#enveloped-signature"/><Transform Algorithm="http://www.w3.org/TR/2001/REC-xml-c14n-20010315"/></Transforms><DigestMethod Algorithm="http://www.w3.org/2000/09/xmldsig#sha1"/><DigestValue>#{Base64.strict_encode64("x" * 20)}</DigestValue></Reference></SignedInfo><SignatureValue>#{Base64.strict_encode64("x" * 256)}</SignatureValue><KeyInfo><X509Data><X509Certificate>eA==</X509Certificate></X509Data></KeyInfo></Signature>
    XML
    Nfce::Schema.validate!(doc.to_xml, :nfe)
    [doc, {"n" => "http://www.portalfiscal.inf.br/nfe"}]
  end
end
