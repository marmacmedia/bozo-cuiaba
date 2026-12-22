# Bozó Cuiabá (Flutter)

App mobile em Flutter do tradicional jogo de **Bozó conforme jogado em Cuiabá (MT)** com **pontuação curta**, tabela desenhada à caneta azul no papel, dados 3D realistas, copo de couro com áudio realista ao sacudir e reconhecimento de voz para gritar **"Embaixo!"** com proteção contra falsos positivos.

## Regras implementadas (Pontuação Curta — Cuiabá)

A tabela `#` de cada jogador traz a inicial marcada acima da grade e as 10 casas na ordem exata:

| Coluna 1 | Coluna 2 | Coluna 3 |
| --- | --- | --- |
| **Às** (1 a 5) | **Quadra** (4 a 20) | **Fu** — 10 pts (**15 de boca**) |
| **Duque** (2 a 10) | **Quina** (5 a 25) | **Seguida** — 20 pts (**25 de boca**) |
| **Terno** (3 a 15) | **Sena** (6 a 30) | **Quadrada** — 30 pts (**35 de boca**) |
| | | **General** — 40 pts (**General de boca vence na hora!**) |

## Funcionalidades

- **Modos de jogo:** Jogador × Bot (IA estratégica) e Jogador × Jogador (2 a 4 jogadores locais no mesmo aparelho), com iniciais personalizáveis acima de cada tabela.
- **Visual caneta azul no papel:** Grade `#` com linha inferior direita do General desenhada à mão, controles simples em tinta azul e contraste com dados 3D realistas + copo de couro.
- **Áudio realista embutido (100% offline):** Loop de 5 dados batendo no copo enquanto sacode, batida do copo na mesa, revelação dos dados, rabisco de caneta azul e alerta de "Embaixo".
- **Sacudir o copo:** Toque no botão **Sacudir Copo**, segure o copo de couro na tela ou chacoalhe fisicamente o celular (acelerômetro).
- **"Embaixo!" por voz + tratamento de reconhecimento indevido:**
  - Microfone escuta automaticamente `"Embaixo!"` em `pt_BR` enquanto o copo está sacudindo ou tampado na mesa.
  - Aviso imediato com botão rápido **"Não pedi"** para desfazer o pedido (tanto antes de levantar o copo quanto após revelar, antes de anotar).
  - Botão de um toque no topo para alternar para **Apenas Botão Manual (sem microfone)** e opção de **Filtro rigoroso contra ruído** nas configurações.

## Baixar o APK direto no celular (sem PC)

A cada atualização na branch `main`, o **GitHub Actions** (`.github/workflows/build_android_apk.yml`) roda `flutter analyze`, `flutter test`, compila o `app-release.apk` e publica automaticamente o arquivo `bozo-cuiaba.apk` em **Releases** (e também nos **Artifacts** da aba **Actions**).

## Como rodar e compilar localmente

```bash
flutter pub get
flutter test
flutter run                 # Android ou iOS conectado
flutter build apk --release # Gera APK Android
```
