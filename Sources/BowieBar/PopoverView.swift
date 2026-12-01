import SwiftUI

struct PopoverView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()

            Picker("", selection: $controller.selectedTab) {
                ForEach(PopoverTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 6)

            if controller.selectedTab == .control {
                controlTab
            } else {
                settingsTab
            }

            Divider()
            footerView
        }
        .frame(width: 332)
    }

    // MARK: - Header
    private var headerView: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(controller.isConnected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12))
                    .frame(width: 40, height: 40)

                Image(systemName: controller.isConnected ? "headphones" : "headphones")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(controller.isConnected ? Color.accentColor : Color.secondary)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(controller.targetDisplayName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)

                    Spacer()

                    if let battery = controller.battery {
                        HStack(spacing: 3) {
                            Image(systemName: batterySymbol(for: battery))
                                .font(.system(size: 11))
                                .foregroundStyle(batteryColor(for: battery))
                            Text("\(battery.percentage)%")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(batteryColor(for: battery))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(batteryColor(for: battery).opacity(0.12))
                        .clipShape(Capsule())
                    }
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 7, height: 7)

                    Text(statusSubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if controller.isConnected {
                    HStack(spacing: 6) {
                        Text(controller.audioQualityLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(controller.isDegradedToHFP ? .orange : .secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background((controller.isDegradedToHFP ? Color.orange : Color.secondary).opacity(0.12))
                            .clipShape(Capsule())

                        if let fw = controller.bleState.firmwareVersion {
                            Text("FW \(fw)")
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }

                        if controller.isAudioPlayingOnHeadset {
                            Label("Tocando", systemImage: "waveform")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.green)
                        } else if let rem = controller.idleSecondsRemaining {
                            Text("Libera em \(formatDuration(rem))")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 1)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    // MARK: - Control Tab
    private var controlTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Primary Action Button
            Button(action: { controller.toggleConnection() }) {
                HStack(spacing: 8) {
                    if controller.transition != .idle {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: controller.isConnected ? "eject.fill" : "bolt.horizontal.fill")
                            .font(.system(size: 13, weight: .semibold))
                    }

                    Text(primaryButtonTitle)
                        .font(.system(size: 13, weight: .semibold))

                    Spacer()

                    if controller.hotKeyPreset != .disabled {
                        Text(controller.hotKeyPreset.displayName)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.18))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity)
                .background(controller.isConnected ? Color.orange.opacity(0.9) : Color.accentColor)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .disabled(controller.transition != .idle)

            if controller.isConnected && !controller.isHeadsetDefaultOutput {
                Button(action: { controller.switchAudioOutputToHeadset() }) {
                    HStack {
                        Image(systemName: "speaker.wave.2.fill")
                        Text("Usar fone como saída de áudio agora")
                        Spacer()
                    }
                    .font(.system(size: 11.5, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.12))
                    .foregroundStyle(Color.accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }

            // Universal Baseus Audio Modes (BLE DSP Control — auto-hidden on non-Baseus headsets)
            if controller.shouldShowBaseusControls {
                audioModesSection
            }

            // Multi-device Handoff Grid
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Liberar vaga para outro aparelho")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Multipoint (2 slots)")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(RemoteDeviceKind.allCases) { device in
                        let isSelected = !controller.isConnected && controller.lastHandoffTarget == device
                        Button(action: {
                            if controller.isConnected {
                                controller.disconnect(forRemoteTarget: device)
                            } else {
                                controller.lastHandoffTarget = device
                                controller.showStatus(device.shortHint, isError: false)
                            }
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: device.symbolName)
                                    .font(.system(size: 12))
                                    .frame(width: 16)
                                Text(device.displayName)
                                    .font(.system(size: 12, weight: .medium))
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.green)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 7)
                                    .fill(isSelected ? Color.green.opacity(0.14) : Color.secondary.opacity(0.09))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7)
                                    .stroke(isSelected ? Color.green.opacity(0.45) : Color.clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(controller.transition != .idle)
                    }
                }
            }

            Divider()

            // Quick Toggles
            VStack(spacing: 8) {
                Toggle(isOn: $controller.keepA2DPQuality) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Trava Estéreo A2DP")
                            .font(.system(size: 12, weight: .medium))
                        Text("Mantém microfone do Mac para evitar áudio 16 kHz")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                Toggle(isOn: $controller.releaseOnLockOrSleep) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Liberar ao bloquear / repousar Mac")
                            .font(.system(size: 12, weight: .medium))
                        Text("Desconecta automaticamente para não segurar vaga")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            if let msg = controller.statusMessage {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: controller.isErrorMessage ? "exclamationmark.triangle.fill" : "info.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(controller.isErrorMessage ? .red : .accentColor)
                        .padding(.top, 1)
                    Text(msg)
                        .font(.system(size: 11))
                        .foregroundStyle(controller.isErrorMessage ? .red : .primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background((controller.isErrorMessage ? Color.red : Color.accentColor).opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 7))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Universal Baseus Audio DSP Modes (Dynamic Capabilities)
    private var audioModesSection: some View {
        let caps = controller.bleState.capabilities

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Modos de Áudio (Baseus)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                if controller.bleState.isConnected {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Text(controller.bleState.framing.badgeLabel)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                } else if controller.bleState.isConnecting {
                    HStack(spacing: 4) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("Detectando...")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Button("Reconectar BLE") {
                        controller.reconnectBLE()
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                }
            }

            // TWS Earbuds L/R/Case Battery Strip (shown automatically when TWS case or split L/R battery is reported)
            if controller.bleState.isConnected,
               (caps.caseBattery || (controller.bleState.leftBattery != nil && controller.bleState.rightBattery != nil && controller.bleState.leftBattery != controller.bleState.rightBattery)) {
                HStack(spacing: 8) {
                    if let l = controller.bleState.leftBattery {
                        Label("E \(l)%", systemImage: "l.circle")
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    if let r = controller.bleState.rightBattery {
                        Label("D \(r)%", systemImage: "r.circle")
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    if let c = controller.bleState.caseBattery {
                        Label("Estojo \(c)%", systemImage: controller.bleState.caseCharging ? "bolt.fill" : "battery.100")
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 2)
            }

            if controller.bleState.isConnected && !caps.hasAnyAudioControl {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("Lendo recursos suportados pelo fone...")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }

            // ANC / Noise Control (shown automatically on Baseus models with ANC)
            if caps.anc {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Cancelamento de Ruído")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)

                    HStack(spacing: 4) {
                        ForEach(BaseusANCMode.allCases) { mode in
                            let isActive = controller.bleState.ancMode == mode
                            Button(action: { controller.setANCMode(mode) }) {
                                VStack(spacing: 3) {
                                    Image(systemName: mode.symbolName)
                                        .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                                    Text(mode.displayName)
                                        .font(.system(size: 10, weight: isActive ? .semibold : .regular))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(isActive ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.08))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(isActive ? Color.accentColor.opacity(0.6) : Color.clear, lineWidth: 1)
                                )
                                .foregroundStyle(isActive ? Color.accentColor : Color.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Spatial Audio (BISA) 4-button selector
            if caps.spatial {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Áudio Espacial (BISA)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)

                    HStack(spacing: 4) {
                        ForEach(SpatialAudioMode.allCases) { mode in
                            let isActive = controller.bleState.spatialMode == mode
                            Button(action: { controller.setSpatialMode(mode) }) {
                                VStack(spacing: 3) {
                                    Image(systemName: mode.symbolName)
                                        .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                                    Text(mode.displayName)
                                        .font(.system(size: 10, weight: isActive ? .semibold : .regular))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(isActive ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.08))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(isActive ? Color.accentColor.opacity(0.6) : Color.clear, lineWidth: 1)
                                )
                                .foregroundStyle(isActive ? Color.accentColor : Color.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Equalizer (EQ) preset picker
            if caps.eq {
                HStack(spacing: 8) {
                    Text("Equalizador")
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { controller.bleState.eqPreset },
                        set: { controller.setEQPreset($0) }
                    )) {
                        ForEach(BowieEQPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 165)
                }
            }

            // Low Latency (Game Mode)
            if caps.lowLatency {
                Toggle(isOn: Binding(
                    get: { controller.bleState.lowLatencyEnabled },
                    set: { controller.setLowLatency($0) }
                )) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Modo Baixa Latência (Jogo)")
                            .font(.system(size: 11.5, weight: .medium))
                        Text("Reduz atraso do áudio para ~60 ms")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            // Extra hardware toggles (only shown on Baseus models that report support)
            if caps.bassBoost {
                Toggle("Bass Boost (Reforço de Graves)", isOn: Binding(
                    get: { controller.bleState.bassBoostEnabled },
                    set: { controller.setBassBoost($0) }
                ))
                .font(.system(size: 11.5, weight: .medium))
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            if caps.windNoise {
                Toggle("Redução de Ruído de Vento", isOn: Binding(
                    get: { controller.bleState.windNoiseEnabled },
                    set: { controller.setWindNoise($0) }
                ))
                .font(.system(size: 11.5, weight: .medium))
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            if caps.inEar {
                Toggle("Detecção no Ouvido (In-Ear)", isOn: Binding(
                    get: { controller.bleState.inEarEnabled },
                    set: { controller.setInEar($0) }
                ))
                .font(.system(size: 11.5, weight: .medium))
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            if caps.multipointToggle {
                Toggle("Conexão Dupla (Multipoint no Fone)", isOn: Binding(
                    get: { controller.bleState.multipointEnabled },
                    set: { controller.setMultipoint($0) }
                ))
                .font(.system(size: 11.5, weight: .medium))
                .toggleStyle(.switch)
                .controlSize(.small)
            }
        }
        .padding(9)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Settings Tab
    private var settingsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Target Headset
                VStack(alignment: .leading, spacing: 4) {
                    Text("Fone Bluetooth principal")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Picker("", selection: $controller.targetAddress) {
                        ForEach(controller.pairedDevices) { dev in
                            Text("\(dev.name) (\(dev.formattedAddress))").tag(dev.address)
                        }
                    }
                    .labelsHidden()
                }

                // Fallback Output
                VStack(alignment: .leading, spacing: 4) {
                    Text("Saída do Mac ao liberar o fone")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Picker("", selection: $controller.fallbackOutputUID) {
                        ForEach(controller.nonBluetoothOutputs, id: \.uid) { dev in
                            Text(dev.name).tag(dev.uid)
                        }
                    }
                    .labelsHidden()
                }

                // Preferred Mic for A2DP lock
                VStack(alignment: .leading, spacing: 4) {
                    Text("Microfone da Trava Estéreo A2DP")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Picker("", selection: $controller.preferredMicUID) {
                        ForEach(controller.nonBluetoothInputs, id: \.uid) { dev in
                            Text(dev.name).tag(dev.uid)
                        }
                    }
                    .labelsHidden()
                }

                // Idle release
                VStack(alignment: .leading, spacing: 4) {
                    Text("Auto-liberar por inatividade de áudio")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Picker("", selection: $controller.idleReleaseOption) {
                        ForEach(IdleReleaseOption.allCases) { opt in
                            Text(opt.displayName).tag(opt)
                        }
                    }
                    .labelsHidden()
                }

                // Hotkey
                VStack(alignment: .leading, spacing: 4) {
                    Text("Atalho global (Puxar / Liberar)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Picker("", selection: $controller.hotKeyPreset) {
                        ForEach(HotKeyPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                    .labelsHidden()
                }

                Toggle("Iniciar BowieBar com o macOS", isOn: $controller.launchAtLogin)
                    .font(.system(size: 12))
                    .toggleStyle(.switch)
                    .controlSize(.small)

                Divider()

                // Optional Phase 2 Handoff Hooks
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ação opcional de Handoff (URL ou comando)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text("Executado em segundo plano ao liberar para o aparelho (ex.: webhook LAN para Windows ou outro Mac).")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)

                    ForEach([RemoteDeviceKind.otherMac, .windows, .android], id: \.self) { kind in
                        HStack(spacing: 6) {
                            Image(systemName: kind.symbolName)
                                .frame(width: 14)
                                .foregroundStyle(.secondary)
                            TextField(
                                "\(kind.displayName): ex. http://192.168.x.x:8787/connect",
                                text: Binding(
                                    get: { controller.handoffCommand(for: kind) },
                                    set: { controller.setHandoffCommand($0, for: kind) }
                                )
                            )
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11))
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(maxHeight: 310)
    }

    // MARK: - Footer
    private var footerView: some View {
        HStack {
            Text("Clique direito no ícone: alternar rápido")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)

            Spacer()

            Button(action: { controller.refreshAll() }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11))
            }
            .buttonStyle(.borderless)
            .help("Atualizar status Bluetooth e bateria")

            Button("Sair") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: - Display Helpers
    private var statusDotColor: Color {
        switch controller.transition {
        case .connecting, .disconnecting:
            return .yellow
        case .idle:
            return controller.isConnected ? .green : .gray
        }
    }

    private var statusSubtitle: String {
        switch controller.transition {
        case .connecting:
            return "Conectando a este Mac..."
        case .disconnecting:
            return "Liberando vaga Multipoint..."
        case .idle:
            if controller.isConnected {
                return "Conectado a este Mac"
            }
            if let target = controller.lastHandoffTarget {
                return "Liberado para \(target.displayName)"
            }
            return "Desconectado deste Mac"
        }
    }

    private var primaryButtonTitle: String {
        switch controller.transition {
        case .connecting:
            return "Conectando..."
        case .disconnecting:
            return "Desconectando..."
        case .idle:
            return controller.isConnected ? "Liberar para outro dispositivo" : "Puxar para este Mac"
        }
    }

    private func batterySymbol(for battery: BatteryStatus) -> String {
        if battery.isCharging { return "battery.100.bolt" }
        switch battery.percentage {
        case 80...100: return "battery.100"
        case 55..<80: return "battery.75"
        case 30..<55: return "battery.50"
        case 15..<30: return "battery.25"
        default: return "battery.0"
        }
    }

    private func batteryColor(for battery: BatteryStatus) -> Color {
        if battery.isCharging { return .green }
        if battery.percentage <= 20 { return .red }
        if battery.percentage <= 40 { return .orange }
        return .green
    }

    private func formatDuration(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }
}
