import Foundation
import AppKit
import Combine

@MainActor
final class AppController: ObservableObject {
    // MARK: - Published State
    @Published var pairedDevices: [PairedBluetoothDevice] = []
    @Published var targetAddress: String {
        didSet {
            UserDefaults.standard.set(targetAddress, forKey: Keys.targetAddress)
            refreshAll()
        }
    }
    @Published var isConnected: Bool = false
    @Published var transition: ConnectionTransition = .idle
    @Published var battery: BatteryStatus? = nil

    @Published var outputDevices: [AudioDeviceInfo] = []
    @Published var inputDevices: [AudioDeviceInfo] = []
    @Published var isHeadsetDefaultOutput: Bool = false
    @Published var isHeadsetDefaultInput: Bool = false
    @Published var headsetOutputSampleRate: Double = 0
    @Published var isAudioPlayingOnHeadset: Bool = false

    @Published var lastHandoffTarget: RemoteDeviceKind? = nil
    @Published var statusMessage: String? = nil
    @Published var isErrorMessage: Bool = false
    @Published var idleSecondsRemaining: Int? = nil
    @Published var selectedTab: PopoverTab = .control
    @Published var bleState: BowieBLEState = BowieBLEState()

    // MARK: - Settings
    @Published var keepA2DPQuality: Bool {
        didSet {
            UserDefaults.standard.set(keepA2DPQuality, forKey: Keys.keepA2DPQuality)
            if keepA2DPQuality {
                enforceA2DPQualityIfNeeded()
            }
        }
    }

    @Published var releaseOnLockOrSleep: Bool {
        didSet {
            UserDefaults.standard.set(releaseOnLockOrSleep, forKey: Keys.releaseOnLockOrSleep)
        }
    }

    @Published var idleReleaseOption: IdleReleaseOption {
        didSet {
            UserDefaults.standard.set(idleReleaseOption.rawValue, forKey: Keys.idleReleaseMinutes)
            resetIdleTimerState()
        }
    }

    @Published var fallbackOutputUID: String {
        didSet {
            UserDefaults.standard.set(fallbackOutputUID, forKey: Keys.fallbackOutputUID)
        }
    }

    @Published var preferredMicUID: String {
        didSet {
            UserDefaults.standard.set(preferredMicUID, forKey: Keys.preferredMicUID)
            if keepA2DPQuality {
                enforceA2DPQualityIfNeeded()
            }
        }
    }

    @Published var hotKeyPreset: HotKeyPreset {
        didSet {
            UserDefaults.standard.set(hotKeyPreset.rawValue, forKey: Keys.hotKeyPreset)
            registerHotKey()
        }
    }

    @Published var launchAtLogin: Bool = LaunchAgentHelper.isEnabled {
        didSet {
            guard launchAtLogin != oldValue else { return }
            do {
                try LaunchAgentHelper.setEnabled(launchAtLogin)
            } catch {
                showStatus("Erro ao configurar inicialização: \(error.localizedDescription)", isError: true)
                launchAtLogin = LaunchAgentHelper.isEnabled
            }
        }
    }

    @Published var handoffCommands: [String: String] {
        didSet {
            UserDefaults.standard.set(handoffCommands, forKey: Keys.handoffCommands)
        }
    }

    var onStatusBarNeedsUpdate: (() -> Void)?

    // MARK: - Managers
    private let bluetooth = BluetoothManager()
    private let bleManager = BowieBLEManager()
    private let audio = AudioManager()
    private let batteryMonitor = BatteryMonitor()
    private let hotKeyManager = HotKeyManager()

    private var pollTimer: Timer?
    private var idleStartDate: Date?
    private var statusClearWorkItem: DispatchWorkItem?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var screenLockObserver: NSObjectProtocol?

    private enum Keys {
        static let targetAddress = "bowiebar.targetAddress"
        static let keepA2DPQuality = "bowiebar.keepA2DPQuality"
        static let releaseOnLockOrSleep = "bowiebar.releaseOnLockOrSleep"
        static let idleReleaseMinutes = "bowiebar.idleReleaseMinutes"
        static let fallbackOutputUID = "bowiebar.fallbackOutputUID"
        static let preferredMicUID = "bowiebar.preferredMicUID"
        static let hotKeyPreset = "bowiebar.hotKeyPreset"
        static let handoffCommands = "bowiebar.handoffCommands"
    }

    var targetDevice: PairedBluetoothDevice? {
        pairedDevices.first(where: { $0.address == targetAddress }) ?? pairedDevices.first
    }

    var targetDisplayName: String {
        targetDevice?.name ?? "Baseus Bowie D05"
    }

    var isLikelyBaseusTarget: Bool {
        BaseusProtocol.looksLikeBaseusDevice(name: targetDisplayName)
    }

    var shouldShowBaseusControls: Bool {
        isConnected && (bleState.isConnected || bleState.isConnecting || isLikelyBaseusTarget)
    }

    var nonBluetoothOutputs: [AudioDeviceInfo] {
        outputDevices.filter { !$0.isBluetooth }
    }

    var nonBluetoothInputs: [AudioDeviceInfo] {
        inputDevices.filter { !$0.isBluetooth }
    }

    var audioQualityLabel: String {
        guard isConnected else { return "Desconectado" }
        if isHeadsetDefaultInput || (headsetOutputSampleRate > 0 && headsetOutputSampleRate <= 24000) {
            let khz = headsetOutputSampleRate > 0 ? String(format: "%.0f kHz", headsetOutputSampleRate / 1000.0) : "16 kHz"
            return "HFP Ligação (\(khz))"
        }
        if headsetOutputSampleRate > 0 {
            let khz = String(format: "%.1f kHz", headsetOutputSampleRate / 1000.0)
            return "A2DP Estéreo (\(khz))"
        }
        return "A2DP Conectado"
    }

    var isDegradedToHFP: Bool {
        isConnected && (isHeadsetDefaultInput || (headsetOutputSampleRate > 0 && headsetOutputSampleRate <= 24000))
    }

    // MARK: - Init
    init() {
        let ud = UserDefaults.standard

        self.targetAddress = ud.string(forKey: Keys.targetAddress) ?? BluetoothManager.defaultBowieAddress
        self.keepA2DPQuality = ud.object(forKey: Keys.keepA2DPQuality) == nil ? true : ud.bool(forKey: Keys.keepA2DPQuality)
        self.releaseOnLockOrSleep = ud.object(forKey: Keys.releaseOnLockOrSleep) == nil ? true : ud.bool(forKey: Keys.releaseOnLockOrSleep)
        self.idleReleaseOption = IdleReleaseOption(rawValue: ud.integer(forKey: Keys.idleReleaseMinutes)) ?? .off
        self.fallbackOutputUID = ud.string(forKey: Keys.fallbackOutputUID) ?? ""
        self.preferredMicUID = ud.string(forKey: Keys.preferredMicUID) ?? ""
        self.hotKeyPreset = HotKeyPreset(rawValue: ud.string(forKey: Keys.hotKeyPreset) ?? "") ?? .ctrlOptB
        self.handoffCommands = (ud.dictionary(forKey: Keys.handoffCommands) as? [String: String]) ?? [:]

        setupObservers()
        refreshAll()
        selectDefaultFallbackDevicesIfEmpty()
        registerHotKey()

        if keepA2DPQuality && isConnected {
            enforceA2DPQualityIfNeeded()
        }
    }

    // MARK: - Setup & Polling
    private func setupObservers() {
        bluetooth.startObserving { [weak self] in
            Task { @MainActor in
                self?.refreshAll()
            }
        }

        audio.startObserving { [weak self] in
            Task { @MainActor in
                self?.refreshAudioState()
                if self?.keepA2DPQuality == true && self?.isConnected == true {
                    self?.enforceA2DPQualityIfNeeded()
                }
            }
        }

        batteryMonitor.start { [weak self] in
            Task { @MainActor in
                self?.refreshBattery()
            }
        }

        bleManager.onStateUpdate = { [weak self] newState in
            Task { @MainActor in
                guard let self else { return }
                self.bleState = newState
                if self.battery == nil, let blePct = newState.batteryPercent, self.isConnected {
                    self.battery = BatteryStatus(percentage: blePct, isCharging: false)
                    self.onStatusBarNeedsUpdate?()
                }
            }
        }

        let nc = NSWorkspace.shared.notificationCenter
        let sleepObs = nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.handleSleepOrLock(reason: "Mac entrou em repouso")
            }
        }
        let screenSleepObs = nc.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.handleSleepOrLock(reason: "Tela desligada")
            }
        }
        workspaceObservers = [sleepObs, screenSleepObs]

        screenLockObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSleepOrLock(reason: "Tela bloqueada")
            }
        }

        pollTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.periodicTick()
            }
        }
    }

    private func registerHotKey() {
        hotKeyManager.register(preset: hotKeyPreset) { [weak self] in
            Task { @MainActor in
                self?.toggleConnection()
            }
        }
    }

    private func selectDefaultFallbackDevicesIfEmpty() {
        if fallbackOutputUID.isEmpty, let builtIn = audio.findBuiltInOutput() {
            fallbackOutputUID = builtIn.uid
        }
        if preferredMicUID.isEmpty, let builtInMic = audio.findBuiltInInput() {
            preferredMicUID = builtInMic.uid
        }
    }

    // MARK: - Refresh
    func refreshAll() {
        pairedDevices = bluetooth.pairedDevices()

        if !pairedDevices.contains(where: { $0.address == targetAddress }),
           let firstAudio = pairedDevices.first(where: { $0.isAudioDevice }) ?? pairedDevices.first {
            targetAddress = firstAudio.address
        }

        let wasConnected = isConnected
        isConnected = bluetooth.isConnected(address: targetAddress)
        if isConnected {
            bluetooth.registerDisconnectObserver(forAddress: targetAddress)
            if !wasConnected {
                lastHandoffTarget = nil
                resetIdleTimerState()
            }
            if isLikelyBaseusTarget && !bleState.isConnected && !bleState.isConnecting {
                bleManager.connectIfPossible(forAddress: targetAddress, deviceName: targetDisplayName)
            } else if !isLikelyBaseusTarget && (bleState.isConnected || bleState.isConnecting) {
                bleManager.disconnect()
            }
        } else {
            idleStartDate = nil
            idleSecondsRemaining = nil
            if bleState.isConnected || bleState.isConnecting {
                bleManager.disconnect()
            }
        }

        refreshBattery()
        refreshAudioState()
        onStatusBarNeedsUpdate?()
    }

    func refreshBattery() {
        if isConnected {
            if let iokitBattery = batteryMonitor.readBattery(matchingDeviceName: targetDisplayName, address: targetAddress) {
                battery = iokitBattery
            } else if let blePct = bleState.batteryPercent {
                battery = BatteryStatus(percentage: blePct, isCharging: false)
            } else {
                battery = nil
            }
        } else {
            battery = nil
        }
        onStatusBarNeedsUpdate?()
    }

    func refreshAudioState() {
        outputDevices = audio.outputDevices()
        inputDevices = audio.inputDevices()

        let defaultOut = audio.defaultOutputDeviceID()
        let defaultIn = audio.defaultInputDeviceID()

        if let headsetOut = audio.findOutputDevice(matchingName: targetDisplayName, bluetoothAddress: targetAddress) {
            isHeadsetDefaultOutput = (defaultOut == headsetOut.id)
            headsetOutputSampleRate = headsetOut.sampleRate
            isAudioPlayingOnHeadset = audio.isDeviceRunningSomewhere(deviceID: headsetOut.id)
        } else {
            isHeadsetDefaultOutput = false
            headsetOutputSampleRate = 0
            isAudioPlayingOnHeadset = false
        }

        if let headsetIn = audio.findInputDevice(matchingName: targetDisplayName, bluetoothAddress: targetAddress) {
            isHeadsetDefaultInput = (defaultIn == headsetIn.id)
        } else {
            isHeadsetDefaultInput = false
        }
    }

    private func periodicTick() {
        refreshAll()
        evaluateIdleAutoRelease()
    }

    // MARK: - Primary Actions
    func toggleConnection() {
        guard transition == .idle else { return }
        if isConnected {
            disconnect(forRemoteTarget: nil)
        } else {
            connect()
        }
    }

    func connect() {
        guard transition == .idle else { return }
        transition = .connecting
        clearStatus()
        onStatusBarNeedsUpdate?()

        let address = targetAddress
        bluetooth.connect(address: address) { [weak self] result in
            guard let self else { return }
            self.transition = .idle
            switch result {
            case .success:
                self.lastHandoffTarget = nil
                self.refreshAll()
                self.showStatus("Conectado a este Mac.", isError: false)
                self.routeAudioToHeadsetWithRetry(attempt: 0)
            case .failure(let error):
                self.refreshAll()
                self.showStatus(error.localizedDescription, isError: true)
            }
            self.onStatusBarNeedsUpdate?()
        }
    }

    func disconnect(forRemoteTarget target: RemoteDeviceKind?) {
        guard transition == .idle else { return }
        transition = .disconnecting
        clearStatus()
        bleManager.disconnect()
        onStatusBarNeedsUpdate?()

        let address = targetAddress
        bluetooth.disconnect(address: address) { [weak self] result in
            guard let self else { return }
            self.transition = .idle
            switch result {
            case .success:
                self.restoreFallbackOutput()
                self.lastHandoffTarget = target
                self.refreshAll()
                if let target {
                    self.showStatus(target.shortHint, isError: false)
                    self.runOptionalHandoffCommand(for: target)
                } else {
                    self.showStatus("Vaga Multipoint liberada para outro dispositivo.", isError: false)
                }
            case .failure(let error):
                self.refreshAll()
                self.showStatus(error.localizedDescription, isError: true)
            }
            self.onStatusBarNeedsUpdate?()
        }
    }

    func switchAudioOutputToHeadset() {
        if let headsetOut = audio.findOutputDevice(matchingName: targetDisplayName, bluetoothAddress: targetAddress) {
            audio.setDefaultOutput(deviceID: headsetOut.id)
            refreshAudioState()
            showStatus("Saída definida para \(headsetOut.name).", isError: false)
        }
    }

    // MARK: - Universal Baseus BLE DSP Controls
    func setANCMode(_ mode: BaseusANCMode) {
        guard ensureBLEConnected() else { return }
        bleManager.setANCMode(mode)
        showStatus("Cancelamento de Ruído: \(mode.displayName).", isError: false)
    }

    func setSpatialMode(_ mode: SpatialAudioMode) {
        guard ensureBLEConnected() else { return }
        bleManager.setSpatialMode(mode)
        showStatus("Áudio Espacial (BISA): \(mode.displayName).", isError: false)
    }

    func setEQPreset(_ preset: BowieEQPreset) {
        guard ensureBLEConnected() else { return }
        bleManager.setEQPreset(preset)
        showStatus("Equalizador: \(preset.displayName).", isError: false)
    }

    func setLowLatency(_ enabled: Bool) {
        guard ensureBLEConnected() else { return }
        bleManager.setLowLatency(enabled)
        showStatus("Modo Baixa Latência: \(enabled ? "Ligado (~60ms)" : "Desligado").", isError: false)
    }

    func setBassBoost(_ enabled: Bool) {
        guard ensureBLEConnected() else { return }
        bleManager.setBassBoost(enabled)
        showStatus("Bass Boost: \(enabled ? "Ligado" : "Desligado").", isError: false)
    }

    func setWindNoise(_ enabled: Bool) {
        guard ensureBLEConnected() else { return }
        bleManager.setWindNoise(enabled)
        showStatus("Redução de Vento: \(enabled ? "Ligada" : "Desligada").", isError: false)
    }

    func setInEar(_ enabled: Bool) {
        guard ensureBLEConnected() else { return }
        bleManager.setInEar(enabled)
        showStatus("Detecção no Ouvido: \(enabled ? "Ligada" : "Desligada").", isError: false)
    }

    func setMultipoint(_ enabled: Bool) {
        guard ensureBLEConnected() else { return }
        bleManager.setMultipoint(enabled)
        showStatus("Multipoint no fone: \(enabled ? "Ligado" : "Desligado").", isError: false)
    }

    func reconnectBLE() {
        bleManager.disconnect()
        let addr = targetAddress
        let name = targetDisplayName
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.bleManager.connectIfPossible(forAddress: addr, deviceName: name)
        }
    }

    private func ensureBLEConnected() -> Bool {
        if bleState.isConnected { return true }
        bleManager.connectIfPossible(forAddress: targetAddress, deviceName: targetDisplayName)
        showStatus("Conectando ao controle BLE do fone...", isError: false)
        return false
    }

    func enforceA2DPQualityIfNeeded() {
        guard isConnected, keepA2DPQuality else { return }
        guard isHeadsetDefaultInput else { return }

        if let preferred = inputDevices.first(where: { $0.uid == preferredMicUID && !$0.isBluetooth })
            ?? audio.findBuiltInInput() {
            audio.setDefaultInput(deviceID: preferred.id)
            refreshAudioState()
        }
    }

    func setHandoffCommand(_ command: String, for target: RemoteDeviceKind) {
        var copy = handoffCommands
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            copy.removeValue(forKey: target.rawValue)
        } else {
            copy[target.rawValue] = trimmed
        }
        handoffCommands = copy
    }

    func handoffCommand(for target: RemoteDeviceKind) -> String {
        handoffCommands[target.rawValue] ?? ""
    }

    // MARK: - Helpers
    private func routeAudioToHeadsetWithRetry(attempt: Int) {
        if let headsetOut = audio.findOutputDevice(matchingName: targetDisplayName, bluetoothAddress: targetAddress) {
            audio.setDefaultOutput(deviceID: headsetOut.id)
            if keepA2DPQuality {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    self?.refreshAudioState()
                    self?.enforceA2DPQualityIfNeeded()
                }
            }
            refreshAudioState()
            return
        }

        if attempt < 10 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.routeAudioToHeadsetWithRetry(attempt: attempt + 1)
            }
        }
    }

    private func restoreFallbackOutput() {
        if let chosen = outputDevices.first(where: { $0.uid == fallbackOutputUID && !$0.isBluetooth }) {
            audio.setDefaultOutput(deviceID: chosen.id)
        } else if let builtIn = audio.findBuiltInOutput() {
            audio.setDefaultOutput(deviceID: builtIn.id)
        }
    }

    private func handleSleepOrLock(reason: String) {
        guard releaseOnLockOrSleep, isConnected else { return }
        bleManager.disconnect()
        bluetooth.disconnectSynchronouslyIfNeeded(address: targetAddress)
        restoreFallbackOutput()
        refreshAll()
        showStatus("Liberado automaticamente (\(reason)).", isError: false)
    }

    private func resetIdleTimerState() {
        idleStartDate = nil
        idleSecondsRemaining = nil
    }

    private func evaluateIdleAutoRelease() {
        guard isConnected, transition == .idle, idleReleaseOption != .off else {
            idleStartDate = nil
            idleSecondsRemaining = nil
            return
        }

        if isAudioPlayingOnHeadset {
            idleStartDate = nil
            idleSecondsRemaining = nil
            return
        }

        let now = Date()
        if idleStartDate == nil {
            idleStartDate = now
        }

        let limitSeconds = idleReleaseOption.rawValue * 60
        let elapsed = Int(now.timeIntervalSince(idleStartDate!))
        let remaining = max(0, limitSeconds - elapsed)
        idleSecondsRemaining = remaining

        if remaining == 0 {
            idleStartDate = nil
            idleSecondsRemaining = nil
            disconnect(forRemoteTarget: nil)
            showStatus("Liberado por inatividade (\(idleReleaseOption.rawValue) min sem áudio).", isError: false)
        }
    }

    private func runOptionalHandoffCommand(for target: RemoteDeviceKind) {
        let cmd = handoffCommand(for: target)
        guard !cmd.isEmpty else { return }

        // If it looks like an HTTP(S) URL, perform a lightweight background POST/GET
        if cmd.lowercased().hasPrefix("http://") || cmd.lowercased().hasPrefix("https://"),
           let url = URL(string: cmd) {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 5
            URLSession.shared.dataTask(with: req).resume()
            return
        }

        // Otherwise execute user-configured shell command in background
        DispatchQueue.global(qos: .utility).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
            proc.arguments = ["-lc", cmd]
            try? proc.run()
        }
    }

    func showStatus(_ message: String, isError: Bool) {
        statusClearWorkItem?.cancel()
        statusMessage = message
        isErrorMessage = isError

        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.statusMessage = nil
            }
        }
        statusClearWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 7.0, execute: item)
    }

    private func clearStatus() {
        statusClearWorkItem?.cancel()
        statusMessage = nil
    }
}
