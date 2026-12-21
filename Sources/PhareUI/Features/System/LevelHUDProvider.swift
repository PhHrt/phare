import AppKit
import AudioToolbox
import CoreAudio
import PhareCore

/// Volume de la sortie audio : quand il change (touches, Centre de contrôle,
/// une app), l'île l'affiche sous l'encoche. L'affichage de macOS reste là : Phare ne peut pas le masquer.
@MainActor
final class LevelHUDProvider {
    private weak var model: IslandModel?
    private let system = AudioObjectID(kAudioObjectSystemObject)
    private var outputDevice: AudioDeviceID = 0
    private var volumeWatcher = LevelWatcher()
    private var listenerBlock: AudioObjectPropertyListenerBlock?

    init(model: IslandModel) {
        self.model = model
    }

    func start() {
        var addr = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(system, &addr, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.followDefaultOutput() }
        }
        followDefaultOutput()
    }

    // MARK: Volume

    /// Nouvelle sortie par défaut : on écoute son volume et son « muet », sans rien afficher pour le changement de sortie.
    private func followDefaultOutput() {
        var addr = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &id) == noErr, id != 0, id != outputDevice else {
            return
        }
        removeVolumeListeners()
        outputDevice = id
        volumeWatcher.reset()
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.checkVolume() }
        }
        listenerBlock = block
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var a = Self.address(selector, scope: kAudioDevicePropertyScopeOutput)
            if AudioObjectHasProperty(id, &a) { AudioObjectAddPropertyListenerBlock(id, &a, .main, block) }
        }
        if let v = readVolume() { _ = volumeWatcher.update(level: v.level, muted: v.muted) }
    }

    private func removeVolumeListeners() {
        guard outputDevice != 0, let block = listenerBlock else { return }
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var a = Self.address(selector, scope: kAudioDevicePropertyScopeOutput)
            AudioObjectRemovePropertyListenerBlock(outputDevice, &a, .main, block)
        }
        listenerBlock = nil
    }

    private func checkVolume() {
        guard let v = readVolume(), volumeWatcher.update(level: v.level, muted: v.muted), Prefs.levelHUD else { return }
        model?.showLevel(LevelHUD(kind: .volume, level: v.level, muted: v.muted))
    }

    private func readVolume() -> (level: Double, muted: Bool)? {
        guard outputDevice != 0 else { return nil }
        var addr = Self.address(
            kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        // Sortie sans volume réglable (HDMI, certains DAC) : rien à afficher.
        guard AudioObjectHasProperty(outputDevice, &addr),
            AudioObjectGetPropertyData(outputDevice, &addr, 0, nil, &size, &volume) == noErr
        else { return nil }
        var muteAddr = Self.address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
        var mute: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        let muted =
            AudioObjectHasProperty(outputDevice, &muteAddr)
            && AudioObjectGetPropertyData(outputDevice, &muteAddr, 0, nil, &muteSize, &mute) == noErr && mute != 0
        return (Double(volume), muted)
    }

    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
