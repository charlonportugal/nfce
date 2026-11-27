# frozen_string_literal: true

require_relative "test_helper"
require "base64"

class SignerTest < Minitest::Test
  DS = {"ds" => "http://www.w3.org/2000/09/xmldsig#"}.freeze
  NFE = "http://www.portalfiscal.inf.br/nfe"

  def setup
    @certificado = Nfce::Certificado.new(pfx: NfceTestCertificate.pfx, senha: "teste")
    @signer = Nfce::Signer.new(@certificado)
  end

  def xml
    '<NFe xmlns="http://www.portalfiscal.inf.br/nfe"><infNFe Id="NFe123"><ide><tpAmb>2</tpAmb><tpEmis>1</tpEmis></ide></infNFe></NFe>'
  end

  def verificar_assinatura(xml_assinado, node: "infNFe")
    doc = Nokogiri::XML(xml_assinado) { |config| config.strict.nonet }
    target = doc.at_xpath("//*[local-name()='#{node}']")
    signature = target.parent.at_xpath("ds:Signature", DS)
    reference = signature.at_xpath("ds:SignedInfo/ds:Reference", DS)
    assert_equal "##{target["Id"]}", reference["URI"]
    digest = Base64.strict_encode64(OpenSSL::Digest::SHA1.digest(target.canonicalize(Nokogiri::XML::XML_C14N_1_0)))
    assert_equal digest, reference.at_xpath("ds:DigestValue", DS).text
    info = signature.at_xpath("ds:SignedInfo", DS)
    signature_value = Base64.strict_decode64(signature.at_xpath("ds:SignatureValue", DS).text)
    assert @certificado.certificate.public_key.verify(OpenSSL::Digest.new("SHA1"), signature_value,
      info.canonicalize(Nokogiri::XML::XML_C14N_1_0))
    doc
  end

  def test_assinatura_verifica_com_a_chave_publica
    doc = verificar_assinatura(@signer.sign(xml, node: "infNFe"))
    assert_equal %w[infNFe Signature], doc.root.element_children.map(&:name)
    assert_equal Base64.strict_encode64(@certificado.certificate.to_der),
      doc.at_xpath("//ds:X509Certificate", DS).text
    assert_nil doc.at_xpath("//ds:Signature", DS).namespace.prefix
  end

  def test_assinatura_usa_c14n_e_sha1
    doc = Nokogiri::XML(@signer.sign(xml, node: "infNFe"))
    assert_equal ["http://www.w3.org/TR/2001/REC-xml-c14n-20010315"], doc.xpath("//ds:CanonicalizationMethod/@Algorithm", DS).map(&:value)
    assert_equal ["http://www.w3.org/2000/09/xmldsig#rsa-sha1"], doc.xpath("//ds:SignatureMethod/@Algorithm", DS).map(&:value)
    assert_equal ["http://www.w3.org/2000/09/xmldsig#sha1"], doc.xpath("//ds:DigestMethod/@Algorithm", DS).map(&:value)
    assert_equal ["http://www.w3.org/2000/09/xmldsig#enveloped-signature", "http://www.w3.org/TR/2001/REC-xml-c14n-20010315"],
      doc.xpath("//ds:Transform/@Algorithm", DS).map(&:value)
  end

  def test_signer_remove_brancos_de_xml_formatado
    formatted = Nokogiri::XML(xml).to_xml
    assert formatted.match?(/>\s+</)
    signed = @signer.sign(formatted, node: "infNFe")
    refute signed.match?(/>\s+</)
    refute signed.start_with?("<?xml")
    verificar_assinatura(signed)
  end

  def test_recusa_brancos_remanescentes_no_no_assinado
    fragment = xml.sub('<infNFe Id="NFe123">', '<infNFe Id="NFe123" xml:space="preserve"> ').sub("</infNFe>", " </infNFe>")
    assert_raises(Nfce::Error) { @signer.sign(fragment, node: "infNFe") }
  end

  def test_assinatura_de_evento_e_inutilizacao
    {"infEvento" => "evento", "infInut" => "inutNFe"}.each do |node, parent|
      fragment = "<#{parent} xmlns=\"#{NFE}\"><#{node} Id=\"ID123\"><x>valor</x></#{node}></#{parent}>"
      doc = verificar_assinatura(@signer.sign(fragment, node: node), node: node)
      assert_equal [node, "Signature"], doc.root.element_children.map(&:name)
    end
  end

  def test_recusa_no_ausente_id_ausente_e_id_duplicado
    assert_raises(ArgumentError) { @signer.sign(xml, node: "outro") }
    assert_raises(Nfce::Error) { @signer.sign(xml, node: "infEvento") }
    assert_raises(Nfce::Error) { @signer.sign(xml.sub(' Id="NFe123"', ""), node: "infNFe") }
    assert_raises(Nfce::Error) { @signer.sign(xml.sub("</NFe>", '<outro Id="NFe123"/></NFe>'), node: "infNFe") }
  end

  def test_recusa_pai_sem_namespace_nfe
    {"infNFe" => "NFe", "infEvento" => "evento", "infInut" => "inutNFe"}.each do |node, parent|
      ["", ' xmlns="urn:outro"'].each do |namespace|
        fragment = "<#{parent}#{namespace}><n:#{node} xmlns:n=\"#{NFE}\" Id=\"ID123\"><n:x>valor</n:x></n:#{node}></#{parent}>"
        assert_raises(Nfce::Error) { @signer.sign(fragment, node: node) }
      end
    end
  end

  def test_preserva_espacos_comentarios_e_namespace_herdado
    fragment = '<NFe xmlns="http://www.portalfiscal.inf.br/nfe" xmlns:extra="urn:extra"><infNFe Id="NFe123"> antes <extra:x a="1"/><!-- comentário --> depois </infNFe></NFe>'
    signed = @signer.sign(fragment, node: "infNFe")
    assert signed.include?("<!-- comentário -->")
    assert signed.include?(" antes ")
    verificar_assinatura(signed)
  end

  def test_alterar_conteudo_invalida_digest
    doc = Nokogiri::XML(@signer.sign(xml, node: "infNFe"))
    doc.at_xpath("//*[local-name()='tpAmb']").content = "1"
    target = doc.at_xpath("//*[local-name()='infNFe']")
    digest = Base64.strict_encode64(OpenSSL::Digest::SHA1.digest(target.canonicalize(Nokogiri::XML::XML_C14N_1_0)))
    refute_equal digest, doc.at_xpath("//ds:DigestValue", DS).text
  end
end
