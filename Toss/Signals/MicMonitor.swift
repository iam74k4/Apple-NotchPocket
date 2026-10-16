import CoreAudio
import Foundation
import OSLog

/// 既定の入力デバイスが、どこかのアプリに使われているかを見る。権限は要らない。
/// 会議アプリがマイクを開くと true、閉じると false。値は Halo の緑に使う。
@MainActor
final class MicMonitor {
    var onChange: ((Bool) -> Void)?
    private(set) var isLive = false
    private var device: AudioObjectID = kAudioObjectUnknown
    private var runningListener: AudioObjectPropertyListenerBlock?
    private var defaultListener: AudioObjectPropertyListenerBlock?

    private static var runningAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    private static var defaultInputAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultInputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)

    func start() {
        let defaultListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.attachToDefaultDevice() }
        }
        self.defaultListener = defaultListener
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &Self.defaultInputAddress, .main, defaultListener)
        attachToDefaultDevice()
    }

    private func attachToDefaultDevice() {
        if device != kAudioObjectUnknown, let runningListener {
            AudioObjectRemovePropertyListenerBlock(device, &Self.runningAddress, .main, runningListener)
        }
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &Self.defaultInputAddress, 0, nil, &size, &id)
        Logger(subsystem: "com.iam74k4.NotchPocket", category: "monitor").notice("mic default input status=\(status, privacy: .public) device=\(id, privacy: .public)")
        guard status == noErr, id != kAudioObjectUnknown else { device = kAudioObjectUnknown; update(false); return }
        device = id
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.refresh() }
        }
        runningListener = listener
        AudioObjectAddPropertyListenerBlock(device, &Self.runningAddress, .main, listener)
        refresh()
    }

    private func refresh() {
        guard device != kAudioObjectUnknown else { update(false); return }
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(device, &Self.runningAddress, 0, nil, &size, &running)
        update(status == noErr && running != 0)
    }

    private func update(_ live: Bool) {
        guard live != isLive else { return }
        isLive = live
        onChange?(live)
    }
}
