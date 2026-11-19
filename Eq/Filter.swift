import Foundation

let bandFreqs: [Double] = [60, 230, 910, 3600, 14000]

/// Five peaking biquads (RBJ cookbook, Q = 1) on the first two channels. Pure logic, no CoreAudio.
/// Coefficients live in raw memory so the audio thread can read them while the main thread writes.
// ponytail: unsynchronized Double writes (benign tearing at worst); fixed Q, add a Q knob if you need one.
final class Equalizer {
    var bypass = false
    /// True once any non-silent input has arrived (the app uses it to detect a tap that was started before permission was granted).
    var heard = false
    private(set) var rate = 48000.0
    private var gains = [Double](repeating: 0, count: 5)
    private let coef = UnsafeMutablePointer<Double>.allocate(capacity: 25)   // per band: b0 b1 b2 a1 a2
    private let z = UnsafeMutablePointer<Double>.allocate(capacity: 20)      // [channel][band][2]

    init() { coef.initialize(repeating: 0, count: 25); z.initialize(repeating: 0, count: 20); for b in 0..<5 { update(b) } }
    deinit { coef.deallocate(); z.deallocate() }

    func setRate(_ r: Double) { rate = r; for b in 0..<5 { update(b) } }
    func setGain(_ b: Int, db: Double) { gains[b] = db; update(b) }

    private func update(_ b: Int) {
        let a = pow(10, gains[b] / 40), w = 2 * Double.pi * bandFreqs[b] / rate
        let alpha = sin(w) / 2, c = -2 * cos(w), a0 = 1 + alpha / a
        let k = b * 5
        coef[k] = (1 + alpha * a) / a0; coef[k + 1] = c / a0; coef[k + 2] = (1 - alpha * a) / a0
        coef[k + 3] = c / a0; coef[k + 4] = (1 - alpha / a) / a0
    }

    /// Interleaved float32 in -> out (may differ in channel count); missing input channels become silence.
    func process(_ x: UnsafePointer<Float>, _ ic: Int, _ y: UnsafeMutablePointer<Float>, _ oc: Int, _ n: Int) {
        for f in 0..<n { for c in 0..<oc {
            var v = c < ic ? Double(x[f * ic + c]) : 0
            if !heard && v != 0 { heard = true }
            if !bypass && c < 2 {
                for b in 0..<5 {
                    let k = b * 5, s = (c * 5 + b) * 2
                    let o = coef[k] * v + z[s]
                    z[s] = coef[k + 1] * v - coef[k + 3] * o + z[s + 1]
                    z[s + 1] = coef[k + 2] * v - coef[k + 4] * o
                    v = o
                }
            }
            y[f * oc + c] = Float(max(-1, min(1, v)))
        } }
    }
}
