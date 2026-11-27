# frozen_string_literal: true

require_relative "test_helper"
require "base64"

class QrCodeTest < Minitest::Test
  DS = {"ds" => "http://www.w3.org/2000/09/xmldsig#"}.freeze
  NS = {"n" => "http://www.portalfiscal.inf.br/nfe"}.freeze

  def nota(ambiente: :homologacao)
    Nfce::Nota.new(ambiente: ambiente,
      emitente: {cnpj: "12345678000195", ie: "0730000100109", razao_social: "Loja Teste", logradouro: "Rua Um", numero: "1", bairro: "Centro", cep: "70000000"},
      serie: 1, numero: 1, emitida_em: Time.new(2026, 11, 26, 12, 0, 0, "-03:00"), codigo_numerico: "12345678",
      itens: [{codigo: "1", descricao: "Jogo", ncm: "95049090", cfop: "5102", csosn: "102", unidade: "UN", quantidade: "1", valor_unitario: "10.00"}],
      pagamentos: [{forma: :pix, valor: "10.00"}],
      resp_tec: {cnpj: "12345678000195", contato: "Suporte", email: "suporte@example.org", fone: "6133334444"})
  end

  def signer
    @certificado ||= Nfce::Certificado.new(pfx: NfceTestCertificate.pfx, senha: "teste")
    @signer ||= Nfce::Signer.new(@certificado)
  end

  def signed(n = nota)
    signer.sign(n.to_xml, node: "infNFe")
  end

  def test_qrcode_formato_v3
    n = nota
    assert_equal "http://dec.fazenda.df.gov.br/ConsultarNFCe.aspx?p=#{n.chave}|3|2", Nfce::QrCode.url(signed(n), ambiente: :homologacao)
  end

  def test_qrcode_formato
    n = nota
    url = Nfce::QrCode.url(signed(n), ambiente: :homologacao)
    assert_equal "#{n.chave}|3|2", url.split("?p=", 2).last
  end

  def test_qrcode_v2_hash_vetor_oficial
    chave = "28170800156225000131650110000151341562040824"
    xml = "<NFe xmlns=\"http://www.portalfiscal.inf.br/nfe\"><infNFe Id=\"NFe#{chave}\"><ide><tpAmb>1</tpAmb><tpEmis>1</tpEmis></ide></infNFe></NFe>"
    assert_equal "http://www.fazenda.df.gov.br/nfce/qrcode?p=#{chave}|2|1|1|DC6AE2C2B9A992BE59679AC365E29922DE6B7511",
      Nfce::QrCode.url(xml, ambiente: :producao, csc: {id: "000001", codigo: "SEU-CODIGO-CSC-CONTRIBUINTE-36-CARACTERES"})
  end

  def test_csc_id_com_zeros_a_esquerda_e_decimal
    xml = signed(nota(ambiente: :producao))
    ["000010", "000009"].each do |id|
      url = Nfce::QrCode.url(xml, ambiente: :producao, csc: {id: id, codigo: "CODIGO-TESTE"})
      assert_includes url, "|#{id.to_i}|"
    end
  end

  def test_qrcode_url_homologacao_e_producao
    n = nota(ambiente: :producao)
    assert_equal "http://www.fazenda.df.gov.br/nfce/qrcode?p=#{n.chave}|3|1", Nfce::QrCode.url(signed(n), ambiente: :producao)
  end

  def test_url_recusa_ambiente_diferente_do_xml
    {homologacao: :producao, producao: :homologacao}.each do |ambiente_xml, ambiente_url|
      xml = signed(nota(ambiente: ambiente_xml))
      [nil, {id: 1, codigo: "CODIGO-TESTE"}].each do |csc|
        assert_raises(ArgumentError) { Nfce::QrCode.url(xml, ambiente: ambiente_url, csc: csc) }
      end
    end
  end

  def test_anexar_recusa_ambiente_diferente_do_xml
    {homologacao: :producao, producao: :homologacao}.each do |ambiente_xml, ambiente_url|
      xml = signed(nota(ambiente: ambiente_xml))
      [nil, {id: 1, codigo: "CODIGO-TESTE"}].each do |csc|
        assert_raises(ArgumentError) { Nfce::QrCode.anexar(xml, ambiente: ambiente_url, csc: csc) }
      end
    end
  end

  def test_xml_assinado_com_qrcode_valida_no_xsd
    xml = Nfce::QrCode.anexar(signed, ambiente: :homologacao)
    Nfce::Schema.validate!(xml, :nfe)
    doc = Nokogiri::XML(xml)
    assert_equal %w[infNFe infNFeSupl Signature], doc.root.element_children.map(&:name)
    assert_equal "www.fazenda.df.gov.br/nfce/consulta", doc.at_xpath("//n:urlChave", NS).text
    assert_empty doc.at_xpath("//n:qrCode", NS).children.select(&:cdata?)
  end

  def test_assinatura_sobrevive_ao_anexar_qrcode
    xml = Nfce::QrCode.anexar(signed, ambiente: :homologacao)
    assert_assinatura_valida(xml)
  end

  def test_xml_final_sem_espacos_entre_tags
    xml = Nfce::QrCode.anexar(signed, ambiente: :homologacao)
    refute xml.match?(/>\s+</)
    refute xml.start_with?("<?xml")
    assert_assinatura_valida(xml)
  end

  def assert_assinatura_valida(xml)
    doc = Nokogiri::XML(xml)
    target = doc.at_xpath("//n:infNFe", NS)
    signature = doc.at_xpath("//ds:Signature", DS)
    digest = Base64.strict_encode64(OpenSSL::Digest::SHA1.digest(target.canonicalize(Nokogiri::XML::XML_C14N_1_0)))
    assert_equal digest, signature.at_xpath("ds:SignedInfo/ds:Reference/ds:DigestValue", DS).text
    assert @certificado.certificate.public_key.verify(OpenSSL::Digest.new("SHA1"),
      Base64.strict_decode64(signature.at_xpath("ds:SignatureValue", DS).text),
      signature.at_xpath("ds:SignedInfo", DS).canonicalize(Nokogiri::XML::XML_C14N_1_0))
  end

  def test_v2_anexado_valida_no_xsd_e_preserva_assinatura
    xml = Nfce::QrCode.anexar(signed, ambiente: :homologacao, csc: {id: 1, codigo: "CODIGO-TESTE"})
    Nfce::Schema.validate!(xml, :nfe)
    doc = Nokogiri::XML(xml)
    assert_match(/\|2\|2\|1\|[A-F0-9]{40}\z/, doc.at_xpath("//n:qrCode", NS).text)
    target = doc.at_xpath("//n:infNFe", NS)
    signature = doc.at_xpath("//ds:Signature", DS)
    assert_equal Base64.strict_encode64(OpenSSL::Digest::SHA1.digest(target.canonicalize(Nokogiri::XML::XML_C14N_1_0))),
      signature.at_xpath("ds:SignedInfo/ds:Reference/ds:DigestValue", DS).text
    assert @certificado.certificate.public_key.verify(OpenSSL::Digest.new("SHA1"),
      Base64.strict_decode64(signature.at_xpath("ds:SignatureValue", DS).text),
      signature.at_xpath("ds:SignedInfo", DS).canonicalize(Nokogiri::XML::XML_C14N_1_0))
  end

  def test_anexar_producao
    xml = Nfce::QrCode.anexar(signed(nota(ambiente: :producao)), ambiente: :producao)
    Nfce::Schema.validate!(xml, :nfe)
    doc = Nokogiri::XML(xml)
    assert doc.at_xpath("//n:qrCode", NS).text.start_with?("http://www.fazenda.df.gov.br/nfce/qrcode?p=")
    assert_equal "www.fazenda.df.gov.br/nfce/consulta", doc.at_xpath("//n:urlChave", NS).text
  end

  def test_recusa_contingencia
    xml = signed.sub("<tpEmis>1</tpEmis>", "<tpEmis>9</tpEmis>")
    error = assert_raises(ArgumentError) { Nfce::QrCode.url(xml, ambiente: :homologacao) }
    assert_equal "contingência ainda não suportada", error.message
  end
end
