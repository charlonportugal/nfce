# frozen_string_literal: true

require_relative "nfce/version"

module Nfce
  CA_FILE = File.expand_path("nfce/ca/icp_brasil.pem", __dir__)
end

require_relative "nfce/error"
require_relative "nfce/certificado"
require_relative "nfce/schema"

require_relative "nfce/chave"
require_relative "nfce/valores"
require_relative "nfce/inscricao_estadual"
require_relative "nfce/nota"
require_relative "nfce/signer"
require_relative "nfce/qr_code"
require_relative "nfce/result"
require_relative "nfce/client"
require_relative "nfce/ambiente_nacional"
require_relative "nfce/danfce"
require_relative "nfce/codigo_barras"
require_relative "nfce/danfe"
