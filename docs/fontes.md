# Fontes oficiais e decisões da NFC-e 4.00 (DF, Simples Nacional, SVRS)

Pesquisa feita em **26/11/2026**. Cada item tem a decisão (o valor que a gema usa), a fonte e o estado:

- **Confirmado**: está escrito em documento oficial (Portal Nacional da NF-e, SVRS, legislação do DF ou federal).
- **Confirmado com ressalva**: a fonte oficial é nacional e deixa o ponto "a critério da UF", e não achamos o que o DF
  ou a SVRS escolheram; a decisão segue o caminho que funciona nos dois casos.
- **Não confirmado**: não achamos fonte oficial escrita; vale o valor mais aceito em fontes de terceiros, com as fontes
  tentadas.

Fontes que abriram deste servidor em 26/11: Portal Nacional da NF-e (`www.nfe.fazenda.gov.br`, precisa de cookie de
sessão), portal DF-e da SVRS (`dfe-portal.svrs.rs.gov.br`, cadeia ICP-Brasil: PDFs baixados com `curl -k`, só
documentos públicos), SINJ-DF (`www.sinj.df.gov.br`), Sintegra e os endereços de consulta da Receita do DF. Não abriram:
Portal Nacional da NFC-e (`nfce.encat.org`, recusa conexão), CONFAZ (`www.confaz.fazenda.gov.br`, tempo esgotado) e o
Planalto por `curl` (lido pela ferramenta de leitura de páginas).

## Documentos de referência (versões vigentes em 26/11/2026)

| Documento | Versão | Onde |
|---|---|---|
| MOC 7.0 – Visão Geral e Anexo I (Leiaute e Regras de Validação NF-e/NFC-e) | 7.00, nov/2020 (atualizado pelas NTs abaixo) | Portal Nacional › Documentos › Manuais (<https://www.nfe.fazenda.gov.br/portal/listaConteudo.aspx?tipoConteudo=ndIjl+iEFdE=>); Anexo I em `exibirArquivo.aspx?conteudo=J+I+v4eN00E=`, Visão Geral em `exibirArquivo.aspx?conteudo=LrBx7WT9PuA=` |
| Manual de Padrões Técnicos do DANFE NFC-e e QR Code | **6.0, março/2025** (QR Code versões 2.00 e 3.00) | Portal Nacional › Manuais, `exibirArquivo.aspx?conteudo=k/IuuaW4YiY=`. A SVRS ainda lista a 5.1 (dez/2019): a 6.0 é a vigente |
| NT 2025.001 (QR Code v3, resposta síncrona) | 1.03, set/2025 | Portal Nacional › Notas Técnicas (<https://www.nfe.fazenda.gov.br/portal/listaConteudo.aspx?tipoConteudo=04BIflQt1aY=>), `exibirArquivo.aspx?conteudo=NvuzQGYd6E8=` |
| NT 2025.002-RTC (IBS/CBS/IS) | 1.53, out/2026 | idem, `conteudo=BMcHSMEoepU=`; cópia na SVRS (`NT_2025.002_v1.53_RTC_NF-e_IBS_CBS_IS.pdf`) |
| NT 2026.005 (RTC – Simples Nacional) | 1.00, out/2026 | idem, `conteudo=HInG7WD5Sj8=` |
| NT 2023.002 (fim da autorização assíncrona e da inutilização em AC, BA, SP) | 1.02, out/2026 | idem, `conteudo=DCFRgnlk4g8=` |
| NT 2018.005 (responsável técnico, ICMS-ST retido) | 1.52, jul/2025 | idem, `conteudo=vZguLua3oPM=` |
| NT 2024.001 (CRT=4 MEI, regras de CST/CSOSN x CFOP) | 1.20, ago/2024 | idem, `conteudo=kIiniiSkpKc=` |
| NT 2020.006 (intermediador, `xPag`) | 1.30 | SVRS › NF-e › Documentos (<https://dfe-portal.svrs.rs.gov.br/Nfe/Documentos>), arquivo `NT2020.006 v1.30 - Intermediador e Marketplace.pdf` |
| NT 2026.006 (vinculação de pagamento / split) | 1.01 no Portal (lida a 1.00 da SVRS) | Portal `conteudo=7xf05PpO4Z0=`; SVRS `NT_2026.006_v1.00_RTC_VinculacaoPagamento.pdf` |
| NT 2026.008 (valor líquido do produto) | 1.01, out/2026 | Portal `conteudo=PVjdIcA/H2s=` |
| Ato Conjunto RFB/CGIBS nº 4/2026 e nº 7/2026 | DOU 31/07/2026 e 13/11/2026 | Portal › Legislação › Atos RFB/CGIBS (<https://www.nfe.fazenda.gov.br/portal/listaConteudo.aspx?tipoConteudo=ECxaPvwFHQE=>) |
| Portaria SEEC/DF nº 387/2019 (NFC-e no DF), texto compilado | alterada até a Portaria 998 de 15/12/2025 | SINJ-DF: <https://www.sinj.df.gov.br/sinj/Norma/3efbac69483f4b74b65ffd53ba901b0a/seec_prt_387_2019.html> |

Os "Portal `conteudo=…`" abrem em `https://www.nfe.fazenda.gov.br/portal/exibirArquivo.aspx?conteudo=<id>` (o `+` vai
codificado como `%2B`).

---

## 1. Pacote de schemas XML

**Decisão:** a gema usa `lib/nfce/schemas/PL_010h_v1.03/`, montada com o PL_010h v1.03 (publicado em 13/11/2026, o mais
novo "em uso") mais os envelopes dos pacotes PL_010d v1.03, PL_009q e Evento Cancelamento v1.01, sem alterar nenhum
arquivo. O `README.md` da pasta diz de onde veio cada arquivo e os SHA-256 dos zips.
**Fonte:** <https://www.nfe.fazenda.gov.br/portal/listaConteudo.aspx?tipoConteudo=BMPFMBoln3w=> (26/11/2026).
**Estado:** confirmado. Os 35 `.xsd` compilam com Nokogiri 1.19.7.

## 2. Versão do QR Code, CSC e formato do `p=`

**Decisão:** emissão normal (on-line, `tpEmis=1`) com **QR Code versão 3, sem CSC**:

```
<URL do QR Code da UF>?p=<chave de acesso (44)>|3|<tpAmb>
```

Sem hash e sem `cIdToken`; o conteúdo vai na tag `qrCode` **sem** CDATA. A versão 3 não usa CSC nem hash: em contingência
off-line (`tpEmis=9`, fora deste marco) a URL é
`?p=<chave>|3|<tpAmb>|<dia dhEmi, 2 dígitos>|<vNF com ponto>|<tp_idDest 1=CNPJ 2=CPF 3=estrangeiro ou vazio>|<CPF/CNPJ ou vazio>|<assinatura>`,
com a assinatura RSA-SHA1 em Base64 dos parâmetros 1 a 7 (com os `|`), feita com o mesmo certificado da nota. Na
emissão normal o parâmetro assinatura é proibido (rejeição 445).

Para referência, a versão 2 (com CSC), que continua aceita:
`?p=<chave>|2|<tpAmb>|<idCSC sem zeros à esquerda>|<hash>`, com `hash = SHA-1 em hexadecimal (40 caracteres) de
"<chave>|2|<tpAmb>|<idCSC>" + CSC`. Exemplo oficial (manual 6.0, item 4.3.6, e 5.1, item 4.4.1): a entrada
`28170800156225000131650110000151341562040824|2|1|1SEU-CODIGO-CSC-CONTRIBUINTE-36-CARACTERES` dá
`DC6AE2C2B9A992BE59679AC365E29922DE6B7511` (serve de teste para a gema, se ela implementar a v2).

**Fontes:**
- NT 2025.001 v1.03, item 02.1 ("não será mais necessário o controle do CSC"), item 02.2 ("No caso de emitente Pessoa
  Jurídica (CNPJ) é opção da empresa adotar esse novo leiaute"), item 04 (modelos de URL) e RVs ZX02-330/334 (assinatura
  só em contingência). A v1.01 da mesma NT **removeu a RV ZX02-220 (rejeição 407, "NFC-e com qrCode na versão 3")**,
  "considerando que todas as UF irão disponibilizar o layout do qrCode v3"; produção a partir de 01/09/2025.
- Manual de Padrões Técnicos do DANFE NFC-e e QR Code 6.0, itens 4.3 (v2) e 4.4 (v3, Observações 1 a 3).
- Schema `leiauteNFe_v4.00.xsd` do PL_010h: o padrão da tag `qrCode` aceita
  `https?://.*\?p=<chave com tpEmis 1, 3 ou 4>\|[3]\|[1-2]` (v3 on-line).
- Consultado em 26/11/2026.

**Inconsistência na própria NT 2025.001 v1.03:** o histórico de versões diz que a v1.01 "Removida RV ZX02-220,
considerando que todas as UF irão disponibilizar o layout do qrCode v3", mas a tabela de regras de validação da mesma
v1.03 (grupo ZX, item 03.3) **ainda traz a ZX02-220**: "Se QR Code versão 3 e UF não aceita esta versão — Obs.: Parâmetro
por UF, enquanto todas as UF não migrarem para o leiaute do qrCode versão 3", Obrig., rejeição 407 "NFC-e com qrCode na
versão 3". Ou seja, pela tabela a SEFAZ ainda pode recusar a v3 por UF.

**Estado:** confirmado com ressalva. O formato da v3 e a dispensa do CSC estão confirmados na NT e no manual 6.0, mas
**a aceitação da v3 pelo DF (na SVRS) não está confirmada diretamente**: não achamos aviso da SVRS nem da Receita do DF,
e a NT se contradiz sobre a ZX02-220 (acima). Plano mantido: emitir com a v3; se o primeiro envio em homologação voltar
com **407**, cair para a v2 com CSC (o CSC do DF se pede na área restrita da Receita do DF; o manual 6.0, item 4.6,
descreve o fornecimento do CSC).

## 3. URL do QR Code e `urlChave` do DF

**Decisão:**

| | Homologação | Produção |
|---|---|---|
| URL do QR Code (início da tag `qrCode`) | `http://dec.fazenda.df.gov.br/ConsultarNFCe.aspx` | `http://www.fazenda.df.gov.br/nfce/qrcode` |
| `urlChave` (tag ZX03 e texto do DANFE) | `www.fazenda.df.gov.br/nfce/consulta` | `www.fazenda.df.gov.br/nfce/consulta` |

**Fontes:**
- A tabela oficial fica no Portal Nacional da NFC-e (`http://nfce.encat.org/desenvolvedor/qrcode/` e
  `/consumidor/consulte-sua-nota/`, citados pela NT 2025.001 e pelo manual 6.0), que **não abriu** deste servidor
  (ECONNREFUSED em 26/11/2026, por `curl` e pela ferramenta de leitura de páginas).
- Terceiros, que concordam entre si: ACBr, `Fontes/ACBrDFe/ACBrNFe/ACBrNFeServicos.ini`, seções `[NFCe_DF_P]` e
  `[NFCe_DF_H]` (commit 24b036c de 30/07/2025,
  <https://raw.githubusercontent.com/frones/ACBr/master/Fontes/ACBrDFe/ACBrNFe/ACBrNFeServicos.ini>); sped-nfe,
  `storage/wsnfe_4.00_mod65.xml` (commit 39642ba de 08/07/2025) e `storage/uri_consulta_nfce.json`
  (<https://github.com/nfephp-org/sped-nfe/tree/master/storage>).
- Conferência ao vivo em 26/11/2026: `http://www.fazenda.df.gov.br/nfce/qrcode` → 302 para
  `https://ww1.receita.fazenda.df.gov.br/DecVisualizador/nfce/qrcode`; `http://dec.fazenda.df.gov.br/ConsultarNFCe.aspx`
  → 302 para `https://ww1.receita.fazenda.df.gov.br/DecVisualizador/Nfce/qrcode` (o mesmo visualizador; o manual permite
  um único endereço que separa os ambientes pelo `tpAmb`); `www.fazenda.df.gov.br/nfce/consulta` → 302 para
  `https://ww1.receita.fazenda.df.gov.br/documentosfiscais/consultar`. Cupons reais do DF publicados em prestações de
  contas da Câmara dos Deputados trazem impresso `www.fazenda.df.gov.br/nfce/consulta`.

**Estado:** não confirmado em fonte oficial escrita (o portal da ENCAT não abriu), mas os endereços respondem e levam ao
serviço oficial da Receita do DF. O schema aceita `urlChave` com 21 a 85 caracteres (o valor acima tem 35).

## 4. `infRespTec` na SVRS para o DF

**Decisão:** **sempre enviar** o grupo `infRespTec` com `CNPJ` (14), `xContato` (2–60), `email` (6–60) e `fone`
(6–14, DDD + número), **sem** o grupo CSRT (`idCSRT`/`hashCSRT`).
**Fontes:** MOC 7.0 Anexo I, grupo ZD (campos ZD01–ZD09) e RVs ZD01-10 (rejeição 972), ZD02-10 (973), ZD07-10 (975);
NT 2018.005 v1.52, itens 3.7 e 4.4: ZD01-10 "Implementação a critério da UF", em vigor em AM, MS, PE, PR, SC e TO;
CSRT só exigido no PR, modelo 55. Consultado em 26/11/2026.
**Estado:** confirmado com ressalva: nenhuma fonte diz se o DF ligou a ZD01-10 na SVRS. Mandar o grupo sempre evita a
rejeição 972 e é aceito pelo schema (grupo 0-1); o CSRT não é exigido no DF por nenhuma fonte encontrada.

## 5. Prazo de cancelamento da NFC-e no DF

**Decisão:** **30 minutos** contados da autorização de uso, e só se a mercadoria não saiu. (168 horas só para a NFC-e
autorizada cuja operação foi acobertada por outra NFC-e de contingência, caso fora deste marco.) Fora do prazo a SEFAZ
rejeita com **501** ("Prazo de cancelamento superior ao previsto na Legislação"); para NFC-e não existe cancelamento
fora de prazo (155).
**Fontes:** Portaria SEEC/DF nº 387/2019, art. 7º, caput e § 1º (texto compilado no SINJ-DF, link acima); MOC 7.0 Visão
Geral, item 5.9.4: "No caso do Evento de Cancelamento para a NFC-e, o pedido de cancelamento fora do prazo é rejeitado
com o código de erro 501". Consultado em 26/11/2026.
**Estado:** confirmado na legislação do DF (Portaria 387/2019 art. 7º); não confirmado na parametrização da SVRS. A
regra técnica do MOC (2P12-14) usa 24 h "considerando a exceção de prazo definida em
legislação estadual"; não sabemos se a SVRS parametrizou 30 min para o DF, então **a gema/app bloqueia por conta própria
depois de 30 min** em vez de confiar na rejeição.

## 6. Prazo de cancelamento: a partir de quando conta

**Decisão:** conta a partir de `protNFe/infProt/dhRecbto` (data e hora da autorização, em UTC com fuso). O app compara
`dhEvento` do pedido de cancelamento com o `dhRecbto`.
**Fontes:** Portaria SEEC/DF nº 387/2019, art. 7º: "contado do momento em que foi concedida a Autorização de Uso";
NT 2018.005 v1.52, item 3.8, PR08 `dhRecbto`: "data e hora do processamento"; MOC 7.0 Visão Geral, item 5.9.4: "Será
observada uma tolerância na comparação do horário informado no evento e o horário da autorização da Nota Fiscal".
Consultado em 26/11/2026.
**Estado:** a portaria diz "momento em que foi concedida a Autorização de Uso" (confirmado). Associar esse momento ao
`dhRecbto` do `protNFe` é **leitura nossa**: nenhuma fonte diz isso com essas palavras. A base é que o `dhRecbto` é a
data e hora do processamento que gerou o protocolo de autorização e é o horário que o MOC compara com o do evento.

## 7. Valor a partir do qual o CPF/CNPJ do consumidor é obrigatório

**Decisão:** exigir CPF ou CNPJ do consumidor quando **`vNF` ≥ R$ 10.000,00** (e sempre que houver entrega em
domicílio ou o consumidor pedir). Abaixo disso, o consumidor é opcional e o DANFE imprime "CONSUMIDOR NÃO IDENTIFICADO".
**Fontes:** MOC 7.0 Anexo I, RV W16-40 (rejeição 750, "NFC-e com valor total superior a R$ 10.000,00 – Código do
Destinatário não informado", obrigatória); W16-50 (nome) e W16-60 (endereço) são opcionais por UF; Manual do DANFE NFC-e
6.0, item 3.1.6: "valor igual ou superior a R$ 10.000,00 (valor que poderá ser menor, a critério da UF)". A Portaria
SEEC/DF nº 387/2019 não fixa valor menor. Consultado em 26/11/2026.
**Estado:** confirmado com ressalva: o DF não publicou limite menor nas fontes lidas. Usar "≥" cobre a diferença entre a
RV ("superior a") e o manual ("igual ou superior"). Para garantir também W16-50/W16-60, mandar nome e endereço quando o
valor passar do limite.

## 8. ICMSSN500 sem os valores retidos

**Decisão:** em NFC-e (consumidor final, `indFinal=1`) com CSOSN 500, enviar **só `orig` e `CSOSN`**. Os três grupos
opcionais (`vBCSTRet`+`pST`+`vICMSSubstituto`+`vICMSSTRet`; `vBCFCPSTRet`+`pFCPSTRet`+`vFCPSTRet`;
`pRedBCEfet`+`vBCEfet`+`pICMSEfet`+`vICMSEfet`) ficam fora quando o emitente não tem os valores. CFOP obrigatório com
CSOSN 500 em NFC-e: 5.405, 5.656, 5.667 ou 5.910.
**Fontes:** schema `leiauteNFe_v4.00.xsd` (PL_010h), `ICMSSN500`: os três grupos são `xs:sequence minOccurs="0"`;
NT 2018.005 v1.52: "Ajuste para não aplicação das regras de validação N12-81 e N12a-50 ao Modelo 65" (N12a-50 é a que
exige os valores retidos, e só para `indFinal=0`); MOC 7.0 Anexo I, N12a-60 (rejeição 906, ICMS efetivo obrigatório com
CSOSN 500 a consumidor final): "Implementação opcional a critério da UF"; N33-10 "REMOVIDA NA NT 2018.005"; NT 2024.001
v1.20, N12a-44 (CFOP x CSOSN 500). Consultado em 26/11/2026.
**Estado:** confirmado com ressalva: não sabemos se o DF ligou a N12a-60. Se a homologação devolver 906, a gema precisa
mandar o grupo do ICMS efetivo (`pRedBCEfet`, `vBCEfet`, `pICMSEfet`, `vICMSEfet`).

## 9. Grupo IBS/CBS na NFC-e de emitente do Simples

**Decisão:** neste marco (emissões até fev/2027) a gema **não envia** o grupo `IBSCBS` nem os campos novos do Simples.
Para o Simples, a obrigação de emitir com IBS/CBS na NFC-e começa em **1º/03/2027**. O leiaute para isso já está no
schema; a implementação fica para o próximo marco:
- emitente CRT 1 sem opção pelo regime regular do IBS/CBS: não informar `tpRegimeIBSCBS` (C21a); informar `cAtivSN`
  (I17d) em cada item (`01` = revenda de mercadorias, Anexo I); no item, `imposto/IBSCBS` com `CST`, `cClassTrib` e
  `gTribSN` (`gIBSSN`: `pIBSSN`, `vIBSSN`; `gCBSSN`: `pCBSSN`, `vCBSSN`), **sem** `gIBSCBS`; no total,
  `IBSCBSTot/gTribSN` (`vIBSSN`, `vCBSSN`) igual à soma dos itens (RVs W59h-10/20, W59i-10, W59j-10);
- MEI (CRT 4) não informa o grupo.

**Fontes:**
- Ato Conjunto RFB/CGIBS nº 4/2026, art. 1º, II (NFC-e: 03/08/2026) e § 1º (Simples: 01/01/2027), alterado pelo Ato
  Conjunto RFB/CGIBS nº 7, de 11/11/2026 (DOU 13/11/2026), § 1º: para o Simples, "1º de março de 2027, em relação às
  demais hipóteses" (a NFC-e não está nas alíneas "d" a "h" do inciso III, que ficaram em 01/01/2027). DOU:
  <https://www.in.gov.br/en/web/dou/-/ato-conjunto-rfb/cgibs-n-7-de-11-de-novembro-de-2026-744148934>.
- NT 2025.002 v1.53, "Detalhamento do Cronograma": "As orientações para CRT=1 … CRT=2 … CRT=4 … serão publicadas em NT
  futura, tendo em vista que a tributação do IBS/CBS/IS para estes contribuintes ocorre somente a partir de 2027"; RV
  UB12-10 (rejeição 1115, grupo IBSCBS não informado): homologação só para CRT 3, "implementação futura para produção".
- NT 2026.005 v1.00 (Simples Nacional): tabela do item 2.3, campos C21a, I17d, UB115a–g, W59h–j; produção 16/11/2026.
- Schema PL_010h: `TTribNFe` em `DFeTiposBasicos_v1.00.xsd` (com `gTribSN`) e `cAtivSN` no item.
- Consultado em 26/11/2026.

**Estado:** confirmado. O `CST` e o `cClassTrib` do IBS/CBS para o Simples saem da tabela cClassTrib (IT 2025.002
v1.71, Portal › Documentos › Diversos); não foram lidos nesta pesquisa porque o grupo não entra neste marco.

## 10. PIS/COFINS de emitente do Simples na NFC-e

**Decisão:** enviar `PIS/PISOutr` e `COFINS/COFINSOutr` com **CST 49** (outras operações de saída), `vBC=0.00`,
`pPIS`/`pCOFINS=0.0000` e `vPIS`/`vCOFINS=0.00`. (Omitir os dois grupos também é válido em NFC-e; mandá-los zerados é o
que a maioria dos emissores faz e deixa o XML igual ao da NF-e.)
**Fontes:** MOC 7.0 Anexo I, Q01 e S01 com ocorrência 0-1; RVs Q01-20/S01-20 (grupo obrigatório) só para o modelo 55
(também na NT 2025.002 v1.53); R01-10/T01-10 proíbem PIS-ST/COFINS-ST na NFC-e. Schema PL_010h: `PIS` e `COFINS`
`minOccurs="0"`; CST 49 só existe no grupo `PISOutr`/`COFINSOutr` (o `PISAliq` aceita só 01 e 02). Terceiros: fórum do
Projeto ACBr (<https://www.projetoacbr.com.br/forum/topic/85626-erro-225-para-cst-49-no-pis-e-cofins/>, CST 49 vai no
`PISOutr`) e fóruns contábeis (CST 49 ou 99 para o Simples). Consultado em 26/11/2026.
**Estado:** o grupo opcional e o CST 49 no `PISOutr` estão confirmados no MOC e no schema; a escolha do **CST 49**
(em vez de 99) é **não confirmada** em fonte oficial: é o valor mais aceito em fontes de terceiros. Confirmar com o
contador.

## 11. Inscrição estadual do DF (CF/DF) e dígito verificador

**Decisão:** 13 dígitos, `07 SSSSSS EEE DD` (2 de prefixo, 6 de sequencial, 3 de estabelecimento — 001 matriz, 002…
filiais — e 2 dígitos verificadores). Os dois DVs são módulo 11: pesos 2 a 9 da direita para a esquerda, recomeçando em 2
depois do 9 (para o 1º DV, sobre os 11 primeiros dígitos: 4,3,2,9,8,7,6,5,4,3,2; para o 2º DV, sobre os 12 primeiros:
5,4,3,2,9,8,7,6,5,4,3,2); `DV = 11 − (soma % 11)`, e se der 10 ou 11 o DV é 0. Exemplo oficial: `0730000100109`
(1º DV 0, 2º DV 9) — conferido em código. Aceitar prefixo `07` ou `08`.
**Fontes:** Sintegra, "Roteiro de crítica da inscrição estadual – Distrito Federal"
(<http://www.sintegra.gov.br/Cad_Estados/cad_DF.html>, imagens `df1t.gif` e `df2t.gif`); o prefixo `08` vem do ACBr,
`Fontes/ACBrDiversos/ACBrValidador.pas` (regra do DF aceita "7,8" na 2ª posição). Consultado em 26/11/2026.
**Estado:** formato e DV confirmados (Sintegra, mantido pelos fiscos); prefixo `08` não confirmado em fonte oficial
(só ACBr).

## 12. MOC do DANFE NFC-e vigente e o cupom de 80 mm

**Decisão:** seguir o **Manual de Padrões Técnicos do DANFE NFC-e e QR Code, versão 6.0 (março/2025)**. Pontos que o
PDF da gema segue:
- papel com largura **mínima de 56 mm** e margens laterais de **2 mm**; o manual não fixa 80 mm (80 mm é a bobina
  comum, e A4 também é permitido). Para 80 mm: área útil de no máximo 76 mm;
- divisões I a IX na ordem do manual (cabeçalho com CNPJ formatado, razão social, endereço e "Documento Auxiliar da Nota
  Fiscal de Consumidor Eletrônica"; itens com código, descrição, qtde, un, valor unitário e total; totais com qtde de
  itens, valor total, acréscimos/desconto só se houver, valor a pagar, forma de pagamento, valor pago e troco; "Consulte
  pela Chave de Acesso em" + `urlChave` + chave em 11 blocos de 4; QR Code; consumidor; número, série, emissão em
  horário local e "Protocolo de autorização:" + `nProt` + `dhRecbto` em horário local; área de mensagem fiscal;
  `infCpl`);
- QR Code de no mínimo **25 × 25 mm** (22 mm de conteúdo + 3 mm de margem), correção de erro **nível M**, UTF-8;
- valores com vírgula decimal e ponto de milhar;
- em homologação, na área de mensagem fiscal, centralizado e em caixa alta: "EMITIDA EM AMBIENTE DE HOMOLOGAÇÃO – SEM
  VALOR FISCAL".

**Fonte:** Portal Nacional › Manuais, `exibirArquivo.aspx?conteudo=k/IuuaW4YiY=`, itens 3.1 a 3.4 e 4.5. A NT 2026.010
(DANFE da Reforma Tributária, produção 01/12/2026) vale **só para o DANFE da NF-e modelo 55** (item 1 da NT).
Consultado em 26/11/2026.
**Estado:** confirmado (a largura de 80 mm é escolha nossa dentro do mínimo de 56 mm).

## 13. Códigos `cStat` que o app trata

| Situação | cStat | Onde olhar | Fonte |
|---|---|---|---|
| Lote processado (resposta síncrona) | **104** no `retEnviNFe` | o resultado da nota está em `protNFe/infProt/cStat` | MOC Visão Geral 5.1/5.2.5 (AR11 `protNFe` "no caso do processamento síncrono") |
| Autorizada | **100** em `protNFe/infProt` | | MOC Anexo I, tabela de mensagens |
| Duplicidade (mesmo número e série já autorizados) | **204** | a critério da UF, se o DigestValue for igual, a SEFAZ devolve o protocolo da nota autorizada | MOC Anexo I, RV 2B08-20; NT 2018.005 v1.52, item 4.5 |
| Número já usado por outra chave | **539** (traz `[chNFe:…]` da chave existente) | RV facultativa; no modelo 65 a busca inclui o `tpEmis` | MOC Anexo I, RV 2B08-10 |
| Nota já cancelada | 218 | | MOC Anexo I, RV 2B08-30 |
| Consulta: nota não existe | **217** | | MOC Visão Geral, consulta situação |
| Evento registrado e vinculado | **135** | em `retEvento/infEvento/cStat` | MOC Visão Geral 5.8.5 |
| Evento registrado sem vínculo | 136 | | idem |
| Cancelamento fora de prazo homologado | 155 | **não existe para NFC-e**: fora do prazo vem 501 | MOC Visão Geral 5.9.4 |
| Lote de evento processado | **128** no `retEnvEvento` | o resultado de cada evento está em `retEvento/infEvento/cStat` | MOC Visão Geral 5.8.5 |
| Duplicidade de evento | **573** | o cancelamento já foi registrado: consultar a nota | MOC Visão Geral, regras do registro de eventos |
| Prazo de cancelamento excedido | 501 | | MOC Visão Geral 2P12-14 e 5.9.4 |
| Evento exige nota autorizada | 580 | | MOC Visão Geral 2P12-22 |
| Inutilização homologada | **102** | | MOC Anexo I, tabela de mensagens |
| Inutilização recusada: número da faixa já usado | **241** ("Um número da faixa já foi utilizado") | também quando há EPEC | MOC Visão Geral 5.3, RVs I08 e I09 |
| Inutilização recusada: faixa já inutilizada | 256 | | MOC Visão Geral 5.3, RV I07a |
| Inutilização recusada: mesmo pedido já feito | 563 | tratar como sucesso já obtido (consultar) | MOC Visão Geral 5.3, RV I07 |
| Lote assíncrono pedido para 1 nota | 452 / 129 | sempre `indSinc=1` | NT 2025.001 GAP03a-3; NT 2023.002 v1.02 GAP03a-6 |
| Lote com mais de 1 NFC-e | 126 | um `enviNFe` por nota | NT 2023.002 v1.02 GAP03a-4 |

Consultado em 26/11/2026. **Estado:** confirmado.

## 14. Pagamentos: grupo `card`, Pix, `xPag` e `modFrete`

**Decisão:**
- `tPag` 03 (crédito), 04 (débito) e **17 (Pix)**: sempre enviar o grupo `card` com **`tpIntegra=2`** (não integrado),
  sem `CNPJ` da credenciadora, `tBand` e `cAut`. Se um dia a gema mandar `tpIntegra=1`, `CNPJ` e `cAut` passam a ser
  obrigatórios; `tBand`, se enviado, precisa existir na tabela de bandeiras.
- `tPag=99` (outros): `xPag` obrigatório (2 a 60 caracteres); para qualquer outro `tPag`, `xPag` é proibido.
- `tPag=90` (sem pagamento) e 91 (pagamento posterior): `vPag` zero.
- `modFrete=9` (sem frete) em toda venda presencial.

**Fontes:** NT 2025.001 v1.03, RVs YA04-10 (rejeição 391: cartão ou Pix sem `card`, "Obrig." para o modelo 65,
"Implementação por padrão, opcional a critério da UF"), YA05-10 (392: `CNPJ`/`cAut` só com `tpIntegra=1`), YA03-10/30,
YA06-10; schema PL_010h, `detPag/card` (`tpIntegra` obrigatório, `CNPJ`, `tBand` e `cAut` `minOccurs="0"`);
NT 2020.006 v1.30, RVs YA02a-10 (rejeição 441) e YA02a-20 (442); MOC 7.0 Anexo I, RV X02-10 (rejeição 753: "NFC-e com
Frete e não é entrega a domicílio", `modFrete<>9` e `indPres<>4`). Consultado em 26/11/2026.
**Estado:** confirmado. Também obrigatório (NT 2020.006, RV B25c-10, rejeição 434): `indIntermed` em toda NFC-e de saída
normal (`0` = sem intermediador, na venda própria). A NT 2026.006 (grupo `gPgtoVinc`, split payment) não se exige em
2026.

## 15. CRT 2 (Simples com sublimite estourado)

**Decisão:** o CRT 2 existe no DF (empresa do Simples com receita entre R$ 3,6 milhões e R$ 4,8 milhões recolhe ICMS
fora do Simples e usa a tabela de CST, não CSOSN). **Neste marco a gema só aceita CRT 1** e recusa outro valor antes de
montar o XML.
**Fontes:** MOC 7.0 Anexo I, campo C21 (`1`, `2`, `3`; `4` = MEI pela NT 2024.001) e RV C21-10 (rejeição 812, CRT 2 não
permitido na UF, "opcional, a critério da UF"); NT 2024.001 v1.20, RVs N12-20 (CST proibido para CRT 1 ou 4) e N12a-10
(CSOSN só para CRT 1 ou 4). Sublimite de 2026 para o DF: Portaria CGSN nº 54, de 17/11/2025 (R$ 3.600.000,00 para todos
os estados e o DF), lida por terceiros (Fenacon,
<https://fenacon.org.br/noticias/simples-nacional-sublimite-de-icms-e-iss-e-mantido-em-r-36-milhoes-para-2026/>).
Consultado em 26/11/2026.
**Estado:** regras do CRT confirmadas no MOC; o sublimite do DF vem de fonte de terceiros que cita a portaria (o texto
oficial da Portaria CGSN 54/2025 não foi aberto).

## 16. `vTotTrib` (Lei 12.741/2012)

**Decisão:** preencher `vTotTrib` em cada item (`vProd × p_tot_trib_sn / 100`, 2 casas) e no total (`ICMSTot/vTotTrib`
= soma exata dos itens), e imprimir no DANFE, na divisão IX, "Tributos totais incidentes (Lei Federal 12.741/2012):
R$ x,xx". O percentual vem de `p_tot_trib_sn` que o app já guarda (alíquota efetiva do Simples da empresa).
**Fontes:**
- Lei 12.741/2012, art. 1º (valor aproximado dos tributos no documento fiscal; § 2º permite painel ou meio eletrônico
  no lugar) e art. 2º (valores podem vir de instituição de âmbito nacional idônea):
  <https://www.planalto.gov.br/ccivil_03/_ato2011-2014/2012/lei/l12741.htm>.
- Decreto 8.264/2014, art. 2º, parágrafo único (em campo próprio ou em "Informações Complementares") e **art. 9º**: ME e
  EPP do Simples "poderão informar apenas a alíquota a que se encontram sujeitas nos termos do referido regime", somada
  de IPI e ST quando houver: <https://www.planalto.gov.br/ccivil_03/_ato2011-2014/2014/decreto/d8264.htm>.
- Manual do DANFE NFC-e 6.0, item 3.1.9.1: campos `vTotTrib` "não são de preenchimento obrigatório", impressão na
  divisão IX a critério do emissor; MOC 7.0 Anexo I, RV W16a-10: o total tem de bater com a soma dos itens (campo
  opcional, ausente = 0).
- Consultado em 26/11/2026.

**Estado:** confirmado: no XML é opcional; a lei pede a informação ao consumidor (cupom ou painel). Ressalva: com CSOSN
500 (ST), o art. 9º manda somar a ST; o `p_tot_trib_sn` sozinho não faz isso. Avisar o contador.

## 17. Inutilização de número de NFC-e na SVRS em 11/2026

**Decisão:** **continua vigente** para o DF. A gema usa o serviço `NFeInutilizacao4` da SVRS:
homologação `https://nfce-homologacao.svrs.rs.gov.br/ws/nfeinutilizacao/nfeinutilizacao4.asmx`, produção
`https://nfce.svrs.rs.gov.br/ws/nfeinutilizacao/nfeinutilizacao4.asmx`.
**Fontes:** NT 2023.002 v1.02 (out/2026), itens 2.5 e 5.1: o serviço de inutilização deixa de existir (rejeição 998)
**só para AC, BA e SP** (Ajustes SINIEF 38/2026 e 40/2026), a partir de 11/11/2026; relação de serviços da NFC-e da
SVRS, consultada em 26/11/2026: <https://dfe-portal.svrs.rs.gov.br/Nfce/Servicos>.
**Estado:** confirmado. Acompanhar: a mesma NT acaba com a autorização assíncrona em 05/04/2027 (a gema já é síncrona).

## 18. Textos obrigatórios em homologação

**Decisão:**
- `xProd` do **primeiro item**: `NOTA FISCAL EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL` (sem acentos, hífen
  simples).
- `dest/xNome`, **quando houver grupo `dest`**: `NF-E EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR FISCAL`. Na NFC-e
  sem consumidor identificado não há `dest` e a regra não se aplica.

**Fontes:** MOC 7.0 Anexo I, RV I04-10 (modelo 65, rejeição 373) e RV E04-20 (modelos 55/65, rejeição 598).
Consultado em 26/11/2026.
**Estado:** confirmado.

---

## 19. SOAP 1.2 e operações da SVRS (Task 5)

Em 27/11/2026, consultas aos cinco WSDLs de homologação (URLs da tabela abaixo + `?wsdl`),
usando `curl --cacert lib/nfce/ca/icp_brasil.pem`, retornaram HTTP 403 sem certificado de cliente.
Nessa conferência inicial, não foi usado certificado real nem executado `script/homologacao` contra a SVRS.

Confirmação alternativa no código-fonte do `nfephp-org/sped-nfe`, commit
`bc862a89ad89408d52c741bb0c9bebbfe6daf6aa`:

- [storage/wsnfe_4.00_mod65.xml](https://github.com/nfephp-org/sped-nfe/blob/bc862a89ad89408d52c741bb0c9bebbfe6daf6aa/storage/wsnfe_4.00_mod65.xml),
  grupo SVRS: `NFeAutorizacao4/nfeAutorizacaoLote`, `NFeConsultaProtocolo4/nfeConsultaNF`,
  `NFeStatusServico4/nfeStatusServicoNF`, `NFeRecepcaoEvento4/nfeRecepcaoEvento` e
  `NFeInutilizacao4/nfeInutilizacaoNF`.
- [src/Common/Tools.php](https://github.com/nfephp-org/sped-nfe/blob/bc862a89ad89408d52c741bb0c9bebbfe6daf6aa/src/Common/Tools.php),
  método `servico`: namespace `http://www.portalfiscal.inf.br/nfe/wsdl/<Servico>` e action
  `<namespace>/<operacao>`; `sendRequest` usa SOAP 1.2.
- [src/Tools.php](https://github.com/nfephp-org/sped-nfe/blob/bc862a89ad89408d52c741bb0c9bebbfe6daf6aa/src/Tools.php):
  payload em `nfeDadosMsg` no namespace do serviço, sem elemento intermediário com o nome da operação.

Cancelamentos na consulta foram conferidos também no XSD oficial local
`NFe/leiauteConsSitNFe_v4.00.xsd`: `retConsSitNFe` pode conter `retCancNFe/infCanc`
e `procEventoNFe` (com `evento` e `retEvento`).

Em 27/11/2026, o controlador executou `script/homologacao status` contra a SVRS homologação com um A1 real e obteve cStat 107 "Servico em Operacao".

**Estado:** contrato SOAP confirmado por fonte alternativa; status 107 com certificado real confirmado pelo controlador.

## Outras regras achadas na pesquisa (para os Tasks 3 a 6)

- **Endereços SVRS da NFC-e 4.00** (oficial, <https://dfe-portal.svrs.rs.gov.br/Nfce/Servicos>, 26/11/2026):

  | Serviço | Homologação | Produção |
  |---|---|---|
  | NFeAutorizacao 4.00 | `https://nfce-homologacao.svrs.rs.gov.br/ws/NfeAutorizacao/NFeAutorizacao4.asmx` | `https://nfce.svrs.rs.gov.br/ws/NfeAutorizacao/NFeAutorizacao4.asmx` |
  | NFeRetAutorizacao 4.00 | `https://nfce-homologacao.svrs.rs.gov.br/ws/NfeRetAutorizacao/NFeRetAutorizacao4.asmx` | `https://nfce.svrs.rs.gov.br/ws/NfeRetAutorizacao/NFeRetAutorizacao4.asmx` |
  | NFeInutilizacao 4.00 | `https://nfce-homologacao.svrs.rs.gov.br/ws/nfeinutilizacao/nfeinutilizacao4.asmx` | `https://nfce.svrs.rs.gov.br/ws/nfeinutilizacao/nfeinutilizacao4.asmx` |
  | NFeConsultaProtocolo 4.00 | `https://nfce-homologacao.svrs.rs.gov.br/ws/NfeConsulta/NfeConsulta4.asmx` | `https://nfce.svrs.rs.gov.br/ws/NfeConsulta/NfeConsulta4.asmx` |
  | NFeStatusServico 4.00 | `https://nfce-homologacao.svrs.rs.gov.br/ws/NfeStatusServico/NfeStatusServico4.asmx` | `https://nfce.svrs.rs.gov.br/ws/NfeStatusServico/NfeStatusServico4.asmx` |
  | RecepcaoEvento 4.00 | `https://nfce-homologacao.svrs.rs.gov.br/ws/recepcaoevento/recepcaoevento4.asmx` | `https://nfce.svrs.rs.gov.br/ws/recepcaoevento/recepcaoevento4.asmx` |

  O DF autoriza NFC-e na SVRS (confirmado também por `storage/autorizadores.json` do sped-nfe: `"65": "SVRS"` para DF).
  WSDL: URL + `?wsdl`. Manutenção programada da SVRS: domingos das 07h às 09h.
- **Autorização:** só síncrona (`indSinc=1`) e um `enviNFe` por NFC-e (NT 2025.001 GAP03a-3, NT 2023.002 GAP03a-4/6).
- **Atraso do `dhEmi`:** NFC-e normal com `dhEmi` mais de 5 minutos antes da recepção é rejeitada com 704 (MOC Anexo I,
  RV B09-40).
- **Contingência off-line no DF** (fora deste marco): transmitir até o primeiro dia útil seguinte à emissão (Portaria
  SEEC/DF 387/2019, art. 6º, § 1º, II).
- **CFOP x CSOSN em NFC-e:** CSOSN 102, 103, 300, 400 ou 900 só com CFOP 5.101, 5.102, 5.103, 5.104, 5.115 ou 5.910
  (N12a-40); CSOSN 500 só com 5.405, 5.656, 5.667 ou 5.910 (N12a-44) (NT 2024.001 v1.20).
- **NT 2026.008 v1.01** (no PL_010h, produção 16/11/2026): cria `vUnComLiq` (I11b) e `vProdLiq` (I11c) no item e
  `vProdLiqTot` (W01a) no total; a sequência é 0-1 e a RV I11c-10 (obrigatoriedade) é "implementação futura". Não enviar
  neste marco; se enviar, `vProdLiq = vUnComLiq × qCom` (±0,01) e `vProdLiqTot` = soma (RVs I11c-20, W01a-10/20).
- **Consumidor no DANFE:** "CONSUMIDOR NÃO IDENTIFICADO" quando não há `dest`; com `dest`, "CONSUMIDOR CPF:" ou
  "CONSUMIDOR CNPJ:" (manual 6.0, item 3.1.6).

---

# NF-e modelo 55 (venda para empresa no DF), pesquisa de 01/12/2026

Decisões do Pedro no PR 134 do Emite Nota (01/12/2026): só venda dentro do DF, CSOSN 102 e 500, sem frete
(`modFrete` 9), estender esta gema sem mudar o XML da NFC-e.

## 20. Autorizadora da NF-e do DF

**Decisão:** a NF-e do DF vai para a **SVRS**, nos hosts `nfe-homologacao.svrs.rs.gov.br` e `nfe.svrs.rs.gov.br` (não
os da NFC-e), com os mesmos serviços e operações SOAP 4.00.
**Fontes:** Portal Nacional, "Relação de Serviços Web" (`https://www.nfe.fazenda.gov.br/portal/webServices.aspx`):
"UF que utilizam a SVRS ... Para demais serviços relacionados com o sistema da NF-e: AC, AL, AP, CE, **DF**, ES, PA, PB,
PI, RJ, RN, RO, RR, SC, SE, TO"; endereços na página de serviços da NF-e da SVRS
(<https://dfe-portal.svrs.rs.gov.br/Nfe/Servicos>). A consulta cadastro do DF **não** está na lista da SVRS ("Para
serviço de Consulta Cadastro: AC, ES, RN, PB, SC"); a gema não implementa a consulta cadastro.
**Estado:** confirmado em 01/12/2026.

## 21. Carta de correção eletrônica (evento 110110)

**Decisão:** `envEvento` genérico (`envEvento_v1.00.xsd`, já na pasta) mais o `detEvento` validado à parte no
`e110110_v1.00.xsd`, copiado sem alteração do pacote "Evento CCe v1.01". Texto de 15 a 1000 caracteres, `xCondUso` fixo
(a frase acentuada do schema), `nSeqEvento` de 1 a 20 e `Id` = `ID110110` + chave + sequência com 2 dígitos. A carta
nova substitui as anteriores. Resposta 135 vira `:corrected`; 573 (duplicidade de evento) vira `:duplicate`.
**Fontes:** Portal Nacional › Documentos › Esquemas XML, "Esquemas XML NF-e - Pacote de Liberação Evento CCe v1.01
(30/05/2014)", `exibirArquivo.aspx?conteudo=%2B0MSTVshMl8%3D` (zip SHA-256
`c300695ae3344dcb0c000ec806559e7392c54f7be99599274965050112771f77`); MOC 7.0, Anexo II (eventos).
**Estado:** confirmado (schema); limite de 20 cartas pelo MOC, a conferir na primeira homologação.

## 22. Campos da NF-e que mudam em relação à NFC-e

- `mod` 55, `tpImp` 1 (DANFE retrato), sem `infNFeSupl` (QR Code é só da NFC-e).
- `indFinal` vem de quem emite (`consumidor_final:`); com `indIEDest` 9 a gema exige consumidor final (rejeição 696).
- `indPres` 1, 2, 3 ou 9 (`presenca:`); `idDest` 1, porque o destinatário precisa estar no DF (cMun 5300108).
- `dest` completo: CNPJ (inclusive alfanumérico, `TCnpj` do PL_010h aceita `[0-9A-Z]{12}[0-9]{2}`) ou CPF, `xNome`
  (em homologação, o texto obrigatório da rejeição 598), `enderDest`, `indIEDest` 1, 2 ou 9, `IE` só com 1 e `email`.
- O dígito do CNPJ alfanumérico usa o valor ASCII − 48 de cada caractere e o mesmo módulo 11 do CNPJ numérico
  (Receita Federal, IN RFB 2.229/2024 e NT 2025.001; exemplo `12.ABC.345/01DE-35`).
- Em homologação só o nome do destinatário é trocado; o texto do primeiro produto continua só na NFC-e.

## 23. DANFE A4

**Decisão:** `Nfce::Danfe` desenha o DANFE retrato com canhoto, quadro do emitente e do DANFE (entrada/saída, número,
série, folha), código de barras CODE-128C da chave, natureza da operação, protocolo, IE, CNPJ, destinatário, cálculo do
imposto, transportador, produtos e dados adicionais; os produtos continuam nas folhas seguintes, que repetem o
cabeçalho. A tabela de larguras do Code 128 é a da ISO/IEC 15417.
**Fonte:** MOC 7.0, Anexo II (Manual de Especificações Técnicas do DANFE).
**Estado:** layout conferido a olho no PDF gerado; a conferência com o contador fica para a homologação.

## 24. Distribuição DF-e (NF-e recebidas)

**Decisão:** `Nfce::AmbienteNacional#por_chave` (`consChNFe`) e `#por_nsu` (`distNSU`) no serviço
`NFeDistribuicaoDFe`, leiaute `distDFeInt` 1.01, com o `nfeDadosMsg` dentro do elemento `nfeDistDFeInteresse`. O pedido
é validado no `distDFeInt_v1.01.xsd`; os `docZip` (gzip + base64) são abertos com limite de 5 MB cada. 138 vira
`:found`, 137 `:none`, 656 `:blocked`; as recusas da consulta por chave (217, 632, 640, 641, 653, 654) viram `:rejected`.
**Fontes:**
- NT 2014.002 v1.40 (03/07/2026), Portal Nacional › Notas Técnicas, `exibirArquivo.aspx?conteudo=uWO2d/gTuWg=` (PDF
  SHA-256 `156dcb170e205c076a6da86aedf56a04afcec3aef8e373dd7fbf7ccb068da029`): itens 3.5 a 3.7 (resumo antes da
  manifestação, 90 dias), regras H10 a H19 e item 3.11.4 (uso indevido: 20 consultas por chave ou NSU por hora por
  CNPJ; 1 hora depois de 137 no `distNSU`; a 656 bloqueia 1 hora e consultar antes zera o tempo).
- Pacote de Liberação Distribuição de DF-e v1.04 (03/07/2026), Portal Nacional › Esquemas XML,
  `exibirArquivo.aspx?conteudo=IzuP2y0G6hk=` (zip SHA-256
  `9bd6d478dd04770016783a914111f3e2cc794c6a2f2b62ac7243fb101c138740`), copiado sem alteração para
  `schemas/PL_NFeDistDFe_104/`. O pacote não traz o `xmldsig-core-schema_v1.01.xsd` que `resNFe` e `resEvento`
  importam; a gema só valida o pedido (`distDFeInt`).
- Endereços do Ambiente Nacional: `nfephp-org/sped-nfe`, `storage/wsnfe_4.00_mod55.xml`, seção AN (consultado em
  03/12/2026); o envelope com `nfeDistDFeInteresse`: `src/Tools.php`, `sefazDistDFe`.
**Estado:** schemas e regras confirmados no Portal; endereços a conferir na primeira consulta em homologação.

## 25. Manifestação do destinatário

**Decisão:** `Nfce::Evento.manifestacao` com o `envEvento` genérico, `cOrgao` 91 (Ambiente Nacional), `nSeqEvento` 1 e
`Id` = `ID` + tipo + chave + `01`, e o `detEvento` validado no schema do evento: 210200 "Confirmacao da Operacao",
210210 "Ciencia da Operacao", 210220 "Desconhecimento da Operacao" (`xJust` opcional) e 210240 "Operacao nao
Realizada" (`xJust` obrigatório, 15 a 255 caracteres). 135 e 136 viram `:registered`; 573, `:duplicate`.
**Fontes:** Pacote de Liberação Evento Manifesta Destinatário v1.01 (30/05/2014), Portal Nacional › Esquemas XML,
`exibirArquivo.aspx?conteudo=Q7x6aqhBAy4=` (zip SHA-256
`05877dd4a4a42ea7e1b251a2c2ecc365d3c73f3a1a9794760486db7cbe2a116e`); os quatro `e2102x0_v1.00.xsd` copiados sem
alteração para `schemas/PL_010h_v1.03/Evento/`. `cOrgao` 91 para o Ambiente Nacional: `sped-nfe`,
`sefazManifesta` (`sefazEvento('AN', …)`).
**Estado:** schemas confirmados; prazos legais da manifestação a conferir.

## 26. TLS do Ambiente Nacional

**Decisão:** `lib/nfce/ca/ambiente_nacional.pem` com a AC SERPRO AR46 OV TLS CA 2025 e a GlobalSign Root R46, usado só
pelo `AmbienteNacional`. A cadeia ICP-Brasil da SVRS continua em `ca/icp_brasil.pem`.
**Fontes:** `openssl s_client` em `hom1.nfe.fazenda.gov.br` e `www1.nfe.fazenda.gov.br` (03/12/2026): folha emitida pela
AC SERPRO AR46, sem a intermediária no handshake. Intermediária pelo AIA
`http://secure.globalsign.com/cacert/acserproar46ovtlsca2025.crt` (SHA-256
`F2:70:95:D0:B4:0D:F7:65:59:94:04:01:1C:F8:B1:67:DA:06:26:0E:81:DD:A7:27:F1:63:EF:08:22:10:71:E4`, válida até
15/10/2030); raiz pelo AIA `http://secure.globalsign.com/cacert/rootr46.crt`, igual à do repositório do sistema (SHA-256
`4F:A3:12:6D:8D:3A:11:D1:C4:85:5A:4F:80:7C:BA:D6:CF:91:9D:3A:5A:88:B0:3B:EA:2C:63:72:D9:3C:40:C9`).
**Estado:** conferido com a folha de homologação (fixture `test/fixtures/an_homologacao_leaf.pem`, válida até
19/12/2026; o teste usa data fixa).
