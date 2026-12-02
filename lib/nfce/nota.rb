# frozen_string_literal: true

require_relative "error"
require_relative "version"
require_relative "chave"
require_relative "valores"
require_relative "inscricao_estadual"
require "bigdecimal"
require "date"
require "time"
require "securerandom"
require "nokogiri"

module Nfce
  class Nota
    class Invalid < Error
      attr_reader :erros

      def initialize(erros)
        @erros = erros
        super(erros.join("\n"))
      end
    end

    INICIO_IBS_CBS = Date.new(2027, 3, 1)
    FORMAS = {dinheiro: "01", pix: "17", credito: "03", debito: "04", outros: "99"}.freeze
    MODELOS = [55, 65].freeze
    # indPres: the NFC-e is always in person; the NF-e may come from other channels.
    PRESENCAS = {presencial: "1", internet: "2", telefone: "3", outros: "9"}.freeze
    INDICADORES_IE = {contribuinte: "1", isento: "2", nao_contribuinte: "9"}.freeze
    BRASILIA = "5300108"
    HOMOLOGACAO_PRODUTO = "NOTA FISCAL EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL"
    HOMOLOGACAO_DESTINATARIO = "NF-E EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL"

    attr_reader :chave, :codigo_numerico

    # modelo: 65 (NFC-e, the default) or 55 (NF-e). The NFC-e takes an optional comprador (CPF); the NF-e takes the
    # full destinatario, consumidor_final and presenca.
    def initialize(ambiente:, emitente:, serie:, numero:, emitida_em:, itens:, pagamentos:, comprador: nil,
      desconto: "0.00", codigo_numerico: nil, tp_emis: 1, resp_tec: nil,
      ver_proc: "nfce-#{VERSION}", percentual_tributos: nil, modelo: 65, destinatario: nil,
      consumidor_final: true, presenca: :presencial)
      @ambiente = ambiente
      @modelo = modelo
      @destinatario = destinatario&.dup
      @consumidor_final = consumidor_final
      @presenca = presenca
      @emitente = emitente.dup
      @serie, @numero = serie, numero
      raise Invalid.new(["Data de emissão obrigatória"]) if emitida_em.nil?
      @emitida_em = emitida_em.to_time.getlocal("-03:00")
      @itens = itens.map(&:dup)
      @pagamentos = pagamentos.map(&:dup)
      @comprador = comprador&.dup
      @resp_tec = resp_tec&.dup
      @ver_proc = ver_proc
      @tp_emis = tp_emis
      @erros = []
      preparar_emitente
      preparar_responsavel_tecnico
      validar_cabecalho
      preparar_destinatario
      preparar_itens
      preparar_valores(desconto, percentual_tributos)
      validar_pagamentos
      @erros << "CPF do comprador obrigatório para valor a partir de R$ 10.000,00" if nfce? && @v_nf >= 10_000 && !@comprador
      raise Invalid.new(@erros) unless @erros.empty?
      @serie = @serie.to_i
      @numero = @numero.to_i
      @codigo_numerico = codigo_numerico || novo_codigo
      unless @codigo_numerico.to_s.match?(/\A\d{8}\z/)
        raise Invalid.new(["Código numérico deve ter 8 dígitos"])
      end
      @codigo_numerico = @codigo_numerico.to_s
      if @codigo_numerico == @numero.to_s.rjust(8, "0")
        raise Invalid.new(["Código numérico deve ser diferente do número da nota"])
      end
      @chave = Chave.gerar(cuf: 53, emitida_em: @emitida_em, cnpj: @emitente[:cnpj], modelo: @modelo,
        serie: serie, numero: numero, tp_emis: tp_emis, codigo_numerico: @codigo_numerico)
    end

    attr_reader :modelo

    def nfce? = @modelo == 65

    def totais
      {v_prod: @v_prod, v_desc: @v_desc, v_nf: @v_nf, v_troco: @v_troco}
    end

    def to_xml
      Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
        xml.NFe(xmlns: "http://www.portalfiscal.inf.br/nfe") do
          xml.infNFe(Id: "NFe#{chave}", versao: "4.00") do
            escrever_ide(xml)
            escrever_emitente(xml)
            escrever_comprador(xml) if @comprador
            escrever_destinatario(xml) if @destinatario
            @itens.each_with_index { |item, i| escrever_item(xml, item, i) }
            escrever_totais(xml)
            xml.transp { xml.modFrete "9" }
            escrever_pagamentos(xml)
            xml.infRespTec { tags(xml, CNPJ: @resp_tec[:cnpj], xContato: @resp_tec[:contato], email: @resp_tec[:email], fone: @resp_tec[:fone]) } if @resp_tec
          end
        end
      end.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML | Nokogiri::XML::Node::SaveOptions::NO_DECLARATION)
    end

    private

    def decimal(valor, nome)
      v = BigDecimal(valor.to_s)
      raise ArgumentError unless v.finite? && v >= 0
      v
    rescue ArgumentError, TypeError
      @erros << "#{nome}: valor decimal não negativo obrigatório"
      BigDecimal(0)
    end

    # TString in tiposBasico_v4.00.xsd preserves spaces and accepts ! through ÿ.
    def normalizar_texto(valor)
      valor.to_s.tr("‘’“”", %q(''"")).gsub(/[–—]/, "-").gsub(/[[:space:]]+/, " ").strip
    end

    def preparar_texto(dados, campo, nome, minimo, maximo, opcional: false)
      return if opcional && dados[campo].nil?
      texto = dados[campo] = normalizar_texto(dados[campo])
      unless (minimo..maximo).cover?(texto.length)
        @erros << "#{nome} deve ter de #{minimo} a #{maximo} caracteres"
      end
      unless texto.empty? || texto.match?(/\A[!-ÿ](?:[ -ÿ]*[!-ÿ])?\z/)
        @erros << "#{nome} contém caracteres não permitidos"
      end
    end

    def preparar_digitos(dados, campo, nome, minimo, maximo = minimo, opcional: false, pontuacao: false)
      return if opcional && dados[campo].nil?
      texto = normalizar_texto(dados[campo])
      texto = texto.delete(". -") if pontuacao
      dados[campo] = texto
      unless texto.match?(/\A[0-9]{#{minimo},#{maximo}}\z/)
        tamanho = (minimo == maximo) ? minimo.to_s : "de #{minimo} a #{maximo}"
        @erros << "#{nome} deve ter #{tamanho} dígitos"
      end
    end

    def preparar_emitente
      {razao_social: ["Razão social", 2], nome_fantasia: ["Nome fantasia", 1],
       logradouro: ["Logradouro", 2], numero: ["Número", 1],
       complemento: ["Complemento", 1], bairro: ["Bairro", 2]}.each do |campo, (nome, minimo)|
        preparar_texto(@emitente, campo, "#{nome} do emitente", minimo, 60,
          opcional: [:nome_fantasia, :complemento].include?(campo))
      end
      preparar_digitos(@emitente, :cnpj, "CNPJ do emitente", 14)
      @emitente[:ie] = normalizar_texto(@emitente[:ie])
      preparar_digitos(@emitente, :cep, "CEP do emitente", 8, pontuacao: true)
      preparar_digitos(@emitente, :telefone, "Telefone do emitente", 6, 14, opcional: true)
    end

    def preparar_responsavel_tecnico
      return unless @resp_tec
      preparar_digitos(@resp_tec, :cnpj, "CNPJ do responsável técnico", 14)
      preparar_texto(@resp_tec, :contato, "Contato do responsável técnico", 2, 60)
      preparar_texto(@resp_tec, :email, "Email do responsável técnico", 6, 60)
      preparar_digitos(@resp_tec, :fone, "Telefone do responsável técnico", 6, 14)
    end

    def valor_monetario(valor, nome)
      v = decimal(valor, nome)
      @erros << "#{nome} deve ter até 2 casas decimais" if v != v.round(2)
      Valores.dinheiro(v)
    end

    def validar_cabecalho
      @erros << "Ambiente deve ser homologacao ou producao" unless [:homologacao, :producao].include?(@ambiente)
      @erros << "Modelo deve ser 55 (NF-e) ou 65 (NFC-e)" unless MODELOS.include?(@modelo)
      @erros << "Inscrição estadual do emitente inválida" unless InscricaoEstadual.valida?(@emitente[:ie])
      @erros << "CRT deve ser 1" unless @emitente.fetch(:crt, 1).to_s == "1"
      @erros << "Série deve estar entre 0 e 889" unless @serie.to_s.match?(/\A\d{1,3}\z/) && @serie.to_i <= 889
      @erros << "Número deve estar entre 1 e 999999999" unless @numero.to_s.match?(/\A[1-9]\d{0,8}\z/)
      @erros << "Tipo de emissão suportado: 1" unless @tp_emis == 1
      @erros << "IBS/CBS ainda não suportado para emissões a partir de 01/03/2027" if @emitida_em.to_date >= INICIO_IBS_CBS
      @erros << "CPF do comprador inválido" if @comprador && !cpf_valido?(@comprador[:cpf])
      @erros << "Nota deve ter de 1 a 990 itens" unless (1..990).cover?(@itens.size)
    end

    def cpf_valido?(cpf)
      s = cpf.to_s
      return false unless s.match?(/\A\d{11}\z/) && s.chars.uniq.size > 1
      digits = s.chars.map(&:to_i)
      [9, 10].all? do |n|
        dv = (digits.take(n).each_with_index.sum { |d, i| d * (n + 1 - i) } * 10) % 11
        digits[n] == ((dv == 10) ? 0 : dv)
      end
    end

    def preparar_destinatario
      return unless MODELOS.include?(@modelo)
      if nfce?
        @erros << "Destinatário completo só na NF-e (modelo 55); na NFC-e use comprador" if @destinatario
        @erros << "Presença deve ser presencial na NFC-e" unless @presenca == :presencial
        @erros << "Consumidor final é obrigatório na NFC-e" unless @consumidor_final == true
        return
      end

      @erros << "Comprador é só da NFC-e; na NF-e use destinatario" if @comprador
      @erros << "Presença inválida: use presencial, internet, telefone ou outros" unless PRESENCAS.key?(@presenca)
      @erros << "Consumidor final deve ser true ou false" unless [true, false].include?(@consumidor_final)
      return @erros << "Destinatário obrigatório na NF-e" unless @destinatario.is_a?(Hash)

      d = @destinatario
      documento = normalizar_texto(d[:documento]).delete("./ -").upcase
      if documento.length == 11
        @erros << "CPF do destinatário inválido" unless cpf_valido?(documento)
        d[:cpf] = documento
      else
        @erros << "CNPJ do destinatário inválido" unless cnpj_valido?(documento)
        d[:cnpj] = documento
      end
      {nome: ["Nome do destinatário", 2], logradouro: ["Logradouro do destinatário", 2],
       numero: ["Número do destinatário", 1], complemento: ["Complemento do destinatário", 1],
       bairro: ["Bairro do destinatário", 2]}.each do |campo, (nome, minimo)|
        preparar_texto(d, campo, nome, minimo, 60, opcional: campo == :complemento)
      end
      preparar_digitos(d, :cep, "CEP do destinatário", 8, pontuacao: true)
      preparar_digitos(d, :telefone, "Telefone do destinatário", 6, 14, opcional: true)
      d[:uf] = normalizar_texto(d.fetch(:uf, "DF")).upcase
      unless normalizar_texto(d[:municipio_ibge]) == BRASILIA && d[:uf] == "DF"
        @erros << "Destinatário fora do DF: esta versão só emite NF-e para destinatário no DF (código IBGE 5300108)"
      end
      preparar_indicador_ie(d)
      unless d[:email].nil?
        d[:email] = normalizar_texto(d[:email])
        @erros << "Email do destinatário inválido" unless d[:email].length.between?(6, 60) && d[:email].match?(/\A[^@\s]+@[^@\s]+\.[^@\s]+\z/)
      end
    end

    def preparar_indicador_ie(d)
      indicador = d[:indicador_ie]
      return @erros << "Indicador da IE do destinatário inválido: use contribuinte, isento ou nao_contribuinte" unless INDICADORES_IE.key?(indicador)

      ie = normalizar_texto(d[:ie]).delete("./ -")
      d[:ie] = ie.empty? ? nil : ie
      if indicador == :contribuinte
        @erros << "Inscrição estadual do destinatário inválida" unless InscricaoEstadual.valida?(d[:ie].to_s)
      elsif d[:ie]
        @erros << "Inscrição estadual só vai com destinatário contribuinte"
      end
      if indicador == :nao_contribuinte && @consumidor_final == false
        @erros << "Destinatário não contribuinte exige consumidor final"
      end
    end

    # CNPJ numérico ou alfanumérico (NT 2025.001 / IN RFB 2.229/2024): cada caractere vale o código ASCII menos 48.
    def cnpj_valido?(cnpj)
      return false unless cnpj.match?(/\A[0-9A-Z]{12}[0-9]{2}\z/) && cnpj.chars.uniq.size > 1

      valores = cnpj.chars.map { |c| c.ord - 48 }
      [12, 13].all? do |n|
        pesos = Array.new(n) { |i| 2 + (n - 1 - i) % 8 }
        resto = valores.take(n).zip(pesos).sum { |v, p| v * p } % 11
        valores[n] == ((resto < 2) ? 0 : 11 - resto)
      end
    end

    def preparar_itens
      @itens.each_with_index do |item, index|
        nome = "Item #{index + 1}"
        @erros << "#{nome}: NCM deve ter 8 dígitos" unless item[:ncm].to_s.match?(/\A\d{8}\z/)
        csosn = item[:csosn].to_s
        @erros << "#{nome}: CSOSN deve ser 102 ou 500" unless %w[102 500].include?(csosn)
        cfops = (csosn == "500") ? %w[5405] : %w[5101 5102]
        @erros << "#{nome}: CFOP incompatível com CSOSN" unless cfops.include?(item[:cfop].to_s)
        @erros << "#{nome}: CEST obrigatório para CSOSN 500" if csosn == "500" && item[:cest].nil?
        @erros << "#{nome}: CEST deve ter 7 dígitos" if item[:cest] && !item[:cest].to_s.match?(/\A\d{7}\z/)
        item[:quantidade] = decimal(item[:quantidade], "#{nome}: quantidade")
        item[:valor_unitario] = decimal(item[:valor_unitario], "#{nome}: valor unitário")
        @erros << "#{nome}: quantidade deve ser maior que zero" unless item[:quantidade] > 0
        @erros << "#{nome}: quantidade deve ter até 4 casas decimais" if item[:quantidade] != item[:quantidade].round(4)
        @erros << "#{nome}: valor unitário deve ter até 10 casas decimais" if item[:valor_unitario] != item[:valor_unitario].round(10)
        @erros << "#{nome}: origem deve ser de 0 a 8" unless item.fetch(:origem, "0").to_s.match?(/\A[0-8]\z/)
        {descricao: ["descrição", 120], codigo: ["código", 60], unidade: ["unidade", 6]}.each do |campo, (rotulo, limite)|
          preparar_texto(item, campo, "#{nome}: #{rotulo}", 1, limite)
        end
        gtin = normalizar_texto(item[:gtin])
        item[:gtin] = gtin.empty? ? nil : gtin
        if item[:gtin] && !gtin.match?(/\A(?:[0-9]{8}|[0-9]{12,14})\z/)
          @erros << "#{nome}: GTIN deve ter 8, 12, 13 ou 14 dígitos"
        end
        item[:v_prod] = Valores.produto(item[:quantidade], item[:valor_unitario])
        item[:v_desc] = valor_monetario(item[:desconto] || "0", "#{nome}: desconto")
      end
    end

    def preparar_valores(desconto, percentual)
      @v_prod = @itens.sum(BigDecimal(0)) { |i| i[:v_prod] }
      por_linha = @itens.any? { |i| !i[:desconto].nil? }
      soma = @itens.sum(BigDecimal(0)) { |i| i[:v_desc] }
      desconto_nota = desconto.nil? ? nil : Valores.dinheiro(decimal(desconto, "Desconto"))
      @v_desc = (desconto_nota.nil? || (por_linha && desconto_nota.zero?)) ? soma : desconto_nota
      @erros << "Desconto da nota difere da soma dos itens" if por_linha && @v_desc != soma
      @erros << "Desconto maior que o valor dos produtos" if @v_desc > @v_prod
      unless por_linha || @v_desc > @v_prod || @itens.empty?
        Valores.ratear_desconto(@v_desc, @itens.map { |i| i[:v_prod] }).each_with_index { |v, i| @itens[i][:v_desc] = v }
      end
      @itens.each_with_index { |i, n| @erros << "Item #{n + 1}: desconto maior que o valor do produto" if i[:v_desc] > i[:v_prod] }
      @v_nf = @v_prod - @v_desc
      if percentual
        p = decimal(percentual, "Percentual de tributos")
        @itens.each { |i| i[:v_trib] = Valores.dinheiro(i[:v_prod] * p / 100) }
      end
      @v_trib = @itens.sum(BigDecimal(0)) { |i| i[:v_trib] || 0 }
    end

    def validar_pagamentos
      @erros << "Nota deve ter de 1 a 100 pagamentos" unless (1..100).cover?(@pagamentos.size)
      @pagamentos.each_with_index do |p, i|
        @erros << "Pagamento #{i + 1}: forma inválida" unless FORMAS.key?(p[:forma])
        if p[:forma] == :outros
          preparar_texto(p, :descricao, "Pagamento #{i + 1}: descrição", 2, 60)
          unless (2..60).cover?(p[:descricao].length)
            @erros << "Descrição do pagamento deve ter de 2 a 60 caracteres"
          end
        end
        p[:valor] = valor_monetario(p[:valor], "Pagamento #{i + 1}: valor")
        @erros << "Pagamento #{i + 1}: valor deve ser maior que zero" unless p[:valor] > 0
      end
      pago = @pagamentos.sum(BigDecimal(0)) { |p| p[:valor] }
      dinheiro = @pagamentos.select { |p| p[:forma] == :dinheiro }.sum(BigDecimal(0)) { |p| p[:valor] }
      @v_troco = pago - @v_nf
      @erros << "Pagamento menor que o total" if @v_troco < 0
      @erros << "Troco maior que o valor pago em dinheiro" if @v_troco > dinheiro
    end

    def novo_codigo
      loop do
        c = SecureRandom.random_number(100_000_000).to_s.rjust(8, "0")
        return c unless c == @numero.to_i.to_s.rjust(8, "0")
      end
    end

    def tags(xml, valores)
      valores.each { |k, v| xml.send(k, v) unless v.nil? }
    end

    def escrever_ide(xml)
      xml.ide do
        tags(xml, cUF: "53", cNF: codigo_numerico, natOp: "VENDA", mod: @modelo.to_s, serie: @serie, nNF: @numero,
          dhEmi: @emitida_em.iso8601, tpNF: "1", idDest: "1", cMunFG: BRASILIA, tpImp: nfce? ? "4" : "1", tpEmis: @tp_emis,
          cDV: chave[-1], tpAmb: (@ambiente == :producao) ? "1" : "2", finNFe: "1", indFinal: @consumidor_final ? "1" : "0",
          indPres: PRESENCAS.fetch(@presenca),
          indIntermed: "0", procEmi: "0", verProc: @ver_proc)
      end
    end

    def escrever_emitente(xml)
      e = @emitente
      xml.emit do
        tags(xml, CNPJ: e[:cnpj], xNome: e[:razao_social], xFant: e[:nome_fantasia])
        xml.enderEmit do
          tags(xml, xLgr: e[:logradouro], nro: e[:numero], xCpl: e[:complemento], xBairro: e[:bairro],
            cMun: "5300108", xMun: "BRASILIA", UF: "DF", CEP: e[:cep], cPais: "1058", xPais: "BRASIL", fone: e[:telefone])
        end
        tags(xml, IE: e[:ie], CRT: "1")
      end
    end

    def escrever_comprador(xml)
      xml.dest do
        tags(xml, CPF: @comprador[:cpf], xNome: (@ambiente == :homologacao) ? HOMOLOGACAO_DESTINATARIO : @comprador[:nome], indIEDest: "9")
      end
    end

    def escrever_destinatario(xml)
      d = @destinatario
      xml.dest do
        tags(xml, CNPJ: d[:cnpj], CPF: d[:cpf], xNome: (@ambiente == :homologacao) ? HOMOLOGACAO_DESTINATARIO : d[:nome])
        xml.enderDest do
          tags(xml, xLgr: d[:logradouro], nro: d[:numero], xCpl: d[:complemento], xBairro: d[:bairro], cMun: BRASILIA,
            xMun: "BRASILIA", UF: "DF", CEP: d[:cep], cPais: "1058", xPais: "BRASIL", fone: d[:telefone])
        end
        tags(xml, indIEDest: INDICADORES_IE.fetch(d[:indicador_ie]), IE: d[:ie], email: d[:email])
      end
    end

    def escrever_item(xml, item, i)
      xml.det(nItem: i + 1) do
        xml.prod do
          tags(xml, cProd: item[:codigo], cEAN: item[:gtin] || "SEM GTIN", xProd: (nfce? && i.zero? && @ambiente == :homologacao) ? HOMOLOGACAO_PRODUTO : item[:descricao], NCM: item[:ncm])
          xml.CEST item[:cest] if item[:cest]
          tags(xml, CFOP: item[:cfop], uCom: item[:unidade], qCom: Valores.quantidade(item[:quantidade]),
            vUnCom: Valores.unitario(item[:valor_unitario]), vProd: Valores.formatar_dinheiro(item[:v_prod]), cEANTrib: item[:gtin] || "SEM GTIN",
            uTrib: item[:unidade], qTrib: Valores.quantidade(item[:quantidade]), vUnTrib: Valores.unitario(item[:valor_unitario]))
          xml.vDesc Valores.formatar_dinheiro(item[:v_desc]) if item[:v_desc] > 0
          xml.indTot "1"
        end
        xml.imposto do
          xml.vTotTrib Valores.formatar_dinheiro(item[:v_trib]) if item[:v_trib]
          xml.ICMS do
            xml.send("ICMSSN#{item[:csosn]}") { tags(xml, orig: item.fetch(:origem, "0"), CSOSN: item[:csosn]) }
          end
          unless nfce?
            # A NF-e exige os grupos do PIS e da COFINS (rejeição 745). No Simples vão com CST 49 e sem valor: o tributo
            # é recolhido no DAS.
            xml.PIS { xml.PISOutr { tags(xml, CST: "49", vBC: "0.00", pPIS: "0.0000", vPIS: "0.00") } }
            xml.COFINS { xml.COFINSOutr { tags(xml, CST: "49", vBC: "0.00", pCOFINS: "0.0000", vCOFINS: "0.00") } }
          end
        end
      end
    end

    def escrever_totais(xml)
      xml.total do
        xml.ICMSTot do
          %w[vBC vICMS vICMSDeson vFCP vBCST vST vFCPST vFCPSTRet].each { |n| xml.send(n, "0.00") }
          tags(xml, vProd: Valores.formatar_dinheiro(@v_prod), vFrete: "0.00", vSeg: "0.00", vDesc: Valores.formatar_dinheiro(@v_desc), vII: "0.00", vIPI: "0.00", vIPIDevol: "0.00", vPIS: "0.00", vCOFINS: "0.00", vOutro: "0.00", vNF: Valores.formatar_dinheiro(@v_nf), vTotTrib: Valores.formatar_dinheiro(@v_trib))
        end
      end
    end

    def escrever_pagamentos(xml)
      xml.pag do
        @pagamentos.each do |p|
          xml.detPag do
            xml.tPag FORMAS.fetch(p[:forma])
            xml.xPag p[:descricao] if p[:forma] == :outros
            xml.vPag Valores.formatar_dinheiro(p[:valor])
            xml.card { xml.tpIntegra "2" } if [:pix, :credito, :debito].include?(p[:forma])
          end
        end
        xml.vTroco Valores.formatar_dinheiro(@v_troco) if @v_troco > 0
      end
    end
  end
end
