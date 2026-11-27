# frozen_string_literal: true

require_relative "test_helper"
require "pdf-reader"
require "rqrcode"
require "stringio"

class DanfceTest < Minitest::Test
  # Records the rectangles painted on the page (the QR Code modules).
  class RectangleReceiver
    attr_reader :rectangles

    def initialize
      @rectangles = []
    end

    def append_rectangle(x, y, width, height)
      @rectangles << [x, y, width, height]
    end
  end

  def fixture(nome) = File.read(File.expand_path("fixtures/#{nome}", __dir__))

  def render(nome = "nfeproc_autorizada.xml") = Nfce::Danfce.new(fixture(nome)).render

  def pagina(pdf) = PDF::Reader.new(StringIO.new(pdf)).pages.first

  def texto(pdf) = PDF::Reader.new(StringIO.new(pdf)).pages.map(&:text).join(" ").gsub(/\s+/, " ")

  def test_protocolo_de_outra_chave_gera_error
    doc = Nokogiri::XML(fixture("nfeproc_autorizada.xml"))
    doc.at_xpath("//n:infProt/n:chNFe", Nfce::Danfce::NS).content = "53261112345678000195650010000000021123456780"
    error = assert_raises(Nfce::Error) { Nfce::Danfce.new(doc.to_xml) }
    assert_match(/chave/i, error.message)
  end

  def test_pdf_80mm
    pdf = render
    assert pdf.start_with?("%PDF")
    leitor = PDF::Reader.new(StringIO.new(pdf))
    assert_equal 1, leitor.page_count
    _, _, largura, altura = leitor.pages.first.attributes[:MediaBox]
    assert_in_delta 226.77, largura, 0.01
    assert_operator altura, :>, 400
  end

  def test_altura_acompanha_conteudo
    xml = fixture("nfeproc_autorizada.xml")
    det = xml[%r{<det nItem="3">.*?</det>}m]
    maior = xml.sub(det, det + (4..12).map { |n| det.sub('nItem="3"', %(nItem="#{n}")) }.join)
    altura = ->(pdf) { pagina(pdf).attributes[:MediaBox][3] }
    assert_operator altura.call(Nfce::Danfce.new(maior).render), :>, altura.call(render) + 150
  end

  def test_texto_obrigatorio
    texto = texto(render)
    [
      "Mercadinho Exemplo Comércio de Alimentos Ltda",
      "CNPJ: 12.345.678/0001-95",
      "IE: 0730000100109",
      "SCLN 102 Bloco A, 15, Loja 3, Asa Norte, BRASILIA - DF, CEP 70722-510",
      "Documento Auxiliar da Nota Fiscal de Consumidor Eletrônica",
      "000123 Café torrado e moído tradicional 500 g", "2 UN x 18,90 37,80",
      "000456 Queijo minas frescal", "1,535 KG x 39,90 61,25",
      "Jogo de tabuleiro Exemplo", "pintadas à mão", "1 UN x 249,90 249,90",
      "Qtde. total de itens 3", "Valor total R$ 348,95", "Desconto R$ 25,00", "Valor a Pagar R$ 323,95",
      "FORMA PAGAMENTO VALOR PAGO R$", "Pix 200,00", "Dinheiro 150,00", "Troco R$ 26,05",
      "Consulte pela Chave de Acesso em www.fazenda.df.gov.br/nfce/consulta",
      "5326 1112 3456 7800 0195 6500 1000 0012 3414 8151 6232",
      "CONSUMIDOR NÃO IDENTIFICADO",
      "NFC-e nº 000001234 Série 001 26/11/2026 14:32:10",
      "Protocolo de autorização: 353260000123456",
      "Data de autorização: 26/11/2026 14:32:12",
      "Tributos totais incidentes (Lei Federal 12.741/2012): R$ 20,94"
    ].each { |esperado| assert_includes texto, esperado }
    refute_includes texto, "HOMOLOGAÇÃO"
  end

  def test_homologacao_tem_aviso_sem_valor_fiscal
    texto = texto(render("nfeproc_homologacao.xml"))
    assert_includes texto, "EMITIDA EM AMBIENTE DE HOMOLOGAÇÃO – SEM VALOR FISCAL"
    assert_operator texto.index("SEM VALOR FISCAL"), :<, texto.index("Documento Auxiliar") + 100
    assert_includes texto, "NFC-e nº 000000017"
  end

  def test_consumidor_identificado_e_horario_local
    texto = texto(render("nfeproc_consumidor_cpf.xml"))
    assert_includes texto, "CONSUMIDOR CPF: 529.982.247-25"
    assert_includes texto, "Maria da Silva"
    refute_includes texto, "NÃO IDENTIFICADO"
    assert_includes texto, "Data de autorização: 26/11/2026 14:32:12"
  end

  def test_sem_tributos_nao_imprime_lei_12741
    xml = fixture("nfeproc_autorizada.xml").gsub(%r{<vTotTrib>[^<]*</vTotTrib>}, "")
    refute_includes texto(Nfce::Danfce.new(xml).render), "12.741"
  end

  def test_qrcode_presente
    danfce = Nfce::Danfce.new(fixture("nfeproc_autorizada.xml"))
    url = "http://www.fazenda.df.gov.br/nfce/qrcode?p=53261112345678000195650010000012341481516232|3|1"
    assert_equal url, danfce.qr_code_url
    pdf = danfce.render
    modulos = RQRCode::QRCode.new(url, level: :m).modules
    corridas = modulos.sum { |linha| linha.chunk_while { |a, b| a == b }.count(&:first) }
    receptor = RectangleReceiver.new
    pagina(pdf).walk(receptor)
    assert_equal corridas, receptor.rectangles.size

    xs = receptor.rectangles.flat_map { |x, _, w, _| [x, x + w] }
    ys = receptor.rectangles.flat_map { |_, y, _, h| [y, y + h] }
    lado = xs.max - xs.min
    assert_in_delta lado, ys.max - ys.min, 0.5
    assert_operator lado, :>=, 22 * 72 / 25.4
    assert_in_delta 226.77 / 2, (xs.min + xs.max) / 2, 0.5
  end

  def test_rejeita_xml_sem_protocolo
    xml = fixture("nfeproc_autorizada.xml").sub(%r{<protNFe.*</protNFe>}m, "")
    assert_raises(Nfce::Error) { Nfce::Danfce.new(xml) }
  end

  def test_aceita_so_protocolo_autorizado
    xml = fixture("nfeproc_autorizada.xml")
    %w[110 301 302 204].each do |status|
      erro = assert_raises(Nfce::Error) { Nfce::Danfce.new(xml.sub("<cStat>100</cStat>", "<cStat>#{status}</cStat>")) }
      assert_includes erro.message, status
    end
    assert_raises(Nfce::Error) { Nfce::Danfce.new(xml.sub("<cStat>100</cStat>", "")) }
    assert_includes texto(Nfce::Danfce.new(xml.sub("<cStat>100</cStat>", "<cStat>150</cStat>")).render), "Protocolo de autorização"
  end

  def test_rejeita_campos_obrigatorios_ausentes_ou_invalidos
    xml = fixture("nfeproc_autorizada.xml")
    [
      xml.sub(/ Id="NFe\d{44}"/, ""),
      xml.sub(/ Id="NFe\d{44}"/, ' Id="NFe123"'),
      xml.sub(%r{<nNF>\d+</nNF>}, ""),
      xml.sub(%r{<serie>\d+</serie>}, ""),
      xml.sub(%r{<dhEmi>[^<]+</dhEmi>}, ""),
      xml.sub(%r{<dhEmi>[^<]+</dhEmi>}, "<dhEmi>ontem</dhEmi>"),
      xml.sub(%r{<dhRecbto>[^<]+</dhRecbto>}, "<dhRecbto>2026-13-45</dhRecbto>"),
      xml.sub(%r{<dhRecbto>[^<]+</dhRecbto>}, ""),
      "<nfeProc"
    ].each do |quebrado|
      assert_raises(Nfce::Error) { Nfce::Danfce.new(quebrado) }
    end
    assert_raises(Nfce::Error) { Nfce::Danfce.new(xml.sub("<vPag>200.00</vPag>", "<vPag>abc</vPag>")).render }
  end

  def test_forma_de_pagamento_sem_rotulo_confirmado_usa_xpag_ou_outros
    xml = fixture("nfeproc_autorizada.xml")
      .sub("<tPag>17</tPag>", "<tPag>05</tPag><xPag>Crediário da casa</xPag>")
      .sub("<tPag>01</tPag>", "<tPag>02</tPag>")
    texto = texto(Nfce::Danfce.new(xml).render)
    assert_includes texto, "Crediário da casa 200,00"
    assert_includes texto, "Outros 150,00"
    refute_includes texto, "Cheque"
  end

  def test_caracteres_especiais_saem_literais
    xml = fixture("nfeproc_autorizada.xml")
      .sub("<xProd>Queijo minas frescal</xProd>", "<xProd>A &amp; B &lt;b&gt;neg&lt;/b&gt; &lt;i&gt;x ç</xProd>")
    assert_includes texto(Nfce::Danfce.new(xml).render), "000456 A & B <b>neg</b> <i>x ç"
  end
end
