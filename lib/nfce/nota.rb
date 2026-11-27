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
    HOMOLOGACAO_PRODUTO = "NOTA FISCAL EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL"
    HOMOLOGACAO_DESTINATARIO = "NF-E EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL"

    attr_reader :chave, :codigo_numerico

    def initialize(ambiente:, emitente:, serie:, numero:, emitida_em:, itens:, pagamentos:, comprador: nil,
      desconto: "0.00", codigo_numerico: nil, tp_emis: 1, resp_tec: nil,
      ver_proc: "nfce-#{VERSION}", percentual_tributos: nil)
      @ambiente = ambiente
      @emitente = emitente.dup
      @serie, @numero = serie, numero
      @emitida_em = emitida_em.getlocal("-03:00")
      @itens = itens.map(&:dup)
      @pagamentos = pagamentos.map(&:dup)
      @comprador = comprador&.dup
      @resp_tec = resp_tec&.dup
      @ver_proc = ver_proc
      @tp_emis = tp_emis
      @erros = []
      validar_cabecalho
      preparar_itens
      preparar_valores(desconto, percentual_tributos)
      validar_pagamentos
      @erros << "CPF do comprador obrigatório para valor a partir de R$ 10.000,00" if @v_nf >= 10_000 && !@comprador
      raise Invalid.new(@erros) unless @erros.empty?
      @serie = @serie.to_i
      @numero = @numero.to_i
      @codigo_numerico = codigo_numerico || novo_codigo
      unless @codigo_numerico.to_s.match?(/\A\d{8}\z/)
        raise Invalid.new(["Código numérico deve ter 8 dígitos"])
      end
      @codigo_numerico = @codigo_numerico.to_s
      @chave = Chave.gerar(cuf: 53, emitida_em: @emitida_em, cnpj: @emitente[:cnpj], modelo: 65,
        serie: serie, numero: numero, tp_emis: tp_emis, codigo_numerico: @codigo_numerico)
    end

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
            @itens.each_with_index { |item, i| escrever_item(xml, item, i) }
            escrever_totais(xml)
            xml.transp { xml.modFrete "9" }
            escrever_pagamentos(xml)
            xml.infRespTec { tags(xml, CNPJ: @resp_tec[:cnpj], xContato: @resp_tec[:contato], email: @resp_tec[:email], fone: @resp_tec[:fone]) } if @resp_tec
          end
        end
      end.to_xml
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

    def validar_cabecalho
      @erros << "Ambiente deve ser homologacao ou producao" unless [:homologacao, :producao].include?(@ambiente)
      @erros << "Inscrição estadual do emitente inválida" unless InscricaoEstadual.valida?(@emitente[:ie])
      @erros << "CRT deve ser 1" unless @emitente.fetch(:crt, 1).to_s == "1"
      @erros << "CNPJ do emitente deve ter 14 dígitos" unless @emitente[:cnpj].to_s.match?(/\A\d{14}\z/)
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
          @erros << "#{nome}: #{rotulo} deve ter de 1 a #{limite} caracteres" unless (1..limite).cover?(item[campo].to_s.strip.length)
        end
        item[:v_prod] = Valores.produto(item[:quantidade], item[:valor_unitario])
        item[:v_desc] = Valores.dinheiro(decimal(item[:desconto] || "0", "#{nome}: desconto"))
      end
    end

    def preparar_valores(desconto, percentual)
      @v_prod = @itens.sum(BigDecimal(0)) { |i| i[:v_prod] }
      por_linha = @itens.any? { |i| !i[:desconto].nil? }
      soma = @itens.sum(BigDecimal(0)) { |i| i[:v_desc] }
      @v_desc = desconto.nil? ? soma : Valores.dinheiro(decimal(desconto, "Desconto"))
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
        if p[:forma] == :outros && !(2..60).cover?(p[:descricao].to_s.strip.length)
          @erros << "Descrição do pagamento deve ter de 2 a 60 caracteres"
        end
        p[:valor] = Valores.dinheiro(decimal(p[:valor], "Pagamento #{i + 1}"))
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

    def dinheiro(v)
      inteiro, fracao = v.to_s("F").split(".")
      "#{inteiro}.#{(fracao || "").ljust(2, "0")}"
    end

    def escrever_ide(xml)
      xml.ide do
        tags(xml, cUF: "53", cNF: codigo_numerico, natOp: "VENDA", mod: "65", serie: @serie, nNF: @numero,
          dhEmi: @emitida_em.iso8601, tpNF: "1", idDest: "1", cMunFG: "5300108", tpImp: "4", tpEmis: @tp_emis,
          cDV: chave[-1], tpAmb: (@ambiente == :producao) ? "1" : "2", finNFe: "1", indFinal: "1", indPres: "1",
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

    def escrever_item(xml, item, i)
      xml.det(nItem: i + 1) do
        xml.prod do
          tags(xml, cProd: item[:codigo], cEAN: item[:gtin] || "SEM GTIN", xProd: (i.zero? && @ambiente == :homologacao) ? HOMOLOGACAO_PRODUTO : item[:descricao], NCM: item[:ncm])
          xml.CEST item[:cest] if item[:cest]
          tags(xml, CFOP: item[:cfop], uCom: item[:unidade], qCom: Valores.quantidade(item[:quantidade]),
            vUnCom: Valores.unitario(item[:valor_unitario]), vProd: dinheiro(item[:v_prod]), cEANTrib: item[:gtin] || "SEM GTIN",
            uTrib: item[:unidade], qTrib: Valores.quantidade(item[:quantidade]), vUnTrib: Valores.unitario(item[:valor_unitario]))
          xml.vDesc dinheiro(item[:v_desc]) if item[:v_desc] > 0
          xml.indTot "1"
        end
        xml.imposto do
          xml.vTotTrib dinheiro(item[:v_trib]) if item[:v_trib]
          xml.ICMS do
            xml.send("ICMSSN#{item[:csosn]}") { tags(xml, orig: item.fetch(:origem, "0"), CSOSN: item[:csosn]) }
          end
        end
      end
    end

    def escrever_totais(xml)
      xml.total do
        xml.ICMSTot do
          %w[vBC vICMS vICMSDeson vFCP vBCST vST vFCPST vFCPSTRet].each { |n| xml.send(n, "0.00") }
          tags(xml, vProd: dinheiro(@v_prod), vFrete: "0.00", vSeg: "0.00", vDesc: dinheiro(@v_desc), vII: "0.00", vIPI: "0.00", vIPIDevol: "0.00", vPIS: "0.00", vCOFINS: "0.00", vOutro: "0.00", vNF: dinheiro(@v_nf), vTotTrib: dinheiro(@v_trib))
        end
      end
    end

    def escrever_pagamentos(xml)
      xml.pag do
        @pagamentos.each do |p|
          xml.detPag do
            xml.tPag FORMAS.fetch(p[:forma])
            xml.xPag p[:descricao].strip if p[:forma] == :outros
            xml.vPag dinheiro(p[:valor])
            xml.card { xml.tpIntegra "2" } if [:pix, :credito, :debito].include?(p[:forma])
          end
        end
        xml.vTroco dinheiro(@v_troco) if @v_troco > 0
      end
    end
  end
end
