# frozen_string_literal: true

require "bigdecimal"
require "time"
require "nokogiri"
require "prawn"
require_relative "error"
require_relative "codigo_barras"

module Nfce
  # DANFE da NF-e (modelo 55) em A4 retrato, a partir do nfeProc autorizado, seguindo o MOC 7.0, Anexo II (Manual de
  # Especificações Técnicas do DANFE): canhoto, quadro do emitente e do DANFE, código de barras CODE-128C da chave,
  # natureza da operação e protocolo, destinatário, cálculo do imposto, transportador, produtos e dados adicionais.
  # Os produtos seguem nas folhas seguintes, que repetem o cabeçalho.
  class Danfe
    NS = {"n" => "http://www.portalfiscal.inf.br/nfe"}.freeze
    FONT_DIR = File.expand_path("../../assets/fonts", __dir__)
    MM = 72 / 25.4
    MARGEM = 7 * MM
    AUTORIZADA = %w[100 150].freeze
    HOMOLOGACAO = "NF-e EMITIDA EM AMBIENTE DE HOMOLOGAÇÃO - SEM VALOR FISCAL"
    MODALIDADES_FRETE = {"0" => "0-Por conta do Emitente", "1" => "1-Por conta do Destinatário",
                         "2" => "2-Por conta de Terceiros", "3" => "3-Próprio por conta do Remetente",
                         "4" => "4-Próprio por conta do Destinatário", "9" => "9-Sem Ocorrência de Transporte"}.freeze
    # [rótulo, largura em pt (nil = o que sobra), alinhamento]
    COLUNAS = [["CÓDIGO", 46, :left], ["DESCRIÇÃO DO PRODUTO / SERVIÇO", nil, :left], ["NCM/SH", 38, :center],
      ["CSOSN", 24, :center], ["CFOP", 22, :center], ["UN", 20, :center], ["QUANT.", 38, :right],
      ["VALOR UNIT.", 42, :right], ["VALOR TOTAL", 42, :right], ["VALOR DESC.", 36, :right],
      ["B.CÁLC. ICMS", 34, :right], ["VALOR ICMS", 30, :right], ["ALÍQ. ICMS", 24, :right]].freeze
    FONTE_ITEM = 6.5
    ALTURA_CABECALHO_ITENS = 14
    ALTURA_DADOS_ADICIONAIS = 80

    def initialize(xml_nfeproc)
      doc = Nokogiri::XML(xml_nfeproc) { |config| config.strict.nonet }
      @nfe = doc.at_xpath("//n:NFe/n:infNFe", NS)
      @prot = doc.at_xpath("//n:protNFe/n:infProt", NS)
      raise Error, "infNFe ausente" unless @nfe
      raise Error, "Id da NF-e inválido" unless @nfe["Id"]&.match?(/\ANFe\d{44}\z/)
      raise Error, "O DANFE A4 é da NF-e (modelo 55); para a NFC-e use Nfce::Danfce" unless texto(@nfe, "n:ide/n:mod") == "55"
      %w[nNF serie].each do |campo|
        raise Error, "ide/#{campo} ausente ou inválido" unless texto(@nfe, "n:ide/n:#{campo}")&.match?(/\A\d+\z/)
      end
      raise Error, "total/ICMSTot ausente" unless @nfe.at_xpath("n:total/n:ICMSTot", NS)
      raise Error, "protNFe ausente: o DANFE precisa da NF-e autorizada" unless @prot && texto(@prot, "n:nProt")
      raise Error, "Chave do protocolo difere da chave da NF-e" unless texto(@prot, "n:chNFe") == chave
      status = texto(@prot, "n:cStat")
      raise Error, "NF-e não autorizada (cStat #{status || "ausente"})" unless AUTORIZADA.include?(status)
      @emitida_em = hora_local(@nfe, "n:ide/n:dhEmi")
      @autorizada_em = hora_local(@prot, "n:dhRecbto")
    rescue Nokogiri::XML::SyntaxError => error
      raise Error, "XML inválido: #{error.message}"
    end

    def chave = @nfe["Id"].delete_prefix("NFe")

    def render
      @pdf = Prawn::Document.new(page_size: "A4", margin: MARGEM, info: {Title: "DANFE #{chave}", Creator: "nfce"})
      @pdf.font_families.update("Liberation" => {
        normal: File.join(FONT_DIR, "LiberationSans-Regular.ttf"),
        bold: File.join(FONT_DIR, "LiberationSans-Bold.ttf")
      })
      @pdf.font("Liberation", size: 7)
      @pdf.line_width = 0.5
      @largura = @pdf.bounds.width
      folhas = paginar(linhas_dos_itens)
      folhas.each_with_index do |linhas, i|
        @pdf.start_new_page unless i.zero?
        @y = @pdf.bounds.top
        @folha = "#{i + 1}/#{folhas.size}"
        if i.zero?
          canhoto
          cabecalho
          destinatario
          calculo_do_imposto
          transportador
        else
          cabecalho
        end
        itens(linhas, limite: @pdf.bounds.bottom + (i.zero? ? RODAPE : 0))
        dados_adicionais if i.zero?
      end
      @pdf.render
    end

    private

    # --- paginação ---

    def linhas_dos_itens
      larguras = larguras_das_colunas
      @nfe.xpath("n:det", NS).map do |det|
        prod = det.at_xpath("n:prod", NS)
        icms = det.at_xpath("n:imposto/n:ICMS/*", NS)
        valores = [texto(prod, "n:cProd"), descricao(det, prod), texto(prod, "n:NCM"),
          "#{texto(icms, "n:orig")}#{texto(icms, "n:CSOSN") || texto(icms, "n:CST")}", texto(prod, "n:CFOP"),
          texto(prod, "n:uCom"), quantidade(texto(prod, "n:qCom")), unitario(texto(prod, "n:vUnCom")),
          dinheiro(texto(prod, "n:vProd")), dinheiro(valor(prod, "n:vDesc")), dinheiro(valor(icms, "n:vBC")),
          dinheiro(valor(icms, "n:vICMS")), dinheiro(valor(icms, "n:pICMS"))]
        altura = valores.zip(larguras).map { |v, w| @pdf.height_of(v.to_s, width: w - 3, size: FONTE_ITEM) }.max + 3
        [valores, altura]
      end
    end

    def descricao(det, prod)
      [texto(prod, "n:xProd"), texto(det, "n:infAdProd")].compact.join(" ")
    end

    # Heights of the fixed blocks (pt), so each page knows how much room is left for items.
    TITULO = 10
    LINHA = 22
    CANHOTO = 46 + 8
    CABECALHO = 132 + 2 * LINHA
    BLOCOS_DA_PRIMEIRA_FOLHA = CANHOTO + (TITULO + 3 * LINHA) + (TITULO + 2 * LINHA) + (TITULO + LINHA)
    RODAPE = TITULO + ALTURA_DADOS_ADICIONAIS

    def paginar(linhas)
      itens = TITULO + ALTURA_CABECALHO_ITENS
      espaco_primeira = @pdf.bounds.height - CABECALHO - BLOCOS_DA_PRIMEIRA_FOLHA - itens - RODAPE
      espaco_seguintes = @pdf.bounds.height - CABECALHO - itens
      folhas = [[]]
      livre = espaco_primeira
      linhas.each do |linha|
        if linha.last > livre && folhas.last.any?
          folhas << []
          livre = espaco_seguintes
        end
        folhas.last << linha
        livre -= linha.last
      end
      folhas
    end

    # --- blocos ---

    def canhoto
      emit = texto(@nfe, "n:emit/n:xNome")
      ide = @nfe.at_xpath("n:ide", NS)
      total = dinheiro(texto(@nfe, "n:total/n:ICMSTot/n:vNF"))
      recebemos = "RECEBEMOS DE #{emit} OS PRODUTOS E/OU SERVIÇOS CONSTANTES DA NOTA FISCAL ELETRÔNICA INDICADA AO " \
        "LADO. EMISSÃO: #{data(@emitida_em)} VALOR TOTAL: R$ #{total} DESTINATÁRIO: #{texto(@nfe, "n:dest/n:xNome")}"
      direita = 110
      topo = @y
      caixa(0, @largura - direita, 22, nil, recebemos, size: 6)
      @y -= 22
      caixa(0, 110, 24, "DATA DE RECEBIMENTO")
      caixa(110, @largura - direita - 110, 24, "IDENTIFICAÇÃO E ASSINATURA DO RECEBEDOR")
      @y = topo
      @pdf.stroke_rectangle([@largura - direita, topo], direita, 46)
      @pdf.text_box "NF-e\nNº #{numero(ide)}\nSÉRIE #{serie(ide)}", at: [@largura - direita, topo - 6], width: direita,
        height: 40, align: :center, style: :bold, size: 9
      @y = topo - 46 - 4
      @pdf.dash(2, space: 2)
      @pdf.stroke_horizontal_line(0, @largura, at: @y)
      @pdf.undash
      @y -= 4
    end

    def cabecalho
      ide = @nfe.at_xpath("n:ide", NS)
      emit = @nfe.at_xpath("n:emit", NS)
      topo = @y
      altura = 132
      quadro_emitente = 235
      quadro_danfe = 95
      @pdf.stroke_rectangle([0, topo], quadro_emitente, altura)
      endereco = emit.at_xpath("n:enderEmit", NS)
      @pdf.text_box texto(emit, "n:xNome").to_s, at: [4, topo - 18], width: quadro_emitente - 8, height: 36,
        align: :center, style: :bold, size: 10, overflow: :shrink_to_fit
      linhas = [logradouro(endereco), [texto(endereco, "n:xBairro"), cep(texto(endereco, "n:CEP"))].compact.join(" - "),
        "#{texto(endereco, "n:xMun")} - #{texto(endereco, "n:UF")}", ("Fone: #{texto(endereco, "n:fone")}" if texto(endereco, "n:fone"))]
      @pdf.text_box linhas.compact.join("\n"), at: [4, topo - 60], width: quadro_emitente - 8, height: 60, align: :center, size: 7.5

      x = quadro_emitente
      @pdf.stroke_rectangle([x, topo], quadro_danfe, altura)
      @pdf.text_box "DANFE", at: [x, topo - 6], width: quadro_danfe, align: :center, style: :bold, size: 12
      @pdf.text_box "Documento Auxiliar da\nNota Fiscal Eletrônica", at: [x, topo - 22], width: quadro_danfe,
        align: :center, size: 7
      @pdf.text_box "0 - ENTRADA\n1 - SAÍDA", at: [x + 10, topo - 46], width: 60, size: 7
      @pdf.stroke_rectangle([x + 66, topo - 45], 16, 16)
      @pdf.text_box texto(ide, "n:tpNF").to_s, at: [x + 66, topo - 48], width: 16, align: :center, style: :bold, size: 10
      @pdf.text_box "Nº #{numero(ide)}\nSÉRIE #{serie(ide)}\nFOLHA #{@folha}", at: [x, topo - 72], width: quadro_danfe,
        align: :center, style: :bold, size: 8.5

      x += quadro_danfe
      largura = @largura - x
      @pdf.stroke_rectangle([x, topo], largura, altura)
      codigo_de_barras(x + 6, topo - 6, largura - 12, 38)
      @y = topo - 50
      caixa(x, largura, 22, "CHAVE DE ACESSO", chave.scan(/\d{4}/).join(" "), align: :center, style: :bold, size: 8)
      @pdf.text_box "Consulta de autenticidade no portal nacional da NF-e www.nfe.fazenda.gov.br/portal ou no site " \
        "da Sefaz Autorizadora", at: [x + 4, topo - 80], width: largura - 8, height: 40, align: :center, size: 8
      @y = topo - altura

      caixa_linha(22, [["NATUREZA DA OPERAÇÃO", texto(ide, "n:natOp"), 330],
        ["PROTOCOLO DE AUTORIZAÇÃO DE USO", "#{texto(@prot, "n:nProt")} - #{data_hora(@autorizada_em)}", nil, {align: :center}]])
      caixa_linha(22, [["INSCRIÇÃO ESTADUAL", texto(emit, "n:IE"), 190],
        ["INSCRIÇÃO ESTADUAL DO SUBST. TRIBUT.", texto(emit, "n:IEST"), 190],
        ["CNPJ", documento(emit), nil]])
    end

    def destinatario
      dest = @nfe.at_xpath("n:dest", NS)
      endereco = dest&.at_xpath("n:enderDest", NS)
      titulo "DESTINATÁRIO / REMETENTE"
      caixa_linha(22, [["NOME / RAZÃO SOCIAL", texto(dest, "n:xNome"), 330], ["CNPJ / CPF", documento(dest), 140],
        ["DATA DA EMISSÃO", data(@emitida_em), nil, {align: :center}]])
      caixa_linha(22, [["ENDEREÇO", logradouro(endereco), 270], ["BAIRRO / DISTRITO", texto(endereco, "n:xBairro"), 130],
        ["CEP", cep(texto(endereco, "n:CEP")), 70], ["DATA DA SAÍDA/ENTRADA", nil, nil]])
      caixa_linha(22, [["MUNICÍPIO", texto(endereco, "n:xMun"), 220], ["FONE / FAX", texto(endereco, "n:fone"), 110],
        ["UF", texto(endereco, "n:UF"), 30, {align: :center}], ["INSCRIÇÃO ESTADUAL", texto(dest, "n:IE"), 110],
        ["HORA DA SAÍDA/ENTRADA", nil, nil]])
    end

    def calculo_do_imposto
      tot = @nfe.at_xpath("n:total/n:ICMSTot", NS)
      v = ->(campo) { dinheiro(valor(tot, "n:#{campo}")) }
      titulo "CÁLCULO DO IMPOSTO"
      direita = {align: :right}
      caixa_linha(22, [["BASE DE CÁLC. DO ICMS", v.call("vBC"), 113, direita], ["VALOR DO ICMS", v.call("vICMS"), 113, direita],
        ["BASE DE CÁLC. ICMS S.T.", v.call("vBCST"), 113, direita], ["VALOR DO ICMS SUBST.", v.call("vST"), 113, direita],
        ["V. TOTAL PRODUTOS", v.call("vProd"), nil, direita]])
      caixa_linha(22, [["VALOR DO FRETE", v.call("vFrete"), 94, direita], ["VALOR DO SEGURO", v.call("vSeg"), 94, direita],
        ["DESCONTO", v.call("vDesc"), 94, direita], ["OUTRAS DESPESAS", v.call("vOutro"), 94, direita],
        ["VALOR TOTAL IPI", v.call("vIPI"), 94, direita], ["V. TOTAL DA NOTA", v.call("vNF"), nil, direita.merge(style: :bold)]])
    end

    def transportador
      modalidade = texto(@nfe, "n:transp/n:modFrete")
      titulo "TRANSPORTADOR / VOLUMES TRANSPORTADOS"
      caixa_linha(22, [["NOME / RAZÃO SOCIAL", nil, 200], ["FRETE", MODALIDADES_FRETE.fetch(modalidade, modalidade), 130],
        ["CÓDIGO ANTT", nil, 60], ["PLACA DO VEÍCULO", nil, 60], ["UF", nil, 25], ["CNPJ / CPF", nil, nil]])
    end

    def itens(linhas, limite:)
      titulo "DADOS DOS PRODUTOS / SERVIÇOS"
      if homologacao?
        @pdf.text_box HOMOLOGACAO, at: [0, @y + 9], width: @largura, align: :right, style: :bold, size: 7
      end
      larguras = larguras_das_colunas
      x = 0
      COLUNAS.zip(larguras).each do |(rotulo, _, _), largura|
        @pdf.stroke_rectangle([x, @y], largura, ALTURA_CABECALHO_ITENS)
        @pdf.text_box rotulo, at: [x + 1, @y - 1.5], width: largura - 2, height: ALTURA_CABECALHO_ITENS - 2,
          align: :center, size: 5, style: :bold, overflow: :shrink_to_fit
        x += largura
      end
      @y -= ALTURA_CABECALHO_ITENS
      topo = @y
      linhas.each do |valores, altura|
        x = 0
        valores.zip(COLUNAS, larguras).each do |valor, (_, _, alinhamento), largura|
          @pdf.text_box valor.to_s, at: [x + 1.5, @y - 1.5], width: largura - 3, height: altura, size: FONTE_ITEM,
            align: alinhamento
          x += largura
        end
        @y -= altura
        @pdf.stroke { @pdf.horizontal_line(0, @largura, at: @y) }
      end
      x = 0
      larguras.each do |largura|
        @pdf.stroke { @pdf.vertical_line(topo, @y, at: x) }
        x += largura
      end
      @pdf.stroke { @pdf.vertical_line(topo, @y, at: @largura) }
      raise Error, "itens passaram do espaço da folha" if @y < limite - 0.01
    end

    def dados_adicionais
      @y = @pdf.bounds.bottom + RODAPE
      titulo "DADOS ADICIONAIS"
      complementar = [(HOMOLOGACAO if homologacao?), texto(@nfe, "n:infAdic/n:infCpl")].compact.join("\n")
      caixa(0, 380, ALTURA_DADOS_ADICIONAIS, "INFORMAÇÕES COMPLEMENTARES", complementar, size: 7)
      caixa(380, @largura - 380, ALTURA_DADOS_ADICIONAIS, "RESERVADO AO FISCO", texto(@nfe, "n:infAdic/n:infAdFisco"), size: 7)
    end

    # --- desenho ---

    def larguras_das_colunas
      fixas = COLUNAS.sum { |_, largura, _| largura.to_i }
      COLUNAS.map { |_, largura, _| largura || (@pdf.bounds.width - fixas) }
    end

    def titulo(texto)
      @y -= 2
      @pdf.text_box texto, at: [0, @y], width: @largura, height: 8, size: 6, style: :bold
      @y -= 8
    end

    def caixa_linha(altura, campos)
      fixas = campos.sum { |campo| campo[2].to_i }
      x = 0
      campos.each do |rotulo, valor, largura, opcoes|
        largura ||= @largura - fixas
        caixa(x, largura, altura, rotulo, valor, **(opcoes || {}))
        x += largura
      end
      @y -= altura
    end

    def caixa(x, largura, altura, rotulo, valor = nil, align: :left, size: 8, style: :normal)
      @pdf.stroke_rectangle([x, @y], largura, altura)
      if rotulo
        @pdf.text_box rotulo, at: [x + 2, @y - 1.5], width: largura - 4, height: 7, size: 5.5, overflow: :shrink_to_fit
      end
      return if valor.nil? || valor.to_s.empty?

      deslocamento = rotulo ? 8.5 : 2
      @pdf.text_box valor.to_s, at: [x + 2, @y - deslocamento], width: largura - 4, height: altura - deslocamento - 1,
        size: size, style: style, align: align, overflow: :shrink_to_fit
    end

    def codigo_de_barras(x, topo, largura, altura)
      modulos = CodigoBarras.modulos(chave)
      unidade = largura / modulos
      CodigoBarras.barras(chave).each do |inicio, barra|
        @pdf.fill_rectangle([x + inicio * unidade, topo], barra * unidade, altura)
      end
    end

    # --- texto ---

    def homologacao? = texto(@nfe, "n:ide/n:tpAmb") == "2"

    def numero(ide) = texto(ide, "n:nNF").rjust(9, "0").scan(/\d{3}/).join(".")

    def serie(ide) = texto(ide, "n:serie").rjust(3, "0")

    def texto(no, xpath) = no&.at_xpath(xpath, NS)&.text&.strip&.then { |t| t.empty? ? nil : t }

    def valor(no, xpath) = decimal_de(texto(no, xpath) || "0")

    def documento(no)
      if (cnpj = texto(no, "n:CNPJ"))
        "#{cnpj[0, 2]}.#{cnpj[2, 3]}.#{cnpj[5, 3]}/#{cnpj[8, 4]}-#{cnpj[12, 2]}"
      elsif (cpf = texto(no, "n:CPF"))
        "#{cpf[0, 3]}.#{cpf[3, 3]}.#{cpf[6, 3]}-#{cpf[9, 2]}"
      end
    end

    def logradouro(endereco)
      [texto(endereco, "n:xLgr"), texto(endereco, "n:nro"), texto(endereco, "n:xCpl")].compact.join(", ")
    end

    def cep(c) = c && "#{c[0, 5]}-#{c[5, 3]}"

    def decimal_de(texto)
      BigDecimal(texto.to_s)
    rescue ArgumentError
      raise Error, "valor numérico inválido: #{texto.inspect}"
    end

    # DF has no daylight saving time: local time is always UTC-3.
    def hora_local(no, xpath)
      iso = texto(no, xpath)
      Time.iso8601(iso.to_s).getlocal("-03:00")
    rescue ArgumentError
      raise Error, "#{xpath.gsub("n:", "")} ausente ou inválido: #{iso.inspect}"
    end

    def data(hora) = hora.strftime("%d/%m/%Y")

    def data_hora(hora) = hora.strftime("%d/%m/%Y %H:%M:%S")

    def dinheiro(valor) = formatar(decimal_de(valor), 2)

    def unitario(valor) = formatar(decimal_de(valor), [casas(valor), 2].max)

    def quantidade(valor) = formatar(decimal_de(valor), casas(valor))

    def casas(valor) = decimal_de(valor).to_s("F").split(".").last.sub(/0+\z/, "").size

    def formatar(numero, casas)
      inteiro, fracao = numero.round(casas, BigDecimal::ROUND_HALF_UP).to_s("F").split(".")
      inteiro = inteiro.reverse.scan(/\d{1,3}/).join(".").reverse
      casas.zero? ? inteiro : "#{inteiro},#{fracao.ljust(casas, "0")}"
    end
  end
end
