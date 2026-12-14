<h1 align="center">Ruta</h1>

<p align="center">
  <b>Sua rota, do seu jeito.</b><br>
  App de mobilidade urbana em Flutter com modo Passageiro e modo Motorista, preço fechado, carona compartilhada e motoristas sem comissão.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/status-MVP-8B5CF6?style=flat-square&labelColor=0D0D12" alt="Status">
  <img src="https://github.com/dudazfd/ruta/actions/workflows/flutter-test.yml/badge.svg" alt="Testes">
  <img src="https://img.shields.io/badge/Flutter-0D0D12?style=flat-square&logo=flutter&logoColor=8B5CF6" alt="Flutter">
  <img src="https://img.shields.io/badge/Dart-3.6+-0D0D12?style=flat-square&logo=dart&logoColor=8B5CF6" alt="Dart">
  <img src="https://img.shields.io/badge/OpenStreetMap-0D0D12?style=flat-square&logo=openstreetmap&logoColor=8B5CF6" alt="OpenStreetMap">
  <img src="https://img.shields.io/badge/Figma-0D0D12?style=flat-square&logo=figma&logoColor=8B5CF6" alt="Figma">
  <img src="https://img.shields.io/badge/Android%20·%20iOS%20·%20Web-0D0D12?style=flat-square" alt="Plataformas">
</p>

<p align="center">
  <a href="#-problema">Problema</a> ·
  <a href="#-solução">Solução</a> ·
  <a href="#️-arquitetura-e-tecnologias">Arquitetura</a> ·
  <a href="#-como-executar">Como executar</a> ·
  <a href="#-demo">Demo</a> ·
  <a href="#-aprendizados">Aprendizados</a>
</p>

<!-- Print ou GIF principal: salve em docs/img/capa.png -->
<p align="center">
  <img src="docs/img/capa.png" alt="Tela principal do Ruta" width="320">
</p>

---

## 🎯 Problema

Quem usa apps de mobilidade no dia a dia convive com três incômodos: o **preço muda** entre o pedido e o fim da corrida, não dá para **escolher o tipo de viagem** (silenciosa, com pet) e quem faz o mesmo trajeto todos os dias precisa **pedir tudo de novo**. Do lado do motorista, a **comissão por corrida** consome boa parte do ganho, e ele nem sempre sabe quanto vai pagar à plataforma.

## 💡 Solução

O Ruta foi pensado para os dois lados da corrida.

**Modo Passageiro**
- **Mapa interativo** (OpenStreetMap) com origem, destino, rota pelas ruas e motoristas próximos
- **Busca de endereço** ou toque no mapa para escolher o destino
- **Preço fechado** antes de confirmar: R$ 5,00 + R$ 2,10/km + R$ 0,35/min (mínimo R$ 9,00; + R$ 2,50 em corridas pet friendly)
- **Preferências** de viagem silenciosa e pet friendly, salvas como padrão
- **Carona Express:** divide o trajeto e reduz o preço em até **60%** (+1 pessoa 30%, +2 pessoas 45%, +3 pessoas 60%)
- **Motoristas favoritos:** favoritar, filtrar e pedir direto com um favorito
- **Corridas recorrentes:** origem, destino, horário e dias da semana, com pausa e exclusão
- **Histórico** de corridas concluídas e canceladas
- **Compartilhar rota** e convidar para a Carona Express pelo WhatsApp e outros apps nativos

**Modo Motorista**
- **Taxa fixa transparente** (diária de R$ 19,90 ou mensal de R$ 349,00) e **0% de comissão**
- Solicitações simuladas para aceitar e concluir corridas, com acompanhamento de ganhos

> Os valores e os motoristas são **simulados** para demonstração.

## 🏗️ Arquitetura e Tecnologias

```mermaid
flowchart LR
    UI[Telas<br>Passageiro · Motorista · Agendamento] --> M[Modelos<br>Corrida · Motorista · Tarifa]
    UI --> RS[rota_service]
    UI --> SS[storage_service]
    RS -->|rota| OSRM[(OSRM)]
    RS -->|endereços| NOM[(Nominatim)]
    UI -->|tiles| OSM[(OpenStreetMap)]
    SS --> SP[(shared_preferences<br>no aparelho)]
```

| Necessidade | Tecnologia | Por que escolhi |
|---|---|---|
| Interface multiplataforma | Flutter + Dart | Um único código para Android, iOS e Web |
| Mapa | `flutter_map` + `latlong2` + tiles OpenStreetMap | Gratuito e sem chave de API |
| Rota pelas ruas | OSRM | Distância e tempo reais para calcular o preço |
| Busca de endereço | Nominatim | Geocodificação aberta, também sem chave |
| Dados no aparelho | `shared_preferences` | Favoritos, preferências, agendamentos, histórico e ganhos do motorista |
| Compartilhamento | `share_plus` | Usa a janela de compartilhar nativa do celular |
| Identidade visual | `google_fonts` (Plus Jakarta Sans) + protótipo no Figma | Tipografia e cores definidas antes do código |

**Decisões técnicas**
- **Sem chaves de API:** todo o mapa, a rota e a busca usam serviços abertos. O projeto roda em qualquer máquina logo depois do `flutter pub get`.
- **Serviços separados das telas:** `rota_service` concentra as chamadas HTTP e `storage_service` concentra a persistência. As telas não sabem de onde vêm os dados.
- **Preço calculado sobre a rota real** (distância e tempo do OSRM), e não em linha reta.
- **Funciona sem internet:** se o OSRM não responder em 8 segundos, o app estima a rota (linha reta × 1,3 a 22 km/h) e marca o resultado como estimado.
- **Respeito às políticas dos serviços abertos:** o app se identifica com `User-Agent` e limita as buscas no Nominatim a 1 por segundo, com uma fila interna.
- **Regras de negócio testadas:** o cálculo de tarifa, os descontos da Carona Express, a formatação em reais e a próxima ocorrência das corridas recorrentes têm testes automatizados, que rodam no GitHub Actions a cada envio.
- **Dados locais resilientes:** histórico limitado a 100 corridas, e um registro corrompido é ignorado sem apagar os demais.

## 📁 Estrutura do projeto

```text
lib/
├── main.dart                     # início, tema e navegação Passageiro/Motorista
├── theme/ruta_theme.dart         # cores, fonte e logo
├── models/ruta_models.dart       # Motorista, Corrida, Agendamento, tarifa
├── services/storage_service.dart # persistência (shared_preferences)
├── services/rota_service.dart    # rota (OSRM) e busca de endereço (Nominatim)
└── screens/
    ├── passageiro_home_screen.dart
    ├── agendamento_screen.dart
    └── motorista_home_screen.dart
```

## 🚀 Como executar

**Pré-requisitos:** Flutter SDK com Dart 3.6 ou superior. Para rodar no celular, Android Studio ou Xcode.

```bash
git clone https://github.com/dudazfd/ruta.git
cd ruta
flutter create . --platforms=android,ios,web   # recria as pastas de plataforma
flutter pub get
flutter run -d chrome     # no navegador
flutter run               # no celular ou emulador conectado
flutter test              # testes automatizados
```

Não é preciso configurar nenhuma chave de API.

## 📸 Demo

| Passageiro | Preço e preferências | Carona Express | Motorista |
|---|---|---|---|
| <img src="docs/img/passageiro.png" width="200"> | <img src="docs/img/preco.png" width="200"> | <img src="docs/img/carona.png" width="200"> | <img src="docs/img/motorista.png" width="200"> |

- 🎨 Protótipo no Figma: [link do protótipo]
- 🎥 Vídeo de demonstração: [link, se houver]

## 🧠 Aprendizados

- [Ex.: Como consumir APIs REST no Flutter e tratar o tempo de resposta e os erros de rede]
- [Ex.: Gerenciar o estado entre telas e manter preferências salvas no aparelho]
- [Ex.: Passar do protótipo no Figma para widgets reais]
- [Ex.: Pensar no produto para dois públicos diferentes, passageiro e motorista]

## 🗺️ Próximos passos

- [ ] Back-end real com autenticação e corridas em tempo real
- [ ] Notificações das corridas recorrentes
- [ ] Localização real do passageiro pelo GPS do aparelho
- [ ] Testes de widget das telas principais
- [ ] Servidor próprio de rotas e tiles para uso em escala

## 📚 Créditos dos dados

- Mapas: © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright)
- Rotas: [OSRM](https://project-osrm.org/)
- Busca de endereços: [Nominatim](https://nominatim.org/)

Os servidores públicos dessas ferramentas são usados aqui apenas para fins educacionais e de demonstração.

---

<p align="center">
  Feito por <a href="https://github.com/dudazfd">Duda Santos</a> ·
  <a href="https://www.linkedin.com/in/mariaeduardaferreirasantos">LinkedIn</a>
</p>
