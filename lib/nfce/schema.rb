# frozen_string_literal: true

require_relative "error"
require "nokogiri"

module Nfce
  module Schema
    class Invalid < Error
      attr_reader :errors

      def initialize(errors)
        @errors = errors
        super(errors.join("\n"))
      end
    end

    ROOT = "schemas"
    PL = "PL_010h_v1.03"
    SCHEMAS = {
      nfe: "#{PL}/NFe/nfe_v4.00.xsd",
      envi_nfe: "#{PL}/NFe/enviNFe_v4.00.xsd",
      cons_sit: "#{PL}/NFe/consSitNFe_v4.00.xsd",
      cons_stat: "#{PL}/NFe/consStatServ_v4.00.xsd",
      env_evento_canc: "#{PL}/Evento/envEventoCancNFe_v1.00.xsd",
      env_evento: "#{PL}/Evento/envEvento_v1.00.xsd",
      evento_cce: "#{PL}/Evento/e110110_v1.00.xsd",
      evento_210200: "#{PL}/Evento/e210200_v1.00.xsd",
      evento_210210: "#{PL}/Evento/e210210_v1.00.xsd",
      evento_210220: "#{PL}/Evento/e210220_v1.00.xsd",
      evento_210240: "#{PL}/Evento/e210240_v1.00.xsd",
      dist_dfe: "PL_NFeDistDFe_104/distDFeInt_v1.01.xsd",
      inut: "#{PL}/NFe/inutNFe_v4.00.xsd"
    }.freeze

    def self.validate!(xml, kind)
      schema = schema_for(kind)
      document = Nokogiri::XML(xml) { |config| config.strict.nonet }
      errors = schema.validate(document)
      raise Invalid.new(errors) unless errors.empty?
    rescue Nokogiri::XML::SyntaxError => error
      raise Invalid.new([error])
    end

    def self.schema_for(kind)
      path = SCHEMAS.fetch(kind) { raise ArgumentError, "Schema desconhecido: #{kind.inspect}" }
      @schemas ||= {}
      @schemas[kind] ||= File.open(File.expand_path("#{ROOT}/#{path}", __dir__)) do |file|
        Nokogiri::XML::Schema(file, Nokogiri::XML::ParseOptions::DEFAULT_SCHEMA | Nokogiri::XML::ParseOptions::NONET)
      end
    end
    private_class_method :schema_for
  end
end
