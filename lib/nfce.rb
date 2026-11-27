require_relative "nfce/version"

module Nfce
  CA_FILE = File.expand_path("nfce/ca/icp_brasil.pem", __dir__)
end

require_relative "nfce/error"
require_relative "nfce/certificado"
require_relative "nfce/schema"
