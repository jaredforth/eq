import SwiftUI
import CoreAudio

func prop<T>(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector, _ v: T) -> T {
    var a = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var v = v, size = UInt32(MemoryLayout<T>.size)
    AudioObjectGetPropertyData(obj, &a, 0, nil, &size, &v)
    return v
}

struct Failure: Error { var what: String; var code: OSStatus }

/// Global tap (all processes, original audio muted) -> aggregate device with the default output -> EQ in the IOProc.
final class Tap {
    private var tap = AudioObjectID(kAudioObjectUnknown), agg = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?

    func start(_ eq: Equalizer) throws {
        func ok(_ s: OSStatus, _ what: String) throws { if s != 0 { throw Failure(what: what, code: s) } }
        let out = prop(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0))
        let uid = prop(out, kAudioDevicePropertyDeviceUID, nil as Unmanaged<CFString>?).map { $0.takeRetainedValue() as String } ?? ""
        eq.setRate(prop(out, kAudioDevicePropertyNominalSampleRate, 48000.0))
        let d = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        d.muteBehavior = .muted; d.isPrivate = true
        try ok(AudioHardwareCreateProcessTap(d, &tap), "create tap")
        let dict: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Eq", kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: uid, kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: uid]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        try ok(AudioHardwareCreateAggregateDevice(dict as CFDictionary, &agg), "create aggregate device")
        try ok(AudioDeviceCreateIOProcIDWithBlock(&proc, agg, nil) { _, inData, _, outData, _ in
            let ins = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inData))
            let outs = UnsafeMutableAudioBufferListPointer(outData)
            guard let i = ins.first, let o = outs.first, let src = i.mData, let dst = o.mData else { return }
            let ic = Int(i.mNumberChannels), oc = Int(o.mNumberChannels)
            let n = min(Int(i.mDataByteSize) / (4 * ic), Int(o.mDataByteSize) / (4 * oc))
            eq.process(src.assumingMemoryBound(to: Float.self), ic, dst.assumingMemoryBound(to: Float.self), oc, n)
        }, "create IO proc")
        try ok(AudioDeviceStart(agg, proc), "start")
    }

    func stop() {
        if let p = proc { AudioDeviceStop(agg, p); AudioDeviceDestroyIOProcID(agg, p); proc = nil }
        if agg != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(agg); agg = AudioObjectID(kAudioObjectUnknown) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap); tap = AudioObjectID(kAudioObjectUnknown) }
    }
}

final class Model: ObservableObject {
    @Published var gains: [Double] { didSet { gains.enumerated().forEach { eq.setGain($0, db: $1) }; UserDefaults.standard.set(gains, forKey: "gains") } }
    @Published var bypass = false { didSet { eq.bypass = bypass } }
    @Published var error: String? = nil
    private let eq = Equalizer(), tap = Tap()

    init() {
        gains = (UserDefaults.standard.array(forKey: "gains") as? [Double]).flatMap { $0.count == 5 ? $0 : nil } ?? Array(repeating: 0, count: 5)
        gains.enumerated().forEach { eq.setGain($0, db: $1) }
    }

    func start() {
        tap.stop(); eq.heard = false
        do { try tap.start(eq); error = nil }
        catch let e as Failure { tap.stop(); error = "Could not \(e.what) (\(e.code)). Allow audio capture for EQ in System Settings > Privacy & Security." }
        catch {}
    }

    /// Follow the default output device (headphones plugged in, AirPods connected, ...).
    func watchOutputDevice() {
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, .main) { [weak self] _, _ in self?.start() }
    }

    /// A tap started before the user answered the permission prompt stays silent; restart it once they come back to the window.
    func restartIfSilent() { if !eq.heard { start() } }

    func stop() { tap.stop() }
}

let presets: [(name: String, gains: [Double])] = [
    ("Flat", [0, 0, 0, 0, 0]), ("Bass Boost", [8, 4, 0, 0, 0]), ("Treble Boost", [0, 0, 0, 4, 8]),
    ("Vocals", [-2, 0, 4, 3, 0]), ("Loudness", [6, 2, 0, 2, 5]), ("Less Harsh", [0, 0, 0, -5, -3]),
]
let bandNames = ["Bass", "Low Mid", "Mid", "Upper Mid", "Treble"]

struct EqView: View {
    @ObservedObject var model: Model

    var body: some View {
        let current = presets.first { $0.gains == model.gains }?.name ?? "Custom"
        VStack(spacing: 22) {
            HStack {
                Toggle("Equalizer", isOn: Binding(get: { !model.bypass }, set: { model.bypass = !$0 })).toggleStyle(.switch)
                Spacer()
                Picker("Preset", selection: Binding(get: { current }, set: { n in presets.first { $0.name == n }.map { model.gains = $0.gains } })) {
                    if current == "Custom" { Text("Custom").tag("Custom") }
                    ForEach(presets, id: \.name) { Text($0.name).tag($0.name) }
                }.frame(width: 190)
            }
            HStack(spacing: 28) {
                ForEach(0..<5, id: \.self) { i in
                    VStack(spacing: 10) {
                        Text(String(format: "%+.0f dB", model.gains[i])).font(.system(size: 13, weight: .medium).monospacedDigit()).foregroundColor(.secondary)
                        // Slider rotated to vertical; the outer frame gives the rotated shape its real layout size.
                        Slider(value: $model.gains[i], in: -12...12).frame(width: 200).rotationEffect(.degrees(-90)).frame(width: 30, height: 200)
                        VStack(spacing: 2) {
                            Text(bandNames[i]).font(.system(size: 14, weight: .semibold))
                            Text(bandFreqs[i] >= 1000 ? "\(Int(bandFreqs[i] / 1000)) kHz" : "\(Int(bandFreqs[i])) Hz").font(.system(size: 11)).foregroundColor(.secondary)
                        }
                    }.frame(width: 64)
                }
            }
            .opacity(model.bypass ? 0.4 : 1)
            Text(model.bypass ? "Equalizer is off. You are hearing your audio unchanged." : "Applies to all sound on this Mac while EQ is open.")
                .font(.footnote).foregroundColor(.secondary)
            if model.error != nil {
                VStack(spacing: 8) {
                    Text("EQ needs permission to hear your system audio to adjust it.").font(.footnote).foregroundColor(.orange)
                    Button("Open System Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!) }
                    Button("Try Again") { model.start() }.buttonStyle(.link)
                }
            }
        }
        .padding(32)
        .frame(width: 440)
    }
}

@main
struct EqApp: App {
    // ObservableObject, not @State: the @State macro needs Xcode's plugin, absent with Command Line Tools only.
    @StateObject private var model = Model()

    var body: some Scene {
        WindowGroup("EQ") {
            EqView(model: model)
                .onAppear {
                    model.start(); model.watchOutputDevice()
                    // The permission prompt gives no callback and does not always change the active app, so retry a few times.
                    for t in [1.5, 4, 8, 15] { DispatchQueue.main.asyncAfter(deadline: .now() + t) { model.restartIfSilent() } }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.restartIfSilent() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in model.stop() }
        }
    }
}
