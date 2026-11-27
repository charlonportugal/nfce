# Histórico de alterações

## 0.1.1

- Identifica os cStat 110, 301 e 302 como uso denegado em autorização e consulta, preservando protocolo e XML processado.
- Documenta que o número denegado foi registrado pela SEFAZ e nunca deve ser inutilizado.

## 0.1.0

- Primeira versão da gem Ruby para NFC-e 4.00 do Distrito Federal, com CRT 1, CSOSN 102/500 e emissão normal síncrona pela SVRS.
- Montagem e validação da nota pelos XSDs oficiais, assinatura XML com certificado A1 e QR Code online v3 ou v2 com CSC.
- Autorização, consulta, status do serviço, cancelamento e inutilização, com resultados estruturados para o app.
- DANFE NFC-e em PDF de 80 mm a partir do XML autorizado.
- Testes locais sem rede e script opcional de homologação com certificado próprio.
