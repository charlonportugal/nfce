# frozen_string_literal: true

require_relative "test_helper"
require "bigdecimal"
require "base64"
require_relative "support/nfe_validation"

class NotaTest < Minitest::Test
  include NfeValidation

  def dados
    {ambiente: :homologacao, emitente: {cnpj: "12345678000195", ie: "0730000100109", razao_social: "Loja Teste", nome_fantasia: "Loja", logradouro: "Rua Um", numero: "1", complemento: "Sala 2", bairro: "Centro", cep: "70000000", telefone: "6133334444"}, serie: 1, numero: 1, emitida_em: Time.new(2026, 11, 26, 12, 0, 0, "-03:00"), codigo_numerico: "12345678", itens: [item, item(codigo: "2", csosn: "500", cfop: "5405", cest: "2805900")], pagamentos: [{forma: :pix, valor: "20.00"}], resp_tec: {cnpj: "12345678000195", contato: "Suporte", email: "suporte@example.org", fone: "6133334444"}}
  end

  def item(**kw)
    {codigo: "1", descricao: "Jogo & diversão", ncm: "95049090", cfop: "5102", csosn: "102", unidade: "UN", quantidade: "1", valor_unitario: "10.00"}.merge(kw)
  end

  def nota(**kw)
    Nfce::Nota.new(**dados.merge(kw))
  end

  def xml(**kw)
    n = nota(**kw)
    doc, = validar_nota(n)
    doc.remove_namespaces!
    doc
  end

  def rejeita(texto, **kw)
    e = assert_raises(Nfce::Nota::Invalid) { nota(**kw) }
    assert_includes e.erros.join("\n"), texto
    assert_kind_of Nfce::Error, e
  end

  def test_emitida_em_nil_gera_invalid
    rejeita("Data de emissão", emitida_em: nil)
  end

  def test_nota_xml_valida_no_xsd
    n = nota
    doc, ns = validar_nota(n)
    assert_equal "NFe#{n.chave}", doc.at_xpath("//n:infNFe", ns)["Id"]
    assert_equal 2, doc.xpath("//n:det", ns).size
    refute_match(/Signature|infNFeSupl/, n.to_xml)
    assert n.totais.values.all? { |v| v.is_a?(BigDecimal) }
  end

  def test_to_xml_compacto_sem_declaracao
    result = nota.to_xml
    refute result.start_with?("<?xml")
    refute result.match?(/>\s+</)
  end

  def test_ide_df
    doc = xml
    {cUF: "53", cMunFG: "5300108", mod: "65", tpImp: "4", indFinal: "1", indPres: "1", tpEmis: "1", tpAmb: "2", indIntermed: "0", finNFe: "1", tpNF: "1", idDest: "1", procEmi: "0", natOp: "VENDA", verProc: "nfce-#{Nfce::VERSION}"}.each { |k, v| assert_equal v, doc.at_xpath("//ide/#{k}").text }
    assert_equal "9", doc.at_xpath("//transp/modFrete").text
    assert_equal "1", doc.at_xpath("//emit/CRT").text
    assert_equal "meu-app", xml(ver_proc: "meu-app").at_xpath("//verProc").text
  end

  def test_homologacao_troca_nome_do_primeiro_item
    doc = xml(comprador: {cpf: "52998224725", nome: "Cliente"})
    assert_equal "NOTA FISCAL EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL", doc.at_xpath("//det[1]/prod/xProd").text
    assert_equal "Jogo & diversão", doc.at_xpath("//det[2]/prod/xProd").text
    assert_equal "NF-E EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL", doc.at_xpath("//dest/xNome").text
    doc = xml(ambiente: :producao, comprador: {cpf: "52998224725", nome: "Cliente"})
    assert_equal "Jogo & diversão", doc.at_xpath("//xProd").text
    assert_equal "Cliente", doc.at_xpath("//dest/xNome").text
  end

  def test_dhemi_brasilia
    n = nota(emitida_em: Time.utc(2026, 12, 1, 2, 30))
    doc, ns = validar_nota(n)
    assert_equal "2026-11-30T23:30:00-03:00", doc.at_xpath("//n:dhEmi", ns).text
    assert_equal "2611", n.chave[2, 4]
  end

  def test_mesmo_codigo_numerico_mesma_chave
    assert_equal nota.chave, nota.chave
    assert_equal "12345678", nota.codigo_numerico
    n = nota(codigo_numerico: nil)
    assert_match(/\A\d{8}\z/, n.codigo_numerico)
    refute_equal "00000001", n.codigo_numerico
    validar_nota(n)
  end

  def test_quantidade_kg_tres_casas
    doc = xml(itens: [item(quantidade: "1.235", valor_unitario: "39.90", unidade: "KG")], pagamentos: [{forma: :pix, valor: "49.28"}])
    assert_equal "1.2350", doc.at_xpath("//qCom").text
    assert_equal "49.28", doc.at_xpath("//prod/vProd").text
  end

  def test_desconto_rateado_soma_exata
    doc = xml(itens: [item, item, item], desconto: "1.00", pagamentos: [{forma: :pix, valor: "29"}])
    assert_equal ["0.34", "0.33", "0.33"], doc.xpath("//prod/vDesc").map(&:text)
    assert_equal "29.00", doc.at_xpath("//vNF").text
  end

  def test_troco
    doc = xml(itens: [item(valor_unitario: "29")], pagamentos: [{forma: :dinheiro, valor: "50"}])
    assert_equal "21.00", doc.at_xpath("//vTroco").text
  end

  def test_pagamento_menor_que_total_recusa
    rejeita("Pagamento menor que o total", pagamentos: [{forma: :pix, valor: "19"}])
  end

  def test_troco_maior_que_dinheiro_recusa
    rejeita("Troco maior que o valor pago em dinheiro", pagamentos: [{forma: :pix, valor: "40"}])
  end

  def test_outros_sem_descricao_recusa
    rejeita("Descrição do pagamento deve ter de 2 a 60 caracteres", pagamentos: [{forma: :outros, valor: "20"}])
  end

  def test_pagamentos_card_e_descricao
    [:pix, :credito, :debito, :dinheiro, :outros].each do |forma|
      doc = xml(pagamentos: [{forma: forma, valor: "20", descricao: "Vale"}])
      assert_equal([:pix, :credito, :debito].include?(forma) ? ["2"] : [], doc.xpath("//card/*").map(&:text))
      assert_equal((forma == :outros) ? ["Vale"] : [], doc.xpath("//xPag").map(&:text))
      assert_empty doc.xpath("//indPag")
    end
  end

  def test_desconto_por_linha
    doc = xml(itens: [item(desconto: "1"), item], desconto: nil, pagamentos: [{forma: :pix, valor: "19"}])
    assert_equal "1.00", doc.at_xpath("//ICMSTot/vDesc").text
    xml(itens: [item(desconto: "1"), item], desconto: "1", pagamentos: [{forma: :pix, valor: "19"}])
  end

  def test_desconto_de_linha_e_de_nota_diferentes_recusa
    rejeita("Desconto da nota difere da soma dos itens", itens: [item(desconto: "1")], desconto: "2")
  end

  def test_csosn_500_sem_cest_recusa
    rejeita("Item 1: CEST obrigatório para CSOSN 500", itens: [item(csosn: "500", cfop: "5405")])
  end

  def test_sem_comprador_sem_dest
    assert_empty xml.xpath("//dest")
  end

  def test_comprador_cpf_invalido_recusa
    ["12345678901", "11111111111", ""].each { |cpf| rejeita("CPF do comprador inválido", comprador: {cpf: cpf}) }
  end

  def test_csosn_fora_da_lista_recusa
    rejeita("Item 1: CSOSN deve ser 102 ou 500", itens: [item(csosn: "900")])
  end

  def test_ncm_invalido_recusa
    rejeita("Item 2: NCM deve ter 8 dígitos", itens: [item, item(ncm: "123")])
  end

  def test_cfop_invalido_recusa
    rejeita("Item 1: CFOP incompatível com CSOSN", itens: [item(cfop: "6102")])
    rejeita("Item 1: CFOP incompatível com CSOSN", itens: [item(cfop: "5405")])
    xml(itens: [item(cfop: "5101")], pagamentos: [{forma: :pix, valor: "10"}])
  end

  def test_sem_gtin_vira_SEM_GTIN
    assert_equal ["SEM GTIN"] * 4, xml.xpath("//cEAN | //cEANTrib").map(&:text)
  end

  def test_ibs_cbs_ausente_antes_de_marco_2027
    doc = xml(emitida_em: Time.utc(2027, 3, 1, 2, 59, 59))
    assert_empty doc.xpath("//IBSCBS | //PIS | //COFINS")
    assert_equal %w[orig CSOSN], doc.at_xpath("//ICMSSN500").element_children.map(&:name)
    assert_equal %w[orig CSOSN], doc.at_xpath("//ICMSSN102").element_children.map(&:name)
  end

  def test_ibs_cbs_a_partir_de_marco_2027_recusa
    rejeita("IBS/CBS ainda não suportado para emissões a partir de 01/03/2027", emitida_em: Time.utc(2027, 3, 1, 3))
  end

  def test_limite_consumidor
    rejeita("CPF do comprador obrigatório", itens: [item(valor_unitario: "10000")], pagamentos: [{forma: :pix, valor: "10000"}])
    xml(itens: [item(valor_unitario: "10000")], pagamentos: [{forma: :pix, valor: "10000"}], comprador: {cpf: "52998224725"})
  end

  def test_ie_e_crt
    rejeita("Inscrição estadual do emitente inválida", emitente: dados[:emitente].merge(ie: "0730000100108"))
    rejeita("CRT deve ser 1", emitente: dados[:emitente].merge(crt: 2))
  end

  def test_responsavel_tecnico
    assert_equal %w[CNPJ xContato email fone], xml.at_xpath("//infRespTec").element_children.map(&:name)
    assert_empty xml(resp_tec: nil).xpath("//infRespTec")
  end

  def test_tributos_por_item_e_total
    doc = xml(percentual_tributos: "3.35", itens: [item(valor_unitario: "1"), item(valor_unitario: "1")], pagamentos: [{forma: :pix, valor: "2"}])
    assert_equal ["0.03", "0.03"], doc.xpath("//imposto/vTotTrib").map(&:text)
    assert_equal "0.06", doc.at_xpath("//ICMSTot/vTotTrib").text
    doc = xml
    assert_empty doc.xpath("//imposto/vTotTrib")
    assert_equal "0.00", doc.at_xpath("//ICMSTot/vTotTrib").text
  end

  def test_erros_herdam_error
    assert_operator Nfce::Certificado::Invalid, :<, Nfce::Error
    assert_operator Nfce::Schema::Invalid, :<, Nfce::Error
  end

  def test_dados_invalidos_recusados_antes_do_xml
    rejeita("Item 1: quantidade deve ter até 4 casas decimais", itens: [item(quantidade: "1.00001")])
    rejeita("Item 1: valor unitário deve ter até 10 casas decimais", itens: [item(valor_unitario: "1.00000000001")])
    rejeita("Item 1: origem deve ser de 0 a 8", itens: [item(origem: "9")])
    rejeita("Item 1: descrição deve ter de 1 a 120 caracteres", itens: [item(descricao: "")])
    rejeita("Item 1: código deve ter de 1 a 60 caracteres", itens: [item(codigo: "")])
    rejeita("Item 1: unidade deve ter de 1 a 6 caracteres", itens: [item(unidade: "")])
  end

  def test_desconto_nao_pode_exceder_linha_ou_total
    rejeita("Desconto maior que o valor dos produtos", desconto: "21")
    rejeita("Item 1: desconto maior que o valor do produto", desconto: nil, itens: [item(desconto: "11"), item])
  end

  def test_numeros_invalidos
    rejeita("Item 1: valor unitário: valor decimal não negativo obrigatório", itens: [item(valor_unitario: "NaN")])
    rejeita("Item 1: quantidade deve ser maior que zero", itens: [item(quantidade: "0")])
    rejeita("Código numérico deve ter 8 dígitos", codigo_numerico: "123")
    rejeita("Tipo de emissão suportado: 1", tp_emis: 9)
  end

  def test_serie_decimal_com_zeros_a_esquerda
    assert_equal "1", xml(serie: "001").at_xpath("//serie").text
  end

  def test_textos_dos_itens_normalizados_antes_do_xsd
    {"Jogo — edição" => "Jogo - edição", "Jogo " => "Jogo", "Jogo\nX" => "Jogo X"}.each do |entrada, esperado|
      doc = xml(ambiente: :producao, itens: [item(descricao: entrada), item])
      assert_equal esperado, doc.at_xpath("//xProd").text
    end
    doc = xml(itens: [item, item(codigo: " ‘ação’\n ", unidade: " UN ")])
    assert_equal "'ação'", doc.at_xpath("//det[2]/prod/cProd").text
    assert_equal "UN", doc.at_xpath("//det[2]/prod/uCom").text
  end

  def test_textos_fora_do_tstring_recusados_por_item
    {descricao: "descrição", codigo: "código", unidade: "unidade"}.each do |campo, rotulo|
      rejeita("Item 2: #{rotulo} contém caracteres não permitidos", itens: [item, item(**{campo => "😀"})])
    end
  end

  def test_limites_textuais_depois_da_normalizacao
    doc = xml(itens: [item, item(descricao: " " + "ç" * 120 + " ")])
    assert_equal "ç" * 120, doc.at_xpath("//det[2]/prod/xProd").text
    rejeita("Item 2: descrição deve ter de 1 a 120 caracteres", itens: [item, item(descricao: "ç" * 121)])
  end

  def test_emitente_campos_obrigatorios_e_cep
    %i[cnpj ie razao_social logradouro numero bairro cep].each do |campo|
      assert_raises(Nfce::Nota::Invalid, campo.to_s) { nota(emitente: dados[:emitente].merge(campo => nil)) }
    end
    rejeita("CEP do emitente deve ter 8 dígitos", emitente: dados[:emitente].merge(cep: "7000000"))
    assert_equal "70000000", xml(emitente: dados[:emitente].merge(cep: "70.000-000")).at_xpath("//CEP").text
  end

  def test_emitente_textos_normalizados_e_opcionais
    e = dados[:emitente].merge(razao_social: " Loja — ação ", nome_fantasia: " “Loja” ",
      logradouro: " Rua\nSão José ", numero: " 1 ", complemento: " Sala – 2 ", bairro: " Centro ")
    doc = xml(emitente: e)
    {xNome: "Loja - ação", xFant: '"Loja"', xLgr: "Rua São José", nro: "1", xCpl: "Sala - 2", xBairro: "Centro"}.each do |tag, valor|
      assert_equal valor, doc.at_xpath("//emit//#{tag}").text
    end
    doc = xml(emitente: e.merge(nome_fantasia: nil, complemento: nil, telefone: nil))
    assert_empty doc.xpath("//xFant | //xCpl | //enderEmit/fone")
    %i[razao_social nome_fantasia logradouro numero complemento bairro].each do |campo|
      assert_raises(Nfce::Nota::Invalid, campo.to_s) { nota(emitente: e.merge(campo => "😀")) }
      assert_raises(Nfce::Nota::Invalid, campo.to_s) { nota(emitente: e.merge(campo => "a" * 61)) }
    end
    %w[12345 123456789012345 abcdef].each do |telefone|
      rejeita("Telefone do emitente deve ter de 6 a 14 dígitos", emitente: e.merge(telefone: telefone))
    end
  end

  def test_responsavel_tecnico_campos_obrigatorios_e_limites
    %i[cnpj contato email fone].each do |campo|
      assert_raises(Nfce::Nota::Invalid, campo.to_s) { nota(resp_tec: dados[:resp_tec].merge(campo => nil)) }
    end
    {cnpj: "123", contato: "A", email: "a@b.c", fone: "12345"}.each do |campo, valor|
      assert_raises(Nfce::Nota::Invalid, campo.to_s) { nota(resp_tec: dados[:resp_tec].merge(campo => valor)) }
    end
    {contato: "a" * 61, email: "a" * 61, fone: "1" * 15}.each do |campo, valor|
      assert_raises(Nfce::Nota::Invalid, campo.to_s) { nota(resp_tec: dados[:resp_tec].merge(campo => valor)) }
    end
    %i[cnpj contato email fone].each do |campo|
      assert_raises(Nfce::Nota::Invalid, campo.to_s) { nota(resp_tec: dados[:resp_tec].merge(campo => "😀")) }
    end
    r = dados[:resp_tec].transform_values { |v| " #{v} " }.merge(contato: " Suporte — João\nSilva ")
    assert_equal "Suporte - João Silva", xml(resp_tec: r).at_xpath("//xContato").text
  end

  def test_xpag_normalizado_e_validado
    doc = xml(pagamentos: [{forma: :outros, valor: "20", descricao: " Vale — “ação”\nextra "}])
    assert_equal 'Vale - "ação" extra', doc.at_xpath("//xPag").text
    rejeita("Pagamento 1: descrição contém caracteres não permitidos", pagamentos: [{forma: :outros, valor: "20", descricao: "Vale 😀"}])
  end

  def test_gtin_invalido_recusa_e_branco_vira_sem_gtin
    ["123", "a" * 8, "1" * 15].each do |gtin|
      rejeita("Item 2: GTIN deve ter 8, 12, 13 ou 14 dígitos", itens: [item, item(gtin: gtin)])
    end
    assert_equal ["SEM GTIN"] * 4, xml(itens: [item(gtin: ""), item(gtin: "  ")]).xpath("//cEAN | //cEANTrib").map(&:text)
    [8, 12, 13, 14].each do |tamanho|
      assert_equal "1" * tamanho, xml(itens: [item(gtin: "1" * tamanho), item]).at_xpath("//cEAN").text
    end
  end

  def test_desconto_zero_da_nota_aceita_descontos_de_linha
    [nil, "0", "0.00", BigDecimal(0)].each do |desconto|
      doc = xml(desconto: desconto, itens: [item(desconto: "1"), item], pagamentos: [{forma: :pix, valor: "19"}])
      assert_equal "1.00", doc.at_xpath("//ICMSTot/vDesc").text
    end
    doc = xml(itens: [item(desconto: "1"), item], pagamentos: [{forma: :pix, valor: "19"}])
    assert_equal "19.00", doc.at_xpath("//vNF").text
  end

  def test_pagamento_e_desconto_linha_recusam_mais_de_duas_casas
    rejeita("Pagamento 1: valor deve ter até 2 casas decimais", pagamentos: [{forma: :dinheiro, valor: "20.001"}])
    rejeita("Item 2: desconto deve ter até 2 casas decimais", itens: [item, item(desconto: "0.001")])
  end

  def test_pagamento_zero_recusado
    rejeita("Pagamento 2: valor deve ser maior que zero", pagamentos: [{forma: :pix, valor: "20"}, {forma: :dinheiro, valor: "0.00"}])
  end

  def test_dhemi_datetime_em_brasilia
    n = nota(emitida_em: DateTime.iso8601("2026-12-01T02:30:00+00:00"))
    doc, ns = validar_nota(n)
    assert_equal "2026-11-30T23:30:00-03:00", doc.at_xpath("//n:dhEmi", ns).text
    assert_equal "2611", n.chave[2, 4]
  end

  def test_codigo_numerico_igual_numero_recusado
    rejeita("Código numérico deve ser diferente do número da nota", numero: 123, codigo_numerico: "00000123")
  end
end
