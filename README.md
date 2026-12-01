# 🎧 BowieBar

![macOS](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)
![UI](https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-0A84FF)
![Zero Dependencies](https://img.shields.io/badge/Dependencies-Zero%20(Native)-34C759)
![License](https://img.shields.io/badge/License-MIT-blue)

**BowieBar** é um aplicativo nativo e ultraleve para a **Menu Bar do macOS** (sem Electron, sem dependências externas) feito para gerenciar fones Bluetooth no dia a dia — especialmente quando você alterna o mesmo fone entre vários aparelhos (**Mac, iPhone, Windows e Android**) — com **controle nativo de modos de áudio (DSP)** para fones **Baseus** via BLE GATT.

---

## ✨ Recursos Principais

### 1. Gerenciamento Multipoint & Áudio no macOS *(qualquer fone Bluetooth)*
- **Status e Bateria na Menu Bar:** ícone dinâmico + porcentagem de bateria em tempo real (`🎧 40%`) via `IOKit.ps` (com fallback via BLE).
- **Troca rápida com 1 clique ou atalho global (`⌃⌥B`):**
  - **Puxar para este Mac:** conecta o fone via Classic Bluetooth (`IOBluetooth`) e já define como saída de áudio padrão no `CoreAudio`.
  - **Liberar vaga Multipoint:** desconecta instantaneamente deste Mac (liberando 1 dos 2 slots Multipoint para **iPhone, Outro Mac, Windows ou Android**) e restaura automaticamente sua saída local preferida (ex.: Alto-falantes internos ou monitor externo).
  - **Alternância instantânea:** clique com o **botão direito** (ou **`Option + clique`**) no ícone da menu bar para conectar/desconectar na hora sem abrir o popover.
- **Painel "Liberar vaga para outro aparelho":** atalhos para **iPhone**, **Outro Mac**, **Windows** e **Android**, com suporte a **webhook HTTP ou comando shell opcional** em *Ajustes* para automatizar a reconexão em outro computador na rede local.
- **Trava Estéreo A2DP:** monitora mudanças de entrada no `CoreAudio` e mantém o microfone do Mac como entrada padrão enquanto o fone está conectado, evitando que navegadores ou chamadas (Teams/Meet/Zoom) derrubem o som para o perfil mono `16 kHz` (HFP).
- **Auto-liberação inteligente:**
  - **Ao bloquear tela ou repousar o Mac:** desconecta o fone automaticamente para não ocupar vaga do Multipoint à toa.
  - **Por inatividade de áudio:** monitora se há áudio tocando no fone (`kAudioDevicePropertyDeviceIsRunningSomewhere`) e libera a conexão após `5`, `10`, `15` ou `30` minutos em silêncio.
- **Iniciar com o macOS:** gerenciamento integrado via `LaunchAgent`.

### 2. Controle Universal de Áudio (DSP) para Fones Baseus *(via CoreBluetooth BLE)*
- **Suporte aos dois protocolos BLE da Baseus:**
  - **Framing `BA`/`AA` direto** (linha Bowie D05, Bass BP1 Pro, Bowie MC1, Bowie H1/H1i/H1s/M2s/MA10 etc.)
  - **Framing `789C` com CRC-16** (modelos mais recentes como a linha Bass BP1 Ultra)
  - Detecção automática de framing e exibição do selo de protocolo (`BLE · BA/AA` ou `BLE · 789C`) + versão de firmware.
- **Descoberta dinâmica de recursos:** consulta o fone em modo somente leitura e exibe na interface **apenas o que aquele modelo suporta**:
  - **Cancelamento de Ruído (ANC):** Normal / ANC / Transparência
  - **Áudio Espacial (BISA):** Normal / Música / Cinema / Jogo
  - **Equalizador (EQ):** 10 presets paramétricos (*Baseus Clássico, Graves Profundos, Voz Clara, Hi-Fi Live, Pop, Rock, Jazz, Clássica, Agudos e Acústico*)
  - **Modo Baixa Latência (Jogo):** reduz o atraso para ~60 ms
  - **Recursos extras detectados automaticamente:** Bass Boost, Redução de Ruído de Vento, Detecção no Ouvido (In-Ear), Multipoint no fone e bateria individual **E / D / Estojo** para fones TWS
- **Sincronização limpa:** desconecta o canal BLE automaticamente quando você libera o fone para outro aparelho (não bloqueia o app oficial da Baseus no iPhone/Android).
- **Visual limpo para outras marcas:** ao selecionar um fone que não é Baseus (AirPods, Sony, JBL, QCY etc.), o bloco de controles da Baseus se oculta automaticamente.

---

## 🧩 Compatibilidade

| Categoria | Conexão, Bateria, A2DP e Auto-liberar | Modos de Áudio (BLE DSP) |
| :--- | :---: | :---: |
| **Baseus Bowie D05** *(validado em hardware — FW 3.0.7)* | ✅ Completo | ✅ BISA, EQ e Baixa Latência |
| **Baseus (família `BA`/`AA` — ex.: BP1 Pro, Bowie H1/M2s/MC1)** | ✅ Completo | ✅ Detecção dinâmica (inclui ANC / TWS) |
| **Baseus (família `789C` — ex.: BP1 Ultra)** | ✅ Completo | ⚠️ Experimental (suporte `789C` + CRC-16) |
| **Qualquer outro fone Bluetooth (Apple, Sony, JBL, QCY...)** | ✅ Completo | — *(bloco Baseus oculto automaticamente)* |

---

## 🚀 Requisitos e Instalação

### Requisitos
- **macOS 13 (Ventura)** ou superior
- **Xcode Command Line Tools** (`xcode-select --install`) com Swift 5.9+

### Compilar e executar

```zsh
git clone https://github.com/phelype-dev/BowieBar.git
cd BowieBar
chmod +x build.sh
./build.sh
open build/BowieBar.app
```

### Instalar em `/Applications`

```zsh
cp -R build/BowieBar.app /Applications/
open /Applications/BowieBar.app
```

> **Permissão do macOS:** na primeira execução, o macOS solicitará permissão de **Bluetooth** para o BowieBar. Clique em **Permitir** para habilitar o controle de conexão e os modos de áudio BLE.

---

## ⌨️ Atalhos e Dicas de Uso

| Ação | Como fazer |
| :--- | :--- |
| Abrir painel completo | **Clique esquerdo** no ícone da menu bar |
| Conectar / Liberar na hora | **Clique direito** ou **`Option + clique`** no ícone |
| Atalho global (em qualquer app) | **`⌃⌥B`** *(configurável em Ajustes: `⌃⌥B`, `⌘⇧⌥B`, `⌃⇧B` ou desativado)* |
| Troca automatizada via rede (LAN) | Configure uma URL HTTP (`POST`) ou comando shell em **Ajustes → Ação opcional de Handoff** |

---

## 🗂️ Estrutura do Projeto

```text
BowieBar/
├── Package.swift                      # Definição do pacote Swift (sem dependências externas)
├── build.sh                           # Compila em release, gera BowieBar.app e assina (ad-hoc)
├── Resources/
│   └── Info.plist                     # LSUIElement (menu bar only) e permissão Bluetooth
└── Sources/BowieBar/
    ├── main.swift                     # NSApplication, NSStatusItem e NSPopover
    ├── Models.swift                   # Modelos, presets paramétricos de EQ e estados
    ├── AppController.swift            # Orquestrador central, observadores de repouso/inatividade
    ├── BluetoothManager.swift         # Controle Classic Bluetooth via IOBluetooth
    ├── BaseusProtocol.swift           # Codecs BLE Baseus (BA/AA e 789C com CRC-16)
    ├── BowieBLEManager.swift          # Cliente CoreBluetooth GATT e descoberta de recursos
    ├── AudioManager.swift             # CoreAudio (saída padrão, atividade e trava A2DP)
    ├── BatteryMonitor.swift           # Leitura nativa de bateria via IOKit.ps
    ├── HotKeyManager.swift            # Atalho global via Carbon RegisterEventHotKey
    ├── LaunchAgentHelper.swift        # Gerenciamento do LaunchAgent de inicialização
    └── PopoverView.swift              # Interface nativa SwiftUI (abas Controle e Ajustes)
```

---

## 📡 Resumo do Protocolo BLE Baseus

O canal GATT padrão da Baseus utiliza:
- **Service UUID:** `53527AA4-29F7-AE11-4E74-997334782568`
- **Write Characteristic:** `EE684B1A-1E9B-ED3E-EE55-F894667E92AC`
- **Read / Notify Characteristic:** `654B749C-E37F-AE1F-EBAB-40CA133E3690`

| Recurso | Consulta (`App → Fone`) | Alteração (`App → Fone`) | Resposta (`Fone → App`) |
| :--- | :--- | :--- | :--- |
| Bateria (E/D) | `BA 02` | — | `AA 02 <L%> 00 <R%> 01` |
| Bateria do Estojo | `BA 27` | — | `AA 27 <case%> <charging>` |
| Firmware | `BA 19` | — | `AA 19 01 <maj/min> <patch> ...` |
| ANC / Transparência | `BA 33` | `BA 34 <00\|01\|02> <param>` | `AA 33 <mode> <param> ...` |
| Áudio Espacial (BISA) | `BA 42` | `BA 43 <00..03>` | `AA 42 <mode>` |
| Equalizador (EQ) | `BA 30` | `BA 31 <id> [filtros LE16]` | `AA 30 <id>` |
| Modo Baixa Latência | `BA 23` | `BA 24 <00\|01>` | `AA 23 <00\|01>` |
| Bass Boost | `BA 53` | `BA 54 <00\|01>` | `AA 53 <00\|01>` |
| Redução de Vento | `BA 51` | `BA 52 <00\|01>` | `AA 51 ... <00\|01>` |
| Detecção no Ouvido | `BA 25` | `BA 26 <00\|01>` | `AA 25 <00\|01>` |
| Multipoint (Fone) | `BA 57` | `BA 58 <00\|01>` | `AA 57 ... <00\|01>` |

---

## 🙏 Créditos e Referências

- Referências de protocolo BLE da família Baseus inspiradas nas pesquisas open-source dos projetos [hoan02/b4s](https://github.com/hoan02/b4s) e [elaxptr/baseus-desktop](https://github.com/elaxptr/baseus-desktop).
- Este é um projeto independente e não oficial, sem afiliação com a Baseus.

---

## 📄 Licença

Distribuído sob a licença **MIT**. Veja o arquivo [LICENSE](LICENSE) para mais detalhes.
