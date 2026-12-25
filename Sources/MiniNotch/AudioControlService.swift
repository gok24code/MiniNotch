import CoreAudio
import Foundation
import Observation

/// Event-driven CoreAudio helper for toggling microphone/output mute,
/// adjusting output volume, and switching the default audio output device.
@MainActor
@Observable
final class AudioControlService {
    struct OutputDevice: Identifiable, Equatable {
        let id: AudioObjectID
        let name: String
        let transportType: UInt32

        var symbolName: String {
            switch transportType {
            case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
                "headphones"
            case kAudioDeviceTransportTypeBuiltIn:
                "laptopcomputer"
            case kAudioDeviceTransportTypeUSB:
                "cable.connector"
            case kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeHDMI:
                "display"
            case kAudioDeviceTransportTypeAirPlay:
                "airplayaudio"
            default:
                "hifispeaker"
            }
        }
    }

    private(set) var isMicMuted = false
    private(set) var canMuteMic = false
    private(set) var inputDeviceName = "Microphone"
    private(set) var outputDevices: [OutputDevice] = []
    private(set) var defaultOutputID: AudioObjectID = kAudioObjectUnknown
    private(set) var outputVolume: Float32 = 0.5
    private(set) var isOutputMuted = false
    private(set) var canControlOutputVolume = false

    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private var defaultInputID: AudioObjectID = kAudioObjectUnknown
    @ObservationIgnored private var inputMuteListener: (AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)?
    @ObservationIgnored private var outputListeners: [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    @ObservationIgnored private var savedInputVolumeBeforeMute: Float32 = 1.0
    @ObservationIgnored private var savedOutputVolumeBeforeMute: Float32 = 0.5

    init() {
        observeSystemAudio()
        refreshAll()
    }

    func toggleMicMute() {
        guard defaultInputID != kAudioObjectUnknown else { return }

        if let element = settableElement(
            for: defaultInputID,
            selector: kAudioDevicePropertyMute,
            scope: kAudioObjectPropertyScopeInput
        ) {
            var muted: UInt32 = isMicMuted ? 0 : 1
            var address = Self.address(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeInput, element: element)
            let size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectSetPropertyData(defaultInputID, &address, 0, nil, size, &muted) == noErr {
                refreshMicState()
                return
            }
        }

        // Fallback for virtual/USB mics without a hardware mute property.
        if let element = settableElement(
            for: defaultInputID,
            selector: kAudioDevicePropertyVolumeScalar,
            scope: kAudioObjectPropertyScopeInput
        ) {
            var address = Self.address(kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeInput, element: element)
            let size = UInt32(MemoryLayout<Float32>.size)
            if isMicMuted {
                var target = max(savedInputVolumeBeforeMute, 0.5)
                AudioObjectSetPropertyData(defaultInputID, &address, 0, nil, size, &target)
            } else {
                let current = readFloatProperty(device: defaultInputID, selector: kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeInput, element: element) ?? 1.0
                if current > 0.01 { savedInputVolumeBeforeMute = current }
                var zero: Float32 = 0
                AudioObjectSetPropertyData(defaultInputID, &address, 0, nil, size, &zero)
            }
            refreshMicState()
        }
    }

    func setDefaultOutput(_ deviceID: AudioObjectID) {
        guard deviceID != kAudioObjectUnknown, deviceID != defaultOutputID else { return }
        var target = deviceID
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        if AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &target) == noErr {
            refreshOutputDevices()
        }
    }

    func setOutputVolume(_ value: Float32) {
        guard defaultOutputID != kAudioObjectUnknown else { return }
        var clamped = min(max(value, 0), 1)
        let elements = settableVolumeElements(for: defaultOutputID, scope: kAudioObjectPropertyScopeOutput)
        guard !elements.isEmpty else { return }

        let size = UInt32(MemoryLayout<Float32>.size)
        for element in elements {
            var address = Self.address(kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeOutput, element: element)
            AudioObjectSetPropertyData(defaultOutputID, &address, 0, nil, size, &clamped)
        }
        if clamped > 0.01, isOutputMuted {
            setOutputMuted(false)
        }
        refreshOutputVolumeState()
    }

    func toggleOutputMute() {
        guard defaultOutputID != kAudioObjectUnknown else { return }
        if !setOutputMuted(!isOutputMuted) {
            if isOutputMuted {
                setOutputVolume(max(savedOutputVolumeBeforeMute, 0.35))
            } else {
                if outputVolume > 0.01 { savedOutputVolumeBeforeMute = outputVolume }
                setOutputVolume(0)
            }
        }
        refreshOutputVolumeState()
    }

    @discardableResult
    private func setOutputMuted(_ muted: Bool) -> Bool {
        guard let element = settableElement(
            for: defaultOutputID,
            selector: kAudioDevicePropertyMute,
            scope: kAudioObjectPropertyScopeOutput
        ) else {
            return false
        }
        var flag: UInt32 = muted ? 1 : 0
        var address = Self.address(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, element: element)
        let size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectSetPropertyData(defaultOutputID, &address, 0, nil, size, &flag) == noErr
    }

    // MARK: - Listeners

    private func observeSystemAudio() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        let selectors: [AudioObjectPropertySelector] = [
            kAudioHardwarePropertyDevices,
            kAudioHardwarePropertyDefaultInputDevice,
            kAudioHardwarePropertyDefaultOutputDevice,
        ]
        for selector in selectors {
            var address = Self.address(selector)
            AudioObjectAddPropertyListenerBlock(system, &address, .main) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.refreshAll()
                }
            }
        }
    }

    private func refreshAll() {
        refreshInputDevice()
        refreshOutputDevices()
        onChange?()
    }

    private func refreshInputDevice() {
        let newInput = Self.readDefaultDevice(selector: kAudioHardwarePropertyDefaultInputDevice)
        if newInput != defaultInputID {
            removeInputListener()
            defaultInputID = newInput
            attachInputListener(to: newInput)
        }
        inputDeviceName = newInput == kAudioObjectUnknown ? "No Microphone" : (Self.deviceName(newInput) ?? "Microphone")
        refreshMicState()
    }

    private func refreshMicState() {
        guard defaultInputID != kAudioObjectUnknown else {
            canMuteMic = false
            isMicMuted = false
            return
        }

        if let element = settableElement(for: defaultInputID, selector: kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeInput) {
            canMuteMic = true
            isMicMuted = readBoolProperty(device: defaultInputID, selector: kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeInput, element: element)
        } else if let element = settableElement(for: defaultInputID, selector: kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeInput) {
            canMuteMic = true
            isMicMuted = (readFloatProperty(device: defaultInputID, selector: kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeInput, element: element) ?? 1.0) <= 0.001
        } else {
            canMuteMic = false
            isMicMuted = false
        }
    }

    private func refreshOutputDevices() {
        let newOutput = Self.readDefaultDevice(selector: kAudioHardwarePropertyDefaultOutputDevice)
        if newOutput != defaultOutputID {
            removeOutputListeners()
            defaultOutputID = newOutput
            attachOutputListeners(to: newOutput)
        }
        outputDevices = Self.allOutputDevices()
        refreshOutputVolumeState()
    }

    private func refreshOutputVolumeState() {
        guard defaultOutputID != kAudioObjectUnknown else {
            canControlOutputVolume = false
            outputVolume = 0
            isOutputMuted = false
            return
        }

        let elements = settableVolumeElements(for: defaultOutputID, scope: kAudioObjectPropertyScopeOutput)
        if let first = elements.first,
           let vol = readFloatProperty(device: defaultOutputID, selector: kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeOutput, element: first) {
            canControlOutputVolume = true
            outputVolume = vol
        } else {
            canControlOutputVolume = false
            outputVolume = 0.5
        }

        if let muteEl = settableElement(for: defaultOutputID, selector: kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput) {
            isOutputMuted = readBoolProperty(device: defaultOutputID, selector: kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, element: muteEl)
        } else {
            isOutputMuted = canControlOutputVolume && outputVolume <= 0.001
        }
    }

    private func attachInputListener(to device: AudioObjectID) {
        guard device != kAudioObjectUnknown else { return }
        let propertySelector: AudioObjectPropertySelector
        let element: AudioObjectPropertyElement
        if let muteEl = settableElement(for: device, selector: kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeInput) {
            propertySelector = kAudioDevicePropertyMute
            element = muteEl
        } else if let volEl = settableElement(for: device, selector: kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeInput) {
            propertySelector = kAudioDevicePropertyVolumeScalar
            element = volEl
        } else {
            return
        }

        var address = Self.address(propertySelector, scope: kAudioObjectPropertyScopeInput, element: element)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.refreshMicState()
                self?.onChange?()
            }
        }
        if AudioObjectAddPropertyListenerBlock(device, &address, .main, block) == noErr {
            inputMuteListener = (device, address, block)
        }
    }

    private func removeInputListener() {
        guard let (device, address, block) = inputMuteListener else { return }
        var mutableAddress = address
        AudioObjectRemovePropertyListenerBlock(device, &mutableAddress, .main, block)
        inputMuteListener = nil
    }

    private func attachOutputListeners(to device: AudioObjectID) {
        guard device != kAudioObjectUnknown else { return }

        var specs: [(AudioObjectPropertySelector, AudioObjectPropertyElement)] = []
        if let volEl = settableVolumeElements(for: device, scope: kAudioObjectPropertyScopeOutput).first {
            specs.append((kAudioDevicePropertyVolumeScalar, volEl))
        }
        if let muteEl = settableElement(for: device, selector: kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput) {
            specs.append((kAudioDevicePropertyMute, muteEl))
        }

        for (selector, element) in specs {
            var address = Self.address(selector, scope: kAudioObjectPropertyScopeOutput, element: element)
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.refreshOutputVolumeState()
                    self?.onChange?()
                }
            }
            if AudioObjectAddPropertyListenerBlock(device, &address, .main, block) == noErr {
                outputListeners.append((device, address, block))
            }
        }
    }

    private func removeOutputListeners() {
        for (device, address, block) in outputListeners {
            var mutableAddress = address
            AudioObjectRemovePropertyListenerBlock(device, &mutableAddress, .main, block)
        }
        outputListeners.removeAll()
    }

    // MARK: - Property helpers

    private func settableElement(
        for device: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope
    ) -> AudioObjectPropertyElement? {
        for element in [kAudioObjectPropertyElementMain, AudioObjectPropertyElement(1), AudioObjectPropertyElement(2)] {
            var address = Self.address(selector, scope: scope, element: element)
            var settable: DarwinBoolean = false
            if AudioObjectHasProperty(device, &address),
               AudioObjectIsPropertySettable(device, &address, &settable) == noErr,
               settable.boolValue {
                return element
            }
        }
        return nil
    }

    private func settableVolumeElements(
        for device: AudioObjectID,
        scope: AudioObjectPropertyScope
    ) -> [AudioObjectPropertyElement] {
        var mainAddr = Self.address(kAudioDevicePropertyVolumeScalar, scope: scope, element: kAudioObjectPropertyElementMain)
        var mainSettable: DarwinBoolean = false
        if AudioObjectHasProperty(device, &mainAddr),
           AudioObjectIsPropertySettable(device, &mainAddr, &mainSettable) == noErr,
           mainSettable.boolValue {
            return [kAudioObjectPropertyElementMain]
        }

        return [AudioObjectPropertyElement(1), AudioObjectPropertyElement(2)].filter { element in
            var addr = Self.address(kAudioDevicePropertyVolumeScalar, scope: scope, element: element)
            var settable: DarwinBoolean = false
            return AudioObjectHasProperty(device, &addr)
                && AudioObjectIsPropertySettable(device, &addr, &settable) == noErr
                && settable.boolValue
        }
    }

    private func readBoolProperty(
        device: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope,
        element: AudioObjectPropertyElement
    ) -> Bool {
        var address = Self.address(selector, scope: scope, element: element)
        var flag: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &flag) == noErr else { return false }
        return flag != 0
    }

    private func readFloatProperty(
        device: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope,
        element: AudioObjectPropertyElement
    ) -> Float32? {
        var address = Self.address(selector, scope: scope, element: element)
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    private static func readDefaultDevice(selector: AudioObjectPropertySelector) -> AudioObjectID {
        var address = address(selector)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr else {
            return kAudioObjectUnknown
        }
        return device
    }

    private static func allOutputDevices() -> [OutputDevice] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }

        return ids.compactMap { id in
            guard hasOutputStreams(id), let name = deviceName(id) else { return nil }
            return OutputDevice(id: id, name: name, transportType: transportType(id))
        }
    }

    private static func hasOutputStreams(_ device: AudioObjectID) -> Bool {
        var address = address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func deviceName(_ device: AudioObjectID) -> String? {
        var address = address(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    private static func transportType(_ device: AudioObjectID) -> UInt32 {
        var address = address(kAudioDevicePropertyTransportType)
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &transport) == noErr else { return 0 }
        return transport
    }
}
