# Schemas XML da NF-e/NFC-e 4.00 — base PL_010h v1.03

Baixados em **26/11/2026** do Portal Nacional da NF-e, página "Documentos › Esquemas XML"
(<https://www.nfe.fazenda.gov.br/portal/listaConteudo.aspx?tipoConteudo=BMPFMBoln3w=>).
Nenhum arquivo `.xsd` foi alterado: cada um é cópia byte a byte do arquivo do pacote oficial indicado abaixo.

## Por que esta pasta junta mais de um pacote

Os pacotes de liberação recentes (010e a 010h) só trazem o leiaute da nota (`leiauteNFe_v4.00.xsd`, `nfe_v4.00.xsd`,
tipos e `xmldsig`). Os envelopes dos serviços (`enviNFe`, `consStatServ`, `inutNFe`…) vêm de pacotes anteriores:
o PL_010d v1.03 está na lista "em uso"; o PL_009q aparece em "versões anteriores", mas é o último pacote que publicou
`enviNFe`, `consStatServ`, `inutNFe` e seus retornos (nenhum pacote posterior os trouxe de novo, e eles só fazem
`xs:include` do leiaute). Para os envelopes validarem contra o leiaute **atual**, eles precisam ficar na
mesma pasta do `leiauteNFe_v4.00.xsd` do 010h (os `xs:include` usam caminho relativo). A regra usada foi: para cada nome
de arquivo, vale o do pacote mais novo da lista abaixo; nada foi editado.

| Prioridade | Pacote oficial (nome do zip) | Publicado | Link no Portal (`exibirArquivo.aspx?conteudo=`) | SHA-256 do zip |
|---|---|---|---|---|
| 1 | `PL_010h_v1.03.zip` — NT 2026.006 v1.00, NT 2026.008 v1.01 e NT 2026.005 v1.00 | 13/11/2026 | `YhWikFoTxUo=` | `bcbf6b277f79a6983d69016dfe0430f09b8a191997a4706a24938acddc18dc81` |
| 2 | `PL_010d_v1.03.zip` — CNPJ alfanumérico, NT 2026.004 v1.01 | 10/07/2026 | `+pBOYTXBtbk=` | `45ceefe4dfbbfec93958283b650a2f1e1734784f4770d070b9907754de081d9b` |
| 3 | `PL_009q_NT2025_001_v1.00.zip` — NT 2025.001 | 19/05/2025 | `0qRvxtvKcj4=` | `82a26d04a778fc214bf8c6c6e5c65ea577721e32ed5efa9a11a80098b8f9802f` |
| 4 | `Evento_Canc_PL_v1.01_NT_2018_004.zip` — Evento Cancelamento NF-e/NFC-e | 21/12/2018 | `0Yynu2Ck+bM=` | `71ccd5fcc48f9604a2a8965146df45e3b73e96e87942ab3391be0d55cc0df718` |
| 5 | `Evento_CCe_PL_v1.01.zip` — Evento CCe v1.01 (só o `e110110_v1.00.xsd`), baixado em 01/12/2026 | 30/05/2014 | `+0MSTVshMl8=` | `c300695ae3344dcb0c000ec806559e7392c54f7be99599274965050112771f77` |

O `Evento_Canc_PL_v1.01_NT_2018_004.zip` também está publicado na página de documentos da NFC-e da SVRS
(<https://dfe-portal.svrs.rs.gov.br/Nfce/Documentos>). O Portal Nacional abriu normalmente deste servidor em 26/11/2026
(com cookie de sessão); não foi preciso `curl -k`. O `curl -k` foi usado só para baixar documentos públicos (PDF) da
SVRS, cuja cadeia ICP-Brasil o curl do sistema não reconhece.

## De onde veio cada arquivo

`NFe/` (nota, autorização, consulta, status e inutilização):

| Arquivo | Pacote |
|---|---|
| `leiauteNFe_v4.00.xsd`, `nfe_v4.00.xsd`, `DFeTiposBasicos_v1.00.xsd`, `tiposBasico_v4.00.xsd`, `xmldsig-core-schema_v1.01.xsd` | PL_010h v1.03 |
| `consSitNFe_v4.00.xsd`, `leiauteConsSitNFe_v4.00.xsd`, `retConsSitNFe_v4.00.xsd`, `leiauteInutNFe_v4.00.xsd`, `procInutNFe_v4.00.xsd`, `retConsReciNFe_v4.00.xsd` | PL_010d v1.03 |
| `enviNFe_v4.00.xsd`, `retEnviNFe_v4.00.xsd`, `procNFe_v4.00.xsd`, `consStatServ_v4.00.xsd`, `leiauteConsStatServ_v4.00.xsd`, `retConsStatServ_v4.00.xsd`, `inutNFe_v4.00.xsd`, `retInutNFe_v4.00.xsd`, `consReciNFe_v4.00.xsd` | PL_009q (NT 2025.001) |

`Evento/` (registro de eventos e cancelamento):

| Arquivo | Pacote |
|---|---|
| `tiposBasico_v1.03.xsd`, `e110001_v1.00.xsd`, `e110300_v1.00.xsd`, `e412140_v1.00.xsd` | PL_010h v1.03 |
| `envEvento_v1.00.xsd`, `leiauteEvento_v1.00.xsd`, `procEventoNFe_v1.00.xsd`, `retEnvEvento_v1.00.xsd`, `xmldsig-core-schema_v1.01.xsd` | PL_010d v1.03 |
| `envEventoCancNFe_v1.00.xsd`, `leiauteEventoCancNFe_v1.00.xsd`, `eventoCancNFe_v1.00.xsd`, `e110111_v1.00.xsd`, `procEventoCancNFe_v1.00.xsd`, `retEnvEventoCancNFe_v1.00.xsd` | Evento Cancelamento v1.01 (2018) |
| `e110110_v1.00.xsd` (detalhe da carta de correção, sem `include`; o envelope usa o `envEvento_v1.00.xsd` genérico) | Evento CCe v1.01 (2014) |
| `e210200_v1.00.xsd`, `e210210_v1.00.xsd`, `e210220_v1.00.xsd`, `e210240_v1.00.xsd` (manifestação do destinatário, sem `include`) | Evento Manifesta Destinatário v1.01 (2014) |

A Distribuição DF-e fica em `../PL_NFeDistDFe_104/`, copiada sem alteração do Pacote de Liberação Distribuição de DF-e
v1.04 (03/07/2026); ver `docs/fontes.md`, seção 24.

## Conferência

Em 26/11/2026 todos os 35 arquivos compilaram (36 com o `e110110_v1.00.xsd` de 01/12/2026) sem erro com `Nokogiri::XML::Schema` (Nokogiri 1.19.7, libxml2),
carregando cada um a partir da própria pasta. Raízes que a gema usa:

- nota assinada: `NFe/nfe_v4.00.xsd`; lote de autorização: `NFe/enviNFe_v4.00.xsd`
- consulta da nota: `NFe/consSitNFe_v4.00.xsd`; status do serviço: `NFe/consStatServ_v4.00.xsd`
- inutilização: `NFe/inutNFe_v4.00.xsd`
- cancelamento: `Evento/envEventoCancNFe_v1.00.xsd` (ou o genérico `Evento/envEvento_v1.00.xsd`)

Quando o Portal publicar um pacote novo, baixe-o, repita esta montagem numa pasta nova com o nome do pacote e troque
a pasta usada pela gema; não edite os arquivos desta.
