# nfce

Cliente Ruby da **NFC-e 4.00 (modelo 65)** e da **NF-e 4.00 (modelo 55)** para empresas do Simples Nacional no Distrito Federal, sem Rails. Monta e valida a nota com os XSDs oficiais, assina com certificado A1, acrescenta o QR Code (NFC-e), conversa com a SVRS e gera o DANFE NFC-e em PDF de 80 mm ou o DANFE A4 da NF-e.

## Escopo desta versão

- Somente emitente do **DF (cUF 53)**, **CRT 1** e itens com **CSOSN 102 ou 500**. Para CSOSN 500, informe CEST; a gem valida CFOP compatível.
- Emissão normal e síncrona (`tpEmis=1`), consulta, cancelamento e inutilização. **Não há contingência offline.**
- Emissões a partir de **01/03/2027** são recusadas: IBS/CBS ainda não está implementado.
- O QR Code online usa v3 por padrão, sem CSC. Se a SEFAZ devolver **407**, configure CSC e refaça a *mesma* nota com QR Code v2. Não crie outro número nem outra chave para essa tentativa.
- A gem não escolhe números de NFC-e, não guarda notas ou protocolos e não decide regras do negócio. O app deve persistir os dados de emissão e consultar seu contador sobre tributação, inclusive a ST no CSOSN 500.

As decisões e fontes fiscais estão em [docs/fontes.md](docs/fontes.md).

## Instalação

Requer Ruby 4.0 ou superior. No `Gemfile`:

```ruby
gem "nfce", github: "ptec3000/nfce", tag: "v0.2.0"
```

Execute `bundle install`. Use seu próprio certificado A1 e dados de emitente habilitado no ambiente escolhido. A tag `v0.2.0` precisa existir no GitHub para a instalação acima funcionar.

## Começo rápido

O exemplo usa variáveis de ambiente para os dados da sua loja e um arquivo privado para a senha. Ajuste número, série, item e pagamento para cada venda. Primeiro use `:homologacao`; não trate uma nota de teste como venda real.

```ruby
require "nfce"

certificado = Nfce::Certificado.new(
  pfx: File.binread(ENV.fetch("NFCE_PFX")),
  senha: File.read(ENV.fetch("NFCE_SENHA_FILE")).chomp
)

nota = Nfce::Nota.new(
  ambiente: :homologacao,
  emitente: {
    cnpj: ENV.fetch("NFCE_CNPJ"), ie: ENV.fetch("NFCE_IE"),
    razao_social: ENV.fetch("NFCE_RAZAO_SOCIAL"),
    logradouro: ENV.fetch("NFCE_LOGRADOURO"), numero: ENV.fetch("NFCE_NUMERO"),
    bairro: ENV.fetch("NFCE_BAIRRO"), cep: ENV.fetch("NFCE_CEP")
  },
  serie: 1, numero: 1, emitida_em: Time.now,
  itens: [{
    codigo: "PRODUTO-1", descricao: "Produto de exemplo", ncm: "95049090",
    cfop: "5102", csosn: "102", unidade: "UN",
    quantidade: "1", valor_unitario: "10.00"
  }],
  pagamentos: [{forma: :pix, valor: "10.00"}]
)

assinado = Nfce::Signer.new(certificado).sign(nota.to_xml, node: "infNFe")
enviado = Nfce::QrCode.anexar(assinado, ambiente: :homologacao)
cliente = Nfce::Client.new(certificado: certificado, ambiente: :homologacao)
resultado = cliente.autorizar(enviado)

case resultado.status
when :authorized
  File.binwrite("nota.xml", resultado.xml) # nfeProc autorizado
  File.binwrite("danfce.pdf", Nfce::Danfce.new(resultado.xml).render)
  puts resultado.chave
when :denied
  File.binwrite("nota-denegada.xml", resultado.xml) # preserve o protNFe e o protocolo
  warn "Uso denegado #{resultado.codigo}: #{resultado.motivo}; nunca inutilize este número"
when :duplicate
  # Consulte a chave original e recupere a situação antes de seguir.
  warn "Nota já recebida: #{resultado.codigo} #{resultado.motivo}"
when :rejected
  warn "Rejeição #{resultado.codigo}: #{resultado.motivo}"
  # Em 539, consulte resultado.chave_existente quando presente; nunca inutilize 539.
when :error
  warn "Resultado incerto: #{resultado.motivo}; consulte #{nota.chave} antes de reenviar"
end
```

Guarde `nota.chave`, `nota.codigo_numerico`, o XML enviado e o resultado. Uma nova tentativa da mesma venda deve manter a mesma série, número, data de emissão, código numérico e chave. A SEFAZ pode rejeitar `dhEmi` antigo; não altere uma nota já autorizada.

`ambiente:` aceita `:homologacao` ou `:producao` em `Nota.new`, `QrCode.anexar` e `Client.new`. Os três valores devem coincidir. O cliente recusa uma nota cujo `tpAmb` não corresponda ao seu ambiente. A homologação troca o texto do primeiro produto e do consumidor identificado pelos textos obrigatórios da SEFAZ.

Para consultar depois de uma resposta incerta, passe o mesmo XML que foi enviado, com a chave correspondente. Sem `xml_enviado:`, a consulta informa a autorização e o protocolo, mas não tem o XML da nota para formar `nfeProc` e gerar o DANFE:

```ruby
consulta = cliente.consultar(nota.chave, xml_enviado: enviado)
if consulta.status == :authorized && consulta.xml
  File.binwrite("danfce.pdf", Nfce::Danfce.new(consulta.xml).render)
end
```

O DANFE só pode ser gerado de um `nfeProc` autorizado (cStat 100 ou 150), com protocolo da mesma chave da nota. Para rejeição **407**, obtenha o CSC no ambiente correto e faça `Nfce::QrCode.anexar(assinado, ambiente: :homologacao, csc: {id: 1, codigo: ENV.fetch("NFCE_CSC")})` antes de autorizar novamente.

## NF-e (modelo 55): venda para empresa no DF

A mesma `Nfce::Nota`, com `modelo: 55` e o destinatário completo no lugar do `comprador`. Esta versão emite só venda dentro do DF (destinatário com código IBGE 5300108), sem frete (`modFrete` 9), com CSOSN 102 ou 500. O XML da NFC-e não muda: `modelo:` vale 65 quando omitido.

```ruby
nota = Nfce::Nota.new(
  modelo: 55, ambiente: :homologacao, emitente: emitente, serie: 1, numero: 1, emitida_em: Time.now,
  destinatario: {
    documento: "12.ABC.345/01DE-35", # CNPJ numérico ou alfanumérico, ou CPF
    nome: "Cliente Ltda", indicador_ie: :contribuinte, ie: "0730000100109", # :isento ou :nao_contribuinte, sem ie
    email: "compras@example.org", logradouro: "SCS Quadra 2", numero: "S/N", complemento: "Bloco C",
    bairro: "Asa Sul", municipio_ibge: "5300108", uf: "DF", cep: "70302000"
  },
  consumidor_final: false, # indFinal; :nao_contribuinte exige true
  presenca: :presencial,   # indPres: :presencial, :internet, :telefone ou :outros
  itens: [{codigo: "1", descricao: "Jogo", ncm: "95049090", cfop: "5102", csosn: "102", unidade: "UN",
           quantidade: "1", valor_unitario: "20.00"}],
  pagamentos: [{forma: :pix, valor: "20.00"}]
)

assinado = Nfce::Signer.new(certificado).sign(nota.to_xml, node: "infNFe") # sem QR Code
cliente = Nfce::Client.new(certificado: certificado, ambiente: :homologacao, modelo: 55) # hosts da NF-e da SVRS
resultado = cliente.autorizar(assinado)
File.binwrite("danfe.pdf", Nfce::Danfe.new(resultado.xml).render) if resultado.status == :authorized
```

Consulta, cancelamento e inutilização são os mesmos métodos, com o cliente de `modelo: 55`. A NF-e tem também a carta de correção (evento 110110), que a NFC-e não tem:

```ruby
cliente.corrigir(chave: nota.chave, cnpj: emitente[:cnpj], sequencia: 1,
  correcao: "Complemento do endereço do destinatário: Bloco C, sala 4")
```

`sequencia` começa em 1 e cresce a cada carta da mesma nota (até 20). Cada carta substitui a anterior, então o texto deve repetir as correções que continuam valendo. `:corrected` traz `protocolo` e o `procEventoNFe` em `xml`; `:duplicate` (573) indica sequência já usada.

## NF-e recebidas: Distribuição DF-e e manifestação (Ambiente Nacional)

Para buscar na Sefaz a NF-e de uma compra (a empresa é a destinatária), com o certificado A1 da própria empresa:

```ruby
an = Nfce::AmbienteNacional.new(certificado: certificado, ambiente: :homologacao)
resposta = an.por_chave(chave: chave_do_danfe, cnpj: cnpj_da_empresa)
# :found (138) traz resposta.documentos: Documento(nsu, tipo, schema, chave, xml)
#   tipo :resumo (resNFe) antes da manifestação; :completa (nfeProc) depois

an.manifestar(tipo: :ciencia, chave: chave_do_danfe, cnpj: cnpj_da_empresa) # 210210, libera o XML completo
an.por_nsu(ultimo_nsu: 0, cnpj: cnpj_da_empresa) # tudo o que chegou depois do último NSU (distNSU)
```

- `por_chave` e `por_nsu` devolvem `Nfce::AmbienteNacional::Resposta` com `status` `:found` (138), `:none` (137),
  `:blocked` (656), `:rejected` (outra recusa, como 217, 632, 640, 641, 653 e 654) ou `:error` (rede), além de
  `codigo`, `motivo`, `ultimo_nsu`, `maximo_nsu` e `documentos`. O `docZip` já vem aberto (gzip + base64).
- `manifestar` aceita `:confirmacao` (210200), `:ciencia` (210210), `:desconhecimento` (210220, justificativa
  opcional) e `:nao_realizada` (210240, justificativa de 15 a 255 caracteres). Devolve `Nfce::Result` com `:registered`
  (135 ou 136, com o `procEventoNFe` em `xml`), `:duplicate` (573), `:rejected` ou `:error`.
- **Uso indevido** (NT 2014.002 v1.40, item 3.11.4): no máximo 20 consultas por chave ou por NSU por hora por CNPJ;
  no `distNSU`, esperar 1 hora depois de 137 e sempre continuar do `ultimo_nsu` devolvido. A 656 bloqueia o CNPJ por
  1 hora, e consultar antes zera o tempo. Quem chama controla a cota; a gema só devolve `:blocked`.
- Só NF-e (modelo 55) é distribuída, e só por 90 dias depois de chegar ao Ambiente Nacional.
- Os servidores do Ambiente Nacional usam outra cadeia TLS que a SVRS (`lib/nfce/ca/ambiente_nacional.pem`).

## Resultados e ações do app

Cada método de `Client` devolve um `Nfce::Result`, com `status`, `codigo` (cStat), `motivo`, `chave`, `chave_existente`, `protocolo`, `autorizada_em`, `xml`, `request_xml` e `http_status` conforme a resposta. `retryable?` é verdadeiro apenas quando `status == :error`; essa indicação não dispensa as restrições de retry abaixo.

| Método | Status possíveis | Ação do app |
| --- | --- | --- |
| `status_servico` | `:ok` (107), `:error` | `:ok`: serviço operando. `:error`: registrar `codigo`/`motivo`, aguardar e consultar de novo. |
| `autorizar(xml)` | `:authorized` (100 ou 150), `:denied` (110, 301 ou 302), `:duplicate` (204), `:rejected`, `:error` | `:authorized`: persistir chave, protocolo e `xml` e só então entregar o DANFE. `:denied`: persistir chave, protocolo e `xml`; a SEFAZ registrou o número, que nunca pode ser inutilizado. `:duplicate`: consultar a mesma chave. `:rejected`: corrigir a causa; em 407 usar QR v2 com CSC; em 539 consultar a chave existente, sem inutilizar. `:error`: consultar a chave antes de eventual reenvio do mesmo XML. |
| `consultar(chave, xml_enviado: nil)` | `:authorized` (100 ou 150), `:denied` (110, 301 ou 302), `:canceled` (101 ou evento de cancelamento vinculado), `:not_found` (217), `:error` | `:authorized`: guardar protocolo e situação; o `nfeProc` só é montado com `xml_enviado:` da mesma chave. `:denied`: guardar protocolo e, com `xml_enviado:` da mesma chave, o `nfeProc`; nunca inutilizar o número. `:canceled`: marcar cancelada e guardar o XML de cancelamento se vier. `:not_found`: conferir chave e contexto antes de nova emissão. `:error`: investigar ou repetir mais tarde. |
| `cancelar(chave:, protocolo:, cnpj:, justificativa:)` | `:canceled` (135 ou 155), `:duplicate` (218 ou 573), `:rejected`, `:error` | `:canceled`: guardar protocolo e evento. `:duplicate`: consultar a chave para confirmar o cancelamento. `:rejected`: corrigir ou informar a recusa. `:error`: consultar a chave antes de repetir o evento. |
| `corrigir(chave:, cnpj:, correcao:, sequencia:)` (só NF-e) | `:corrected` (135), `:duplicate` (573), `:rejected`, `:error` | `:corrected`: guardar protocolo e evento. `:duplicate`: a sequência já foi usada; consultar antes de mandar a próxima. `:rejected`: mostrar o motivo. `:error`: repetir a mesma sequência. |
| `inutilizar(cnpj:, serie:, numero_inicial:, numero_final:, justificativa:, ano:)` | `:inutilized` (102, 256 ou 563), `:number_in_use` (241), `:rejected`, `:error` | `:inutilized`: registrar a faixa e o protocolo quando disponível. `:number_in_use`: verificar a nota que usou o número; não marcar a faixa como inutilizada. `:rejected`: corrigir/investigar. `:error`: consultar o estado antes de novo pedido. |

`resultado.chave_existente` contém a chave de 44 dígitos extraída de `[chNFe:…]` na rejeição **539**, ou `nil` se a SEFAZ não a informou. A rejeição 539 significa que o número já está ligado a **outra chave**. O app deve consultar essa chave e reconciliar a venda; **nunca inutilize o número depois de 539**. Considere inutilizar um número apenas depois de `:not_found` ou `:rejected` (exceto 539), após conferir que nenhuma nota o utilizou. Nunca inutilize após `:error` ou `:duplicate`. `:not_found` isolado não prova que uma emissão anterior falhou.

Em `:error`, use tentativas limitadas com espera crescente (*backoff*) e registre o resultado para investigação. **Pare as tentativas automáticas se `codigo == 656` (consumo indevido) ou `codigo` estiver entre 280 e 290 (erros de certificado)**, mesmo que `retryable?` seja verdadeiro. Em emissão incerta, consulte antes de reenviar; se ainda precisar reenviar, use o XML original.

## Erros locais

- `Nfce::Nota::Invalid` indica dados inválidos da nota; `erros` traz as mensagens que o app pode mostrar ou registrar.
- `Nfce::Error` e subclasses, como `Nfce::Certificado::Invalid` e `Nfce::Schema::Invalid`, indicam problemas ao abrir certificado, validar XML, assinar ou montar o DANFE. Trate conforme a causa e registre sem expor senha ou PFX.
- `ArgumentError` indica uso incorreto da API, como ambiente inválido ou incompatível, chave malformada ou parâmetros de evento inválidos. Corrija a integração; repetir a chamada igual não resolve.

Rejeições fiscais e falhas de comunicação normais são representadas por `Result`, não por essas exceções.

## Desenvolvimento e homologação

Os testes usam certificados de teste e respostas simuladas da SVRS; **não exigem rede nem certificado real**:

```sh
bundle exec rake test
bundle exec standardrb
```

Para testar a SVRS de homologação com seu A1 real, configure `NFCE_PFX` com o caminho do PFX e `NFCE_SENHA_FILE` com o caminho de um arquivo privado que contenha a senha. `script/homologacao status` consulta o serviço. `script/homologacao autorizar-teste` também exige `NFCE_CNPJ`, `NFCE_IE`, `NFCE_RAZAO_SOCIAL`, `NFCE_LOGRADOURO`, `NFCE_NUMERO`, `NFCE_BAIRRO` e `NFCE_CEP`; `NFCE_SERIE` e `NFCE_NUMERO_NFE` são opcionais. O último comando envia uma NFC-e de teste e **usa um número fiscal**: escolha um número adequado antes de executá-lo. Com `NFCE_MODELO=55`, `status` consulta o serviço da NF-e; `autorizar-teste` é só da NFC-e.

NF-e recebidas (Ambiente Nacional de homologação), com `NFCE_CNPJ` da empresa **destinatária**: `script/homologacao recebida CHAVE` consulta a nota pela chave, `script/homologacao ciencia CHAVE` registra a Ciência da Operação (evento fiscal em nome da empresa) e `script/homologacao distribuicao [ULT_NSU]` lista o que chegou depois do NSU. Mostram só código, motivo, NSU, tipo e chave, nunca o XML. Respeite o limite de 20 consultas por hora do CNPJ.

```sh
bundle exec script/homologacao status
bundle exec script/homologacao autorizar-teste
```

Não inclua certificados, senhas nem dados reais de clientes no repositório.

## Licenças e créditos

O código é [MIT](LICENSE). Os DANFEs embutem **Liberation Sans** (Red Hat, Inc.), distribuída sob a SIL Open Font License 1.1. Veja [assets/fonts/OFL.txt](assets/fonts/OFL.txt).
