# frozen_string_literal: true

require "bigdecimal"
require "time"
require "nokogiri"
require "prawn"
require "rqrcode"
require_relative "error"

module Nfce
  # DANFE NFC-e (cupom de 80 mm) built from an authorized nfeProc, following the
  # Manual de Padrões Técnicos do DANFE NFC-e e QR Code 6.0 (divisions I to IX,
  # QR Code centered as in its figure 1B). One page whose height follows the content.
  class Danfce
    NS = {"n" => "http://www.portalfiscal.inf.br/nfe"}.freeze
    FONT_DIR = File.expand_path("../../assets/fonts", __dir__)
    MM = 72 / 25.4
    LARGURA = 80 * MM
    MARGEM = 4 * MM
    FONTE = 7.5
    FONTE_MINIMA = 6.5
    QR_CONTEUDO = 26 * MM
    QR_MARGEM = QR_CONTEUDO / 8 # quiet zone: 10% of the total side (manual 3.4)
    HOMOLOGACAO = "EMITIDA EM AMBIENTE DE HOMOLOGAÇÃO –\nSEM VALOR FISCAL"
    # Only the tPag codes confirmed in the official tables; any other prints xPag or "Outros".
    FORMAS_PAGAMENTO = {"01" => "Dinheiro", "03" => "Cartão de crédito", "04" => "Cartão de débito", "17" => "Pix"}.freeze
    AUTORIZADA = %w[100 150].freeze

    def initialize(xml_nfeproc)
      doc = Nokogiri::XML(xml_nfeproc) { |config| config.strict.nonet }
      @nfe = doc.at_xpath("//n:NFe/n:infNFe", NS)
      @supl = doc.at_xpath("//n:NFe/n:infNFeSupl", NS)
      @prot = doc.at_xpath("//n:protNFe/n:infProt", NS)
      raise Error, "infNFe ausente" unless @nfe
      raise Error, "Id da NFC-e inválido" unless @nfe["Id"]&.match?(/\ANFe\d{44}\z/)
      raise Error, "CNPJ do emitente inválido" unless texto(@nfe, "n:emit/n:CNPJ")&.match?(/\A\d{14}\z/)
      %w[nNF serie].each do |campo|
        raise Error, "ide/#{campo} ausente ou inválido" unless texto(@nfe, "n:ide/n:#{campo}")&.match?(/\A\d+\z/)
      end
      raise Error, "total/ICMSTot ausente" unless @nfe.at_xpath("n:total/n:ICMSTot", NS)
      raise Error, "infNFeSupl (QR Code) ausente" unless @supl && qr_code_url
      raise Error, "protNFe ausente: o DANFE NFC-e precisa da NFC-e autorizada" unless @prot && texto(@prot, "n:nProt")
      raise Error, "Chave do protocolo difere da chave da NFC-e" unless texto(@prot, "n:chNFe") == @nfe["Id"].delete_prefix("NFe")
      status = texto(@prot, "n:cStat")
      raise Error, "NFC-e não autorizada (cStat #{status || "ausente"})" unless AUTORIZADA.include?(status)
      @emitida_em = hora_local(@nfe, "n:ide/n:dhEmi")
      @autorizada_em = hora_local(@prot, "n:dhRecbto")
    rescue Nokogiri::XML::SyntaxError => error
      raise Error, "XML inválido: #{error.message}"
    end

    # The exact text encoded in the printed QR Code (infNFeSupl/qrCode).
    def qr_code_url = texto(@supl, "n:qrCode")

    def render
      rascunho = documento(100_000)
      desenhar(rascunho)
      altura = rascunho.bounds.height - rascunho.cursor + 2 * MARGEM
      pdf = documento(altura.ceil)
      desenhar(pdf)
      pdf.render
    end

    private

    def documento(altura)
      pdf = Prawn::Document.new(page_size: [LARGURA, altura], margin: MARGEM,
        info: {Title: "DANFE NFC-e #{chave}", Creator: "nfce"})
      pdf.font_families.update("Liberation" => {
        normal: File.join(FONT_DIR, "LiberationSans-Regular.ttf"),
        bold: File.join(FONT_DIR, "LiberationSans-Bold.ttf")
      })
      pdf.font("Liberation", size: FONTE)
      pdf.default_leading = 0.8
      pdf.line_width = 0.6
      pdf
    end

    def desenhar(pdf)
      @pdf = pdf
      cabecalho
      aviso_homologacao
      itens
      totais
      consulta_chave
      consumidor
      identificacao
      mensagem_fiscal
      desenhar_qr_code
      mensagem_contribuinte
    end

    # Divisão I
    def cabecalho
      emit = @nfe.at_xpath("n:emit", NS)
      @pdf.text texto(emit, "n:xNome"), style: :bold, size: 9, align: :center
      @pdf.move_down 1
      documentos = ["CNPJ: #{cnpj(texto(emit, "n:CNPJ"))}", ("IE: #{texto(emit, "n:IE")}" if texto(emit, "n:IE"))]
      @pdf.text documentos.compact.join("   "), align: :center
      @pdf.text endereco(emit.at_xpath("n:enderEmit", NS)), align: :center
      @pdf.move_down 3
      @pdf.text "Documento Auxiliar da Nota Fiscal de Consumidor Eletrônica", size: 7, align: :center
      separador
    end

    def aviso_homologacao
      return unless homologacao?

      @pdf.text HOMOLOGACAO, style: :bold, size: 9, align: :center
      separador
    end

    # Divisão II
    def itens
      @pdf.font_size(7) do
        @pdf.text "Código  Descrição", style: :bold
        linha("Qtde UN x Vl Unit", "Vl Total", style: :bold, recuo: 10)
      end
      @pdf.move_down 2
      @nfe.xpath("n:det", NS).each do |det|
        prod = det.at_xpath("n:prod", NS)
        @pdf.text "#{texto(prod, "n:cProd")}  #{texto(prod, "n:xProd")}"
        quantidade = "#{quantidade(texto(prod, "n:qCom"))} #{texto(prod, "n:uCom")} x #{unitario(texto(prod, "n:vUnCom"))}"
        linha(quantidade, dinheiro(texto(prod, "n:vProd")), recuo: 10)
        desconto = valor(prod, "n:vDesc")
        linha("Desconto", "-#{dinheiro(desconto)}", recuo: 10, size: 7) if desconto.positive?
        @pdf.move_down 2.5
      end
      separador
    end

    # Divisão III
    def totais
      tot = @nfe.at_xpath("n:total/n:ICMSTot", NS)
      acrescimos = %w[vFrete vSeg vOutro].sum(BigDecimal(0)) { |campo| valor(tot, "n:#{campo}") }
      desconto = valor(tot, "n:vDesc")
      ajuste = acrescimos.positive? || desconto.positive?
      linha("Qtde. total de itens", @nfe.xpath("n:det", NS).size.to_s)
      linha("Valor total R$", dinheiro(texto(tot, "n:vProd")), style: (ajuste ? :normal : :bold))
      linha("Acréscimos R$", dinheiro(acrescimos)) if acrescimos.positive?
      linha("Desconto R$", dinheiro(desconto)) if desconto.positive?
      linha("Valor a Pagar R$", dinheiro(texto(tot, "n:vNF")), style: :bold, size: 9) if ajuste
      @pdf.move_down 4
      linha("FORMA PAGAMENTO", "VALOR PAGO R$", style: :bold, size: 7)
      @nfe.xpath("n:pag/n:detPag", NS).each do |det_pag|
        forma = FORMAS_PAGAMENTO.fetch(texto(det_pag, "n:tPag")) { texto(det_pag, "n:xPag") || "Outros" }
        linha(forma, dinheiro(texto(det_pag, "n:vPag")))
      end
      troco = valor(@nfe, "n:pag/n:vTroco")
      linha("Troco R$", dinheiro(troco)) if troco.positive?
      separador
    end

    # Divisão IV
    def consulta_chave
      @pdf.text "Consulte pela Chave de Acesso em", style: :bold, align: :center
      @pdf.text texto(@supl, "n:urlChave").to_s, align: :center
      @pdf.move_down 1
      grupos = chave.scan(/\d{4}/).join(" ")
      tamanho = [FONTE, (@pdf.bounds.width / @pdf.width_of(grupos, size: 1)).floor(1)].min
      raise Error, "chave de acesso não cabe em #{FONTE_MINIMA} pt" if tamanho < FONTE_MINIMA

      @pdf.text grupos, size: tamanho, align: :center
      separador
    end

    # Divisão VI
    def consumidor
      dest = @nfe.at_xpath("n:dest", NS)
      documento = dest && (
        (texto(dest, "n:CPF") && "CPF: #{cpf(texto(dest, "n:CPF"))}") ||
        (texto(dest, "n:CNPJ") && "CNPJ: #{cnpj(texto(dest, "n:CNPJ"))}") ||
        (texto(dest, "n:idEstrangeiro") && "Id. Estrangeiro: #{texto(dest, "n:idEstrangeiro")}"))
      unless documento
        @pdf.text "CONSUMIDOR NÃO IDENTIFICADO", style: :bold, align: :center
        return
      end

      @pdf.text "CONSUMIDOR #{documento}", style: :bold, align: :center
      @pdf.text texto(dest, "n:xNome"), align: :center if texto(dest, "n:xNome")
      endereco = dest.at_xpath("n:enderDest", NS)
      @pdf.text endereco(endereco), align: :center if endereco
    end

    # Divisão VII
    def identificacao
      ide = @nfe.at_xpath("n:ide", NS)
      @pdf.move_down 3
      @pdf.formatted_text [
        {text: "NFC-e nº #{texto(ide, "n:nNF").rjust(9, "0")}  ", styles: [:bold]},
        {text: "Série #{texto(ide, "n:serie").rjust(3, "0")}  ", styles: [:bold]},
        {text: data_hora(@emitida_em)}
      ], align: :center
      @pdf.formatted_text [{text: "Protocolo de autorização: ", styles: [:bold]}, {text: texto(@prot, "n:nProt")}],
        align: :center
      @pdf.formatted_text [{text: "Data de autorização: ", styles: [:bold]}, {text: data_hora(@autorizada_em)}],
        align: :center
    end

    # Divisão VIII
    def mensagem_fiscal
      fisco = texto(@nfe, "n:infAdic/n:infAdFisco")
      return unless homologacao? || fisco

      @pdf.move_down 4
      @pdf.text HOMOLOGACAO, style: :bold, size: 8.5, align: :center if homologacao?
      @pdf.text fisco, align: :center if fisco
    end

    # Divisão V, centered (figure 1B of the manual).
    def desenhar_qr_code
      modulos = RQRCode::QRCode.new(qr_code_url, level: :m).modules
      unidade = QR_CONTEUDO / modulos.size
      esquerda = (@pdf.bounds.width - QR_CONTEUDO) / 2
      @pdf.move_down QR_MARGEM
      topo = @pdf.cursor
      modulos.each_with_index do |linha, i|
        coluna = 0
        linha.chunk_while { |a, b| a == b }.each do |corrida|
          if corrida.first
            # Overlaps the row below a little, so anti-aliased previews show no seams between rows.
            @pdf.rectangle([esquerda + coluna * unidade, topo - i * unidade], corrida.size * unidade,
              unidade + ((i < modulos.size - 1) ? 0.15 : 0))
          end
          coluna += corrida.size
        end
      end
      @pdf.fill
      @pdf.move_down QR_CONTEUDO + QR_MARGEM
    end

    # Divisão IX
    def mensagem_contribuinte
      complementar = texto(@nfe, "n:infAdic/n:infCpl")
      tributos = valor(@nfe, "n:total/n:ICMSTot/n:vTotTrib")
      @pdf.text complementar, size: 7, align: :center if complementar
      return unless tributos.positive?

      @pdf.text "Tributos totais incidentes (Lei Federal 12.741/2012): R$ #{dinheiro(tributos)}", size: 7, align: :center
    end

    def linha(esquerda, direita, style: :normal, size: FONTE, recuo: 0)
      @pdf.font_size(size) do
        largura_direita = @pdf.width_of(direita, style: style) + 2
        topo = @pdf.cursor
        @pdf.text_box direita, at: [@pdf.bounds.width - largura_direita, topo], width: largura_direita,
          style: style, align: :right, single_line: true
        @pdf.indent(recuo, largura_direita + 4) { @pdf.text esquerda, style: style }
      end
    end

    def separador
      @pdf.move_down 3
      @pdf.dash(1.5, space: 1.5)
      @pdf.stroke_horizontal_rule
      @pdf.undash
      @pdf.move_down 4
    end

    def homologacao? = texto(@nfe, "n:ide/n:tpAmb") == "2"

    def chave = @nfe["Id"].delete_prefix("NFe")

    def texto(no, xpath) = no.at_xpath(xpath, NS)&.text&.strip&.then { |t| t.empty? ? nil : t }

    def valor(no, xpath) = numero(texto(no, xpath) || "0")

    def numero(texto)
      BigDecimal(texto.to_s)
    rescue ArgumentError
      raise Error, "valor numérico inválido: #{texto.inspect}"
    end

    def endereco(ender)
      rua = [texto(ender, "n:xLgr"), texto(ender, "n:nro"), texto(ender, "n:xCpl"), texto(ender, "n:xBairro")]
      cidade = [texto(ender, "n:xMun"), texto(ender, "n:UF")].compact.join(" - ")
      cep = texto(ender, "n:CEP")&.then { |c| "CEP #{c[0, 5]}-#{c[5, 3]}" }
      [*rua, cidade, cep].compact.reject(&:empty?).join(", ")
    end

    def cnpj(d) = "#{d[0, 2]}.#{d[2, 3]}.#{d[5, 3]}/#{d[8, 4]}-#{d[12, 2]}"

    def cpf(d) = "#{d[0, 3]}.#{d[3, 3]}.#{d[6, 3]}-#{d[9, 2]}"

    # DF has no daylight saving time: local time is always UTC-3.
    def hora_local(no, xpath)
      iso = texto(no, xpath)
      Time.iso8601(iso.to_s).getlocal("-03:00")
    rescue ArgumentError
      raise Error, "#{xpath.gsub("n:", "")} ausente ou inválido: #{iso.inspect}"
    end

    def data_hora(hora) = hora.strftime("%d/%m/%Y %H:%M:%S")

    def dinheiro(valor) = decimal(numero(valor), 2)

    def unitario(valor) = decimal(numero(valor), [casas(valor), 2].max)

    def quantidade(valor) = decimal(numero(valor), casas(valor))

    def casas(valor) = numero(valor).to_s("F").split(".").last.sub(/0+\z/, "").size

    def decimal(numero, casas)
      inteiro, fracao = numero.round(casas, BigDecimal::ROUND_HALF_UP).to_s("F").split(".")
      inteiro = inteiro.reverse.scan(/\d{1,3}/).join(".").reverse
      casas.zero? ? inteiro : "#{inteiro},#{fracao.ljust(casas, "0")}"
    end
  end
end
