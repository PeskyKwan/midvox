// DSP.swift — Dialogue/effects balancer
//
// Signal flow (Mid = center = dialogue; Side = stereo width = effects/ambience):
//   1. Encode  Mid=(L+R)/2, Side=(L-R)/2
//   2. Dialogue: boost Mid (broadband) + a speech-presence EQ (~3 kHz) so voices
//      cut through instead of just getting louder, THEN a bass-protect low shelf
//      (~110 Hz) that cancels the boost below speech range — center-panned kick
//      drums / bass / LFE-ish rumble live in Mid too and must NOT get the boost
//   3. Effects:  static Side cut + dynamic compression of loud Side peaks
//   4. Decode   L=Mid+Side, R=Mid-Side
//   5. Makeup gain (overall trim), then limiter + soft clip
//
// Tuning philosophy (from listening tests): lean on center boost + presence for
// dialogue clarity; the dynamic compressor ducks effects when they get loud.
// Gentle keeps the static Side cut small so the stereo image survives; Medium
// and Aggressive trade image width for quieter backgrounds on purpose. Boosting
// the center lifts dialogue scenes without raising the loud-effects "ceiling",
// so the overall master level is set by `makeupDB`, independent of the boost.

import Foundation
import Accelerate
import os

struct Preset {
    let dialogueBoostDB: Float   // broadband Mid (center) lift
    let presenceDB:      Float   // peaking EQ on Mid around ~3 kHz (clarity)
    let sideReductionDB: Float   // static Side (width) cut — keep small for image
    let thresholdDB:     Float   // Side compressor threshold
    let ratio:           Float
    let attackMS:        Float
    let releaseMS:       Float
    let makeupDB:        Float   // output makeup / overall level trim
    let limiterDB:       Float   // output ceiling

    static let gentle = Preset(
        dialogueBoostDB: 5, presenceDB: 4, sideReductionDB: -2,
        thresholdDB: -26, ratio: 3, attackMS: 10, releaseMS: 350, makeupDB: 1, limiterDB: -1)
    static let medium = Preset(
        dialogueBoostDB: 6, presenceDB: 5, sideReductionDB: -6,
        thresholdDB: -28, ratio: 6, attackMS: 6, releaseMS: 300, makeupDB: -1.5, limiterDB: -1)
    static let aggressive = Preset(
        dialogueBoostDB: 16, presenceDB: 6, sideReductionDB: -12,
        thresholdDB: -32, ratio: 10, attackMS: 4, releaseMS: 220, makeupDB: -9, limiterDB: -0.5)
}

final class DSPEngine {

    private struct Coeffs {
        var midGain:        Float
        var sideGain:       Float
        var thresholdLin:   Float
        var ratio:          Float
        var compAttackSec:  Float
        var compReleaseSec: Float
        var makeupLin:      Float
        var ceilingLin:     Float
        var b0: Float; var b1: Float; var b2: Float; var a1: Float; var a2: Float
        // Bass-protect low shelf on Mid (cancels the dialogue boost below ~110 Hz).
        var lsb0: Float; var lsb1: Float; var lsb2: Float; var lsa1: Float; var lsa2: Float

        init(_ p: Preset, sampleRate: Float) {
            midGain        = pow(10, p.dialogueBoostDB / 20)
            sideGain       = pow(10, p.sideReductionDB / 20)
            thresholdLin   = pow(10, p.thresholdDB     / 20)
            ratio          = max(1, p.ratio)
            compAttackSec  = max(0.0005, p.attackMS  * 0.001)
            compReleaseSec = max(0.0050, p.releaseMS * 0.001)
            makeupLin      = pow(10, p.makeupDB  / 20)
            ceilingLin     = pow(10, p.limiterDB / 20)

            // Peaking EQ: f0 ~ 2.8 kHz, Q ~ 0.9.
            let A     = pow(10, p.presenceDB / 40)
            let w0    = 2 * Float.pi * 2800 / max(8000, sampleRate)
            let cosw  = cos(w0)
            let alpha = sin(w0) / (2 * 0.9)
            let a0    = 1 + alpha / A
            b0 = (1 + alpha * A) / a0
            b1 = (-2 * cosw)     / a0
            b2 = (1 - alpha * A) / a0
            a1 = (-2 * cosw)     / a0
            a2 = (1 - alpha / A) / a0

            // Low shelf (RBJ, S = 1): gain = -dialogueBoostDB at ~110 Hz, so
            // center-panned kick/bass ends up back at roughly original level
            // while speech (fundamentals mostly above ~120 Hz) keeps the boost.
            let sA    = pow(10, -p.dialogueBoostDB / 40)
            let sw0   = 2 * Float.pi * 110 / max(8000, sampleRate)
            let sCos  = cos(sw0)
            let sAlpha = sin(sw0) / 2 * sqrt(2)
            let sBeta  = 2 * sqrt(sA) * sAlpha
            let sa0    = (sA + 1) + (sA - 1) * sCos + sBeta
            lsb0 =  sA * ((sA + 1) - (sA - 1) * sCos + sBeta) / sa0
            lsb1 =  2 * sA * ((sA - 1) - (sA + 1) * sCos)     / sa0
            lsb2 =  sA * ((sA + 1) - (sA - 1) * sCos - sBeta) / sa0
            lsa1 = -2 * ((sA - 1) + (sA + 1) * sCos)          / sa0
            lsa2 = ((sA + 1) + (sA - 1) * sCos - sBeta)       / sa0
        }
    }

    private let coeffs: OSAllocatedUnfairLock<Coeffs>

    private var compEnvelope: Float = 1
    private var bx1: Float = 0, bx2: Float = 0, by1: Float = 0, by2: Float = 0
    private var lx1: Float = 0, lx2: Float = 0, ly1: Float = 0, ly2: Float = 0
    private(set) var grDB: Float = 0   // total Side (effects) reduction, dB (<= 0)

    private let sampleRate: Float

    private var capacity = 0
    private var left = [Float](), right = [Float]()
    private var mid = [Float](),  side = [Float]()
    private var outL = [Float](), outR = [Float](), tmp = [Float]()

    init(sampleRate: Double = 48000, blockSize: Int = 512) {
        self.sampleRate = Float(sampleRate)
        self.coeffs = OSAllocatedUnfairLock(initialState: Coeffs(.medium, sampleRate: Float(sampleRate)))
        reserve(blockSize)
    }

    func apply(preset: Preset) {
        let c = Coeffs(preset, sampleRate: sampleRate)
        coeffs.withLock { $0 = c }
    }

    private func reserve(_ n: Int) {
        guard n > capacity else { return }
        capacity = n
        left = .init(repeating: 0, count: n); right = .init(repeating: 0, count: n)
        mid  = .init(repeating: 0, count: n); side  = .init(repeating: 0, count: n)
        outL = .init(repeating: 0, count: n); outR  = .init(repeating: 0, count: n)
        tmp  = .init(repeating: 0, count: n)
    }

    func process(audioBuffer: UnsafeMutablePointer<Float>, frameCount: Int) {
        let n = frameCount
        guard n > 0 else { return }
        if n > capacity { reserve(n) }

        let c  = coeffs.withLock { $0 }
        let nL = vDSP_Length(n)

        // Safety: a single NaN/Inf input sample (device glitch, app bug) would
        // otherwise live forever in the biquad feedback state and brick the
        // audio until restart. Reset filter state if it went non-finite.
        if !(by1.isFinite && ly1.isFinite && compEnvelope.isFinite) {
            bx1 = 0; bx2 = 0; by1 = 0; by2 = 0
            lx1 = 0; lx2 = 0; ly1 = 0; ly2 = 0
            compEnvelope = 1
        }

        let dt   = Float(n) / sampleRate
        let cAtk = expf(-dt / c.compAttackSec)
        let cRel = expf(-dt / c.compReleaseSec)

        // 1. Deinterleave.
        for i in 0 ..< n {
            left[i]  = audioBuffer[i * 2]
            right[i] = audioBuffer[i * 2 + 1]
        }

        // 2. Mid/Side encode.
        vDSP_vadd(left, 1, right, 1, &mid,  1, nL)
        vDSP_vsub(right, 1, left, 1, &side, 1, nL)   // left - right
        var half: Float = 0.5
        vDSP_vsmul(mid,  1, &half, &mid,  1, nL)
        vDSP_vsmul(side, 1, &half, &side, 1, nL)

        // 3. Dialogue: broadband boost + presence peaking EQ (Direct Form I).
        var mGain = c.midGain
        vDSP_vsmul(mid, 1, &mGain, &mid, 1, nL)
        var x1 = bx1, x2 = bx2, y1 = by1, y2 = by2
        for i in 0 ..< n {
            let x = mid[i]
            let y = c.b0 * x + c.b1 * x1 + c.b2 * x2 - c.a1 * y1 - c.a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            mid[i] = y
        }
        bx1 = x1; bx2 = x2; by1 = y1; by2 = y2

        // 3b. Bass protect: shelf the boost back out below ~110 Hz so
        // center-panned kick drums / bass don't get the dialogue boost.
        var kx1 = lx1, kx2 = lx2, ky1 = ly1, ky2 = ly2
        for i in 0 ..< n {
            let x = mid[i]
            let y = c.lsb0 * x + c.lsb1 * kx1 + c.lsb2 * kx2 - c.lsa1 * ky1 - c.lsa2 * ky2
            kx2 = kx1; kx1 = x; ky2 = ky1; ky1 = y
            mid[i] = y
        }
        lx1 = kx1; lx2 = kx2; ly1 = ky1; ly2 = ky2

        // 4. Effects: small static Side cut, then compress loud Side peaks.
        var sGain = c.sideGain
        vDSP_vsmul(side, 1, &sGain, &side, 1, nL)

        var sidePeak: Float = 0
        vDSP_maxmgv(side, 1, &sidePeak, nL)
        let compTarget: Float = sidePeak > c.thresholdLin
            ? (c.thresholdLin + (sidePeak - c.thresholdLin) / c.ratio) / max(sidePeak, 1e-9)
            : 1
        if compTarget < compEnvelope {
            compEnvelope = cAtk * compEnvelope + (1 - cAtk) * compTarget
        } else {
            compEnvelope = cRel * compEnvelope + (1 - cRel) * compTarget
        }
        var sEnv = compEnvelope
        vDSP_vsmul(side, 1, &sEnv, &side, 1, nL)

        // Meter: total effects reduction (static + dynamic).
        grDB = 20 * log10(max(c.sideGain * compEnvelope, 1e-9))

        // 5. Decode.
        vDSP_vadd(mid, 1, side, 1, &outL, 1, nL)
        vDSP_vsub(side, 1, mid, 1, &outR, 1, nL)     // mid - side

        // 6. Makeup gain / overall trim.
        var mk = c.makeupLin
        vDSP_vsmul(outL, 1, &mk, &outL, 1, nL)
        vDSP_vsmul(outR, 1, &mk, &outR, 1, nL)

        // 7. Soft brick-wall safety: ceiling * tanh(x/ceiling).
        var ceil    = c.ceilingLin
        var invCeil = 1 / c.ceilingLin
        var count   = Int32(n)
        vDSP_vsmul(outL, 1, &invCeil, &tmp, 1, nL); vvtanhf(&tmp, tmp, &count); vDSP_vsmul(tmp, 1, &ceil, &outL, 1, nL)
        vDSP_vsmul(outR, 1, &invCeil, &tmp, 1, nL); vvtanhf(&tmp, tmp, &count); vDSP_vsmul(tmp, 1, &ceil, &outR, 1, nL)

        // 8. Interleave.
        for i in 0 ..< n {
            audioBuffer[i * 2]     = outL[i]
            audioBuffer[i * 2 + 1] = outR[i]
        }
    }
}
