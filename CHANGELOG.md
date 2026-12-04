# Histórico de alterações

## 0.3.0

- NF-e recebidas: `Nfce::AmbienteNacional` com a Distribuição DF-e (`por_chave` e `por_nsu`, leiaute distDFeInt 1.01
  do pacote PL_NFeDistDFe_104) e a manifestação do destinatário (`manifestar`: confirmação, ciência, desconhecimento e
  operação não realizada, `cOrgao` 91), validadas nos XSDs oficiais.
- CA própria para os servidores do Ambiente Nacional (AC SERPRO AR46 OV TLS CA 2025 e GlobalSign Root R46).
- `script/homologacao recebida|ciencia|distribuicao` para testar com o A1 da empresa destinatária.
- O envio SOAP passou para `Nfce::Transporte`, usado pelo `Client` e pelo `AmbienteNacional`; nada muda no XML da
  NFC-e e da NF-e.

## 0.2.0

- NF-e modelo 55 para venda dentro do DF: `Nota.new(modelo: 55, destinatario:, consumidor_final:, presenca:)`, com destinatário CNPJ (inclusive alfanumérico) ou CPF, endereço, indicador e inscrição estadual e e-mail. Sem QR Code e com `tpImp` 1.
- `Client.new(modelo: 55)` usa os endereços da NF-e da SVRS; consulta, cancelamento e inutilização (com `mod` 55) iguais aos da NFC-e.
- Na NF-e, cada item leva os grupos do PIS e da COFINS com CST 49 e sem valor (Simples Nacional); sem eles a SVRS recusa com a rejeição 745.
- Carta de correção (evento 110110) com `Client#corrigir`, validada no `e110110_v1.00.xsd` oficial.
- `Nfce::Danfe`: DANFE A4 retrato com código de barras CODE-128C, em várias folhas quando os itens não cabem.
- O XML da NFC-e não muda: `modelo:` continua 65 por padrão.

## 0.1.1

- Identifica os cStat 110, 301 e 302 como uso denegado em autorização e consulta, preservando protocolo e XML processado.
- Documenta que o número denegado foi registrado pela SEFAZ e nunca deve ser inutilizado.

## 0.1.0

- Primeira versão da gem Ruby para NFC-e 4.00 do Distrito Federal, com CRT 1, CSOSN 102/500 e emissão normal síncrona pela SVRS.
- Montagem e validação da nota pelos XSDs oficiais, assinatura XML com certificado A1 e QR Code online v3 ou v2 com CSC.
- Autorização, consulta, status do serviço, cancelamento e inutilização, com resultados estruturados para o app.
- DANFE NFC-e em PDF de 80 mm a partir do XML autorizado.
- Testes locais sem rede e script opcional de homologação com certificado próprio.
