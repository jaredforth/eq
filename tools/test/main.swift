import Foundation

// RMS gain of the EQ on a steady stereo sine, measured after the filters settle.
func gain(_ hz: Double, setting: [Double], bypass: Bool = false) -> Double {
    let rate = 48000.0, n = 48000, eq = Equalizer()
    eq.setRate(rate); eq.bypass = bypass
    for (b, db) in setting.enumerated() { eq.setGain(b, db: db) }
    var x = [Float](repeating: 0, count: n * 2), y = x
    for f in 0..<n { let s = Float(0.1 * sin(2 * .pi * hz * Double(f) / rate)); x[f * 2] = s; x[f * 2 + 1] = s }
    eq.process(x, 2, &y, 2, n)
    func rms(_ a: [Float]) -> Double {
        var sum = 0.0
        for i in n..<(2 * n) { let v = a[i]; sum += Double(v) * Double(v) }
        return (sum / Double(n)).squareRoot()
    }
    return rms(y) / rms(x)
}
func db(_ g: Double) -> Double { 20 * log10(g) }
func check(_ ok: Bool, _ msg: String) { if !ok { print("FAIL: \(msg)"); exit(1) } }

let flat = [Double](repeating: 0, count: 5)
check(abs(db(gain(910, setting: flat))) < 0.01, "flat is unity")
check(abs(db(gain(910, setting: [0, 0, 12, 0, 0])) - 12) < 0.3, "+12 dB at 910 Hz")
check(abs(db(gain(910, setting: [0, 0, -12, 0, 0])) + 12) < 0.3, "-12 dB at 910 Hz")
check(abs(db(gain(3600, setting: [0, 0, 12, 0, 0]))) < 3, "910 Hz boost mostly spares 3.6k")
check(abs(db(gain(60, setting: [12, 0, 0, 0, 0])) - 12) < 0.3, "+12 dB at 60 Hz")
check(abs(db(gain(14000, setting: [0, 0, 0, 0, 12])) - 12) < 0.5, "+12 dB at 14 kHz")
check(abs(db(gain(910, setting: [12, 12, 12, 12, 12], bypass: true))) < 0.01, "bypass is unity")

var mono: [Float] = [0.5, -0.5], out = [Float](repeating: 9, count: 4)
let eq = Equalizer(); eq.process(mono, 1, &out, 2, 2)
check(out[0] == 0.5 && out[1] == 0 && out[2] == -0.5 && out[3] == 0, "mono -> stereo pads silence")
print("ok")
