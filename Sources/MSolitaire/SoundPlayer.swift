// SoundPlayer.swift — 외부 음원 없이 짧은 효과음을 합성해 재생한다.
// 카드 소리·배분·승리 등 8종. 설정에서 끌 수 있고, 자체 검사에서는 강제로 음소거한다.

import AppKit
import Foundation

enum SoundEffect: CaseIterable, Hashable {
    case select
    case place
    case draw
    case deal
    case undo
    case invalid
    case hint
    case win
    case lose
}

@MainActor
final class SoundPlayer {
    static let shared = SoundPlayer()

    /// 설정값. `forceMuted`(자체 검사·CI)이면 이 값과 무관하게 재생하지 않는다.
    var isEnabled = true

    private let forceMuted =
        ProcessInfo.processInfo.environment["MS_SOLITAIRE_DISABLE_SOUND"] != nil
    private var pools: [SoundEffect: [NSSound]] = [:]
    private var cursors: [SoundEffect: Int] = [:]

    private init() {}

    func prewarm() {
        guard !forceMuted else { return }
        for effect in SoundEffect.allCases where pools[effect] == nil {
            pools[effect] = makePool(for: effect)
        }
    }

    /// 자체 검사용: WAV 데이터가 NSSound로 만들어지는지 확인한다(재생하지 않음).
    func isAvailable(_ effect: SoundEffect) -> Bool {
        if pools[effect] == nil {
            pools[effect] = makePool(for: effect)
        }
        return !(pools[effect]?.isEmpty ?? true)
    }

    func play(_ effect: SoundEffect) {
        guard isEnabled, !forceMuted else { return }
        if pools[effect] == nil {
            pools[effect] = makePool(for: effect)
        }
        guard let pool = pools[effect], !pool.isEmpty else { return }

        let cursor = cursors[effect, default: 0] % pool.count
        cursors[effect] = cursor + 1
        let sound = pool[cursor]
        if sound.isPlaying { sound.stop() }
        _ = sound.play()
    }

    // MARK: - NSSound 풀

    private func makePool(for effect: SoundEffect) -> [NSSound] {
        let data = Self.wavData(Self.samples(for: effect))
        return (0..<4).compactMap { _ in
            let sound = NSSound(data: data)
            sound?.volume = 0.8
            return sound
        }
    }

    // MARK: - 합성

    private static let sampleRate = 44_100

    private static func samples(for effect: SoundEffect) -> [Float] {
        switch effect {
        case .select:
            return make(0.045) { _, t in
                sin(2 * .pi * 1_500 * t) * env(t, decay: 0.012) * 0.10
            }

        case .place:
            var noise: UInt64 = 0x9E37_79B9_7F4A_7C15
            return make(0.075) { _, t in
                let n = noiseSample(&noise)
                return n * env(t, attack: 0.001, decay: 0.012) * 0.20
                    + sin(2 * .pi * 720 * t) * env(t, attack: 0.001, decay: 0.028) * 0.11
            }

        case .draw:
            var noise: UInt64 = 0x1234_5678_9ABC_DEF1
            return make(0.10) { _, t in
                let n = noiseSample(&noise)
                let sweep = sin(2 * .pi * (420 + 2_600 * t) * t)
                return n * env(t, attack: 0.004, decay: 0.032) * 0.15
                    + sweep * env(t, attack: 0.006, decay: 0.045) * 0.05
            }

        case .deal:
            var noise: UInt64 = 0x0BAD_F00D_CAFE_1234
            return make(0.26) { _, t in
                var value: Float = 0
                for click in 0..<6 {
                    let start = Float(click) * 0.038
                    let local = t - start
                    guard local >= 0 else { continue }
                    let fade = Float(6 - click) / 6
                    value += noiseSample(&noise) * env(local, attack: 0.001, decay: 0.012) * 0.13 * fade
                    value += sin(2 * .pi * 760 * local) * env(local, attack: 0.001, decay: 0.022) * 0.05 * fade
                }
                return value
            }

        case .undo:
            var noise: UInt64 = 0xA5A5_5A5A_1234_9876
            return make(0.12) { _, t in
                let n = noiseSample(&noise)
                let sweep = sin(2 * .pi * (1_100 - 5_000 * t) * t)
                return n * env(t, attack: 0.003, decay: 0.030) * 0.09
                    + sweep * env(t, attack: 0.002, decay: 0.030) * 0.05
            }

        case .invalid:
            return make(0.16) { _, t in
                let a = tanh(3 * sin(2 * .pi * 178 * t))
                let b = tanh(3 * sin(2 * .pi * 223 * t))
                return (a + b) * env(t, attack: 0.003, decay: 0.060) * 0.055
            }

        case .hint:
            return make(0.20) { _, t in
                var value: Float = 0
                for (start, frequency) in [(Float(0), Float(880)), (0.075, 1_320)] {
                    let local = t - start
                    guard local >= 0 else { continue }
                    value += sin(2 * .pi * frequency * local) * env(local, attack: 0.003, decay: 0.045) * 0.075
                }
                return value
            }

        case .win:
            let notes: [(Float, Float)] = [(0, 523.25), (0.11, 659.25), (0.22, 783.99), (0.33, 1_046.50)]
            return make(0.95) { _, t in
                var value: Float = 0
                for (start, frequency) in notes {
                    let local = t - start
                    guard local >= 0 else { continue }
                    value += sin(2 * .pi * frequency * local) * env(local, attack: 0.004, decay: 0.36) * 0.11
                    value += sin(2 * .pi * frequency * 2 * local) * env(local, attack: 0.004, decay: 0.22) * 0.035
                }
                return value
            }

        case .lose:
            return make(0.55) { _, t in
                let frequency = 330 - 250 * min(1, t / 0.5)
                return sin(2 * .pi * frequency * t) * env(t, attack: 0.006, decay: 0.26) * 0.10
            }
        }
    }

    private static func make(_ duration: Double, _ body: (Int, Float) -> Float) -> [Float] {
        let count = max(1, Int(Double(sampleRate) * duration))
        var output = [Float](repeating: 0, count: count)
        for i in 0..<count {
            output[i] = body(i, Float(i) / Float(sampleRate))
        }
        return output
    }

    private static func env(_ t: Float, attack: Float = 0.002, decay: Float) -> Float {
        let rise = attack > 0 ? min(1, t / attack) : 1
        return rise * expf(-t / decay)
    }

    private static func noiseSample(_ state: inout UInt64) -> Float {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Float(state & 0xFFFF) / 32_768 - 1
    }

    // MARK: - WAV

    private static func wavData(_ samples: [Float]) -> Data {
        let channels: UInt16 = 1
        let bits: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(channels) * UInt32(bits / 8)
        let blockAlign = channels * (bits / 8)
        let dataBytes = UInt32(samples.count * 2)

        var data = Data()
        data.append(contentsOf: Array("RIFF".utf8))
        appendUInt32(&data, 36 + dataBytes)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        appendUInt32(&data, 16)
        appendUInt16(&data, 1)
        appendUInt16(&data, channels)
        appendUInt32(&data, UInt32(sampleRate))
        appendUInt32(&data, byteRate)
        appendUInt16(&data, blockAlign)
        appendUInt16(&data, bits)
        data.append(contentsOf: Array("data".utf8))
        appendUInt32(&data, dataBytes)

        for sample in samples {
            let clipped = max(-1, min(1, sample))
            appendUInt16(&data, UInt16(bitPattern: Int16(clipped * 32_767)))
        }
        return data
    }

    private static func appendUInt16(_ data: inout Data, _ value: UInt16) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }

    private static func appendUInt32(_ data: inout Data, _ value: UInt32) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }
}
