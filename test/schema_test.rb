require_relative "test_helper"

class NfceSchemaTest < Minitest::Test
  KINDS = {
    nfe: "NFe",
    envi_nfe: "enviNFe",
    cons_sit: "consSitNFe",
    cons_stat: "consStatServ",
    env_evento_canc: "envEvento",
    inut: "inutNFe"
  }.freeze

  def test_schema_recusa_xml_sem_infNFe
    error = assert_raises(Nfce::Schema::Invalid) do
      Nfce::Schema.validate!(%(<NFe xmlns="http://www.portalfiscal.inf.br/nfe"/>), :nfe)
    end
    assert_match(/infNFe/, error.message)
    refute_empty error.errors
  end

  def test_schema_valida_todos_os_seis_tipos
    KINDS.each do |kind, root|
      error = assert_raises(Nfce::Schema::Invalid, "#{kind} não pode aceitar raiz vazia") do
        Nfce::Schema.validate!(%(<#{root} xmlns="http://www.portalfiscal.inf.br/nfe"/>), kind)
      end
      refute_empty error.errors
      refute_match(/failed to load/i, error.message)
      refute_match(/No matching global declaration/i, error.message)
    end
  end

  def test_schema_aceita_consultas_validas
    stat = '<consStatServ xmlns="http://www.portalfiscal.inf.br/nfe" versao="4.00"><tpAmb>2</tpAmb><cUF>53</cUF><xServ>STATUS</xServ></consStatServ>'
    sit = '<consSitNFe xmlns="http://www.portalfiscal.inf.br/nfe" versao="4.00"><tpAmb>2</tpAmb><xServ>CONSULTAR</xServ><chNFe>11111111111111111111111111111111111111111111</chNFe></consSitNFe>'
    assert_nil Nfce::Schema.validate!(stat, :cons_stat)
    assert_nil Nfce::Schema.validate!(sit, :cons_sit)
  end

  def test_schema_recusa_uf_invalida_na_consulta_status
    xml = '<consStatServ xmlns="http://www.portalfiscal.inf.br/nfe" versao="4.00"><tpAmb>2</tpAmb><cUF>99</cUF><xServ>STATUS</xServ></consStatServ>'
    error = assert_raises(Nfce::Schema::Invalid) { Nfce::Schema.validate!(xml, :cons_stat) }
    assert_match(/cUF/, error.message)
  end

  def test_schema_recusa_xml_malformado
    error = assert_raises(Nfce::Schema::Invalid) { Nfce::Schema.validate!("<NFe>", :nfe) }
    refute_empty error.errors
  end

  def test_schema_recusa_tipo_desconhecido
    assert_raises(ArgumentError) { Nfce::Schema.validate!("<NFe/>", :desconhecido) }
  end

  def test_schema_compila_importacoes_relativas_e_faz_cache
    schema = Nfce::Schema.send(:schema_for, :envi_nfe)
    assert_instance_of Nokogiri::XML::Schema, schema
    assert_same schema, Nfce::Schema.send(:schema_for, :envi_nfe)
  end

  def test_schema_parse_rejeita_entidade_externa
    xml = '<!DOCTYPE NFe [<!ENTITY xxe SYSTEM "file:///etc/passwd">]><NFe xmlns="http://www.portalfiscal.inf.br/nfe">&xxe;</NFe>'
    error = assert_raises(Nfce::Schema::Invalid) { Nfce::Schema.validate!(xml, :nfe) }
    refute_match(/root:/, error.message)
  end
end
