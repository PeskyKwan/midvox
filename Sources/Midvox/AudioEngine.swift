// AudioEngine.swift — System-audio tap (capture) + DSP + playback
//
// TWO-PATH design (the fix). A combined capture+playback aggregate starves the
// tap, so capture and playback are separated and bridged by a ring buffer:
//
//   CAPTURE  : CATapDescription (global, exclude self, mutedWhenTapped)
//              -> AudioHardwareCreateProcessTap
//              -> aggregate device containing the TAP AND NOTHING ELSE
//              -> IO proc writes tapped audio into a lock-free ring buffer
//
//   PLAYBACK : AVAudioEngine + AVAudioSourceNode
//              -> render pulls from the ring buffer, runs the DSP,
//                 plays to the default output device (speakers / Focusrite)
//
// Our own process is excluded from the tap, so our playback is neither muted
// nor re-captured. Permission: NSAudioCaptureUsageDescription. macOS 14.4+.

import Foundation
import CoreAudio
import AudioToolbox
import AVFoundation

// MARK: - Lock-free SPSC ring buffer (interleaved stereo floats)

final class AudioRingBuffer {
    private let storage: UnsafeMutablePointer<Float>
    private let capacity: Int          // floats, power of two
    private let mask: Int
    private var writeIndex = 0          // producer-owned (capture thread)
    private var readIndex  = 0          // consumer-owned (render thread)

    private let primeFloats: Int
    private var primed = false

    private(set) var underflows = 0

    init(capacityFrames: Int, primeFrames: Int) {
        var cap = 1
        let needed = capacityFrames * 2
        while cap < needed { cap <<= 1 }
        capacity = cap
        mask = cap - 1
        storage = UnsafeMutablePointer<Float>.allocate(capacity: cap)
        storage.initialize(repeating: 0, count: cap)
        primeFloats = primeFrames * 2
    }

    deinit { storage.deallocate() }

    var fillFloats: Int { writeIndex - readIndex }

    /// Producer: write `count` interleaved floats. Drops on overflow.
    func write(_ src: UnsafePointer<Float>, count: Int) {
        let free = capacity - (writeIndex - readIndex)
        let n = min(count, free)
        var w = writeIndex
        for i in 0 ..< n {
            storage[w & mask] = src[i]
            w += 1
        }
        writeIndex = w
    }

    /// Consumer: read `count` interleaved floats; pads with silence on underflow.
    func read(_ dst: UnsafeMutablePointer<Float>, count: Int) {
        // Fully drained (e.g. playback paused, then resumed): drop back to
        // unprimed so the cushion is rebuilt instead of crackling on resume.
        if primed && (writeIndex - readIndex) == 0 {
            primed = false
        }

        // Wait until we have a cushion before starting, to avoid constant underflow.
        if !primed {
            if (writeIndex - readIndex) >= primeFloats {
                primed = true
            } else {
                for i in 0 ..< count { dst[i] = 0 }
                return
            }
        }

        let avail = writeIndex - readIndex
        let n = min(count, avail)
        var r = readIndex
        for i in 0 ..< n {
            dst[i] = storage[r & mask]
            r += 1
        }
        if n < count {
            for i in n ..< count { dst[i] = 0 }
            underflows += 1
        }
        readIndex = r
    }
}

// MARK: - AudioEngine

final class AudioEngine: NSObject {

    var onMeterUpdate: ((Float) -> Void)?
    var onLatencyMeasured: ((Double) -> Void)?
    /// Called (on main) if the engine stops and can't recover, e.g. after an
    /// output-device change where the restart failed. UI should reset to "off".
    var onUnexpectedStop: ((Error) -> Void)?
    private(set) var latencyMS: Double = 0
    private(set) var isRunning = false

    private static let captureBufferFrames: UInt32 = 256

    private let dsp = DSPEngine()
    private var currentPreset: Preset = .medium

    // Capture side
    private var tapID:        AudioObjectID = .unknown
    private var captureAggID:  AudioObjectID = .unknown
    private var captureProcID: AudioDeviceIOProcID?
    private var captureScratch: UnsafeMutablePointer<Float>?

    // Playback side
    private var avEngine:   AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var renderScratch: UnsafeMutablePointer<Float>?

    // Bridge
    private var ring: AudioRingBuffer?

    private static let maxFrames = 8192
    private var meterTimer: Timer?
    private var configObserver: NSObjectProtocol?

    // MARK: Public

    func setPreset(_ preset: Preset) {
        currentPreset = preset
        dsp.apply(preset: preset)
    }

    func start() throws {
        guard !isRunning else { return }
        guard #available(macOS 14.4, *) else { throw AudioEngineError.osVersionTooOld }

        dsp.apply(preset: currentPreset)

        // 1. Tap: global, exclude self, mute the originals (we replace them).
        let selfObject = Self.processObject(forPID: getpid())
        let exclude: [AudioObjectID] = selfObject == .unknown ? [] : [selfObject]
        let tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: exclude)
        tapDesc.name         = "Midvox Tap"
        tapDesc.isPrivate    = true
        tapDesc.muteBehavior = CATapMuteBehavior.mutedWhenTapped

        var tap: AudioObjectID = .unknown
        try check(AudioHardwareCreateProcessTap(tapDesc, &tap), AudioEngineError.tapCreateFailed)
        tapID = tap

        // 2. Capture aggregate: THE TAP AND NOTHING ELSE.
        let captureDesc: [String: Any] = [
            kAudioAggregateDeviceNameKey:      "Midvox Capture",
            kAudioAggregateDeviceUIDKey:       UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: tapDesc.uuid.uuidString
                ]
            ]
        ]
        var agg: AudioObjectID = .unknown
        try check(AudioHardwareCreateAggregateDevice(captureDesc as CFDictionary, &agg),
                  AudioEngineError.aggregateCreateFailed)
        captureAggID = agg

        Self.setBufferFrameSize(agg, Self.captureBufferFrames)

        // Sample rate the tap/aggregate actually runs at.
        var sampleRate = Self.float64Property(agg, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal)
        if sampleRate <= 0 { sampleRate = 48000 }

        // 3. Bridge: ring buffer (~1 s capacity, ~40 ms prime cushion).
        let ringBuffer = AudioRingBuffer(capacityFrames: Int(sampleRate),
                                         primeFrames: Int(sampleRate * 0.04))
        ring = ringBuffer

        let capScratch = UnsafeMutablePointer<Float>.allocate(capacity: Self.maxFrames * 2)
        capScratch.initialize(repeating: 0, count: Self.maxFrames * 2)
        captureScratch = capScratch

        // 4. Capture IO proc: tapped audio -> ring buffer.
        let captureBlock: AudioDeviceIOBlock = { _, inInputData, _, _, _ in
            Self.capture(input: inInputData, scratch: capScratch,
                         maxFrames: Self.maxFrames, ring: ringBuffer)
        }
        var cProc: AudioDeviceIOProcID?
        try check(AudioDeviceCreateIOProcIDWithBlock(&cProc, agg, nil, captureBlock),
                  AudioEngineError.ioProcCreateFailed)
        captureProcID = cProc

        // 5. Playback: AVAudioEngine source node -> default output.
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            stop(); throw AudioEngineError.startFailed
        }

        let renScratch = UnsafeMutablePointer<Float>.allocate(capacity: Self.maxFrames * 2)
        renScratch.initialize(repeating: 0, count: Self.maxFrames * 2)
        renderScratch = renScratch

        let dsp = self.dsp
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let n = Int(frameCount)
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard n > 0, n <= Self.maxFrames, abl.count >= 2,
                  let l = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                for b in abl { if let p = b.mData { memset(p, 0, Int(b.mDataByteSize)) } }
                return noErr
            }
            ringBuffer.read(renScratch, count: n * 2)   // interleaved, silence-padded
            dsp.process(audioBuffer: renScratch, frameCount: n)
            for i in 0 ..< n {
                l[i] = renScratch[i * 2]
                r[i] = renScratch[i * 2 + 1]
            }
            return noErr
        }
        sourceNode = node

        let engine = AVAudioEngine()
        avEngine = engine
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)

        // 6. Start both ends.
        try check(AudioDeviceStart(agg, cProc), AudioEngineError.startFailed)
        engine.prepare()
        do { try engine.start() }
        catch { stop(); throw AudioEngineError.startFailed }

        isRunning = true

        // Output device changed (headphones plugged in, AirPods, etc.): the
        // playback engine's config is torn down by the system — restart both
        // ends so audio keeps flowing instead of going silent.
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.handleConfigurationChange()
        }

        latencyMS = sampleRate > 0 ? (Double(Int(sampleRate * 0.04)) / sampleRate * 1000.0 + 10.0) : 50
        onLatencyMeasured?(latencyMS)

        // .common mode: the meter lives in the status-bar menu, which is only
        // visible during menu tracking — default-mode timers don't fire then.
        let timer = Timer(timeInterval: 1.0 / 12, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.onMeterUpdate?(self.dsp.grDB)
        }
        RunLoop.main.add(timer, forMode: .common)
        meterTimer = timer
    }

    private func handleConfigurationChange() {
        guard isRunning else { return }
        stop()
        do { try start() }
        catch { onUnexpectedStop?(error) }
    }

    func stop() {
        if let observer = configObserver {
            NotificationCenter.default.removeObserver(observer)
            configObserver = nil
        }

        meterTimer?.invalidate()
        meterTimer = nil

        avEngine?.stop()
        if let node = sourceNode { avEngine?.detach(node) }
        sourceNode = nil
        avEngine = nil

        if captureAggID != .unknown, let proc = captureProcID {
            AudioDeviceStop(captureAggID, proc)
            AudioDeviceDestroyIOProcID(captureAggID, proc)
        }
        captureProcID = nil

        if captureAggID != .unknown {
            AudioHardwareDestroyAggregateDevice(captureAggID)
            captureAggID = .unknown
        }
        if tapID != .unknown {
            if #available(macOS 14.2, *) { AudioHardwareDestroyProcessTap(tapID) }
            tapID = .unknown
        }

        captureScratch?.deallocate(); captureScratch = nil
        renderScratch?.deallocate();  renderScratch = nil
        ring = nil
        isRunning = false
    }

    // MARK: Capture (audio thread)

    private static func capture(input: UnsafePointer<AudioBufferList>,
                                scratch: UnsafeMutablePointer<Float>,
                                maxFrames: Int,
                                ring: AudioRingBuffer) {
        let inList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let inCh = stereoChannels(inList) else { return }

        let frames = min(inCh.frames, maxFrames)
        guard frames > 0 else { return }

        for i in 0 ..< frames {
            scratch[i * 2]     = inCh.l[i * inCh.stride]
            scratch[i * 2 + 1] = inCh.r[i * inCh.stride]
        }
        ring.write(scratch, count: frames * 2)
    }

    private static func stereoChannels(_ list: UnsafeMutableAudioBufferListPointer)
        -> (l: UnsafeMutablePointer<Float>, r: UnsafeMutablePointer<Float>, frames: Int, stride: Int)? {
        guard list.count >= 1 else { return nil }
        let first = list[0]
        if first.mNumberChannels >= 2, let base = first.mData?.assumingMemoryBound(to: Float.self) {
            let ch = Int(first.mNumberChannels)
            return (base, base + 1, Int(first.mDataByteSize) / (MemoryLayout<Float>.size * ch), ch)
        }
        if list.count >= 2, first.mNumberChannels == 1,
           let l = list[0].mData?.assumingMemoryBound(to: Float.self),
           let r = list[1].mData?.assumingMemoryBound(to: Float.self) {
            return (l, r, Int(first.mDataByteSize) / MemoryLayout<Float>.size, 1)
        }
        if first.mNumberChannels == 1, let l = first.mData?.assumingMemoryBound(to: Float.self) {
            return (l, l, Int(first.mDataByteSize) / MemoryLayout<Float>.size, 1)
        }
        return nil
    }

    // MARK: Core Audio helpers

    private static func processObject(forPID pid: pid_t) -> AudioObjectID {
        var pidValue = pid
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var objectID: AudioObjectID = .unknown
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address,
            UInt32(MemoryLayout<pid_t>.size), &pidValue, &size, &objectID)
        return status == noErr ? objectID : .unknown
    }

    private static func setBufferFrameSize(_ device: AudioObjectID, _ frames: UInt32) {
        var value = frames
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyBufferFrameSize,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    private static func float64Property(_ device: AudioObjectID,
                                        _ selector: AudioObjectPropertySelector,
                                        _ scope: AudioObjectPropertyScope) -> Float64 {
        var value: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope,
                                                 mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
        return value
    }

    private func check(_ status: OSStatus, _ error: AudioEngineError) throws {
        if status != noErr { stop(); throw error }
    }
}

private extension AudioObjectID {
    static let unknown = AudioObjectID(kAudioObjectUnknown)
}

enum AudioEngineError: LocalizedError {
    case osVersionTooOld
    case permissionDenied
    case tapCreateFailed
    case noOutputDevice
    case aggregateCreateFailed
    case ioProcCreateFailed
    case startFailed

    var errorDescription: String? {
        switch self {
        case .osVersionTooOld:
            return "Midvox requires macOS 14.4 or later."
        case .permissionDenied:
            return "Audio recording permission is required.\n\nOpen System Settings > Privacy & Security > "
                 + "Audio and enable Midvox, then try again."
        case .tapCreateFailed:
            return "Couldn't start the system-audio tap. If this is the first run, grant the audio "
                 + "permission when prompted and try again."
        case .noOutputDevice:
            return "No audio output device was found."
        case .aggregateCreateFailed:
            return "Couldn't set up the internal audio device."
        case .ioProcCreateFailed:
            return "Couldn't start audio processing."
        case .startFailed:
            return "Couldn't start the audio stream."
        }
    }
}
