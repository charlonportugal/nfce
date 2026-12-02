require_relative "lib/nfce/version"

Gem::Specification.new do |spec|
  spec.name = "nfce"
  spec.version = Nfce::VERSION
  spec.authors = ["Acervo Tecnologia"]
  spec.email = ["pedro@acervotecnologia.com.br"]
  spec.summary = "Cliente Ruby da NFC-e e da NF-e 4.00"
  spec.description = "Valida XML NFC-e e NF-e com os XSDs oficiais e usa certificado A1. Sem Rails."
  spec.homepage = "https://github.com/ptec3000/nfce"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 4.0"
  spec.files = Dir.chdir(__dir__) do
    `git ls-files -z`.split("\x0").select do |path|
      path.start_with?("lib/", "assets/") || %w[LICENSE README.md CHANGELOG.md].include?(path)
    end
  end
  spec.metadata = {
    "source_code_uri" => "https://github.com/ptec3000/nfce",
    "rubygems_mfa_required" => "true"
  }
  spec.add_dependency "nokogiri", "~> 1.16"
  spec.add_dependency "bigdecimal"
  spec.add_dependency "base64"
  spec.add_dependency "prawn", "~> 2.5"
  spec.add_dependency "rqrcode", "~> 3.0"
end
