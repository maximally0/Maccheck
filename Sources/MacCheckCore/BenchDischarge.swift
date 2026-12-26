import Foundation

struct BenchBatteryReading {
    let seconds: Double
    let percent: Double
    let watts: Double?
}

struct BenchEndurance {
    let lowHours, highHours: Double

    /// A short percentage trace is usually too coarse. The range is rounding sensitivity only.
    init?(samples: [BenchBatteryReading], stable: Bool) {
        guard stable, samples.count >= 110, let first = samples.first, let last = samples.last else { return nil }
        let elapsed = last.seconds - first.seconds
        let drop = first.percent - last.percent
        guard (600...630).contains(elapsed), (3...15).contains(drop),
              (30...100).contains(first.percent), (20...100).contains(last.percent) else { return nil }
        for (a, b) in zip(samples, samples.dropFirst()) {
            guard b.seconds > a.seconds, b.seconds - a.seconds <= 12,
                  (0...2).contains(a.percent - b.percent) else { return nil }
        }
        // A recalibration can look like rapid drain followed by a long plateau.
        let midpoint = first.seconds + elapsed / 2
        guard let middle = samples.min(by: { abs($0.seconds - midpoint) < abs($1.seconds - midpoint) }),
              abs(middle.percent - (first.percent + last.percent) / 2) <= 1 else { return nil }
        // ±0.5 percentage point at each endpoint, extrapolated only across the 100% to 20% range.
        let hours = elapsed / 3_600
        lowHours = 80 * hours / (drop + 1)
        highHours = 80 * hours / (drop - 1)
    }
}

enum BenchDischarge {
    static func run(_ session: BenchSession, duration: Double = 600) throws {
        let snapshot = session.latest
        guard let first = snapshot.percent, (0...100).contains(first), snapshot.onAC != nil else {
            throw BenchStop.unsupported("Reliable charge percentage and power source are required.")
        }
        guard snapshot.onAC == false, snapshot.charging != true else {
            throw BenchStop.inconclusive("Unplug the charger and any power-delivering accessories, then retry if the seller agrees.")
        }
        guard first > 30 else {
            throw BenchStop.inconclusive("Start unplugged with more than 30% charge.")
        }

        var readings = [BenchBatteryReading(seconds: 0, percent: first, watts: snapshot.dischargeWatts)]
        var completed = false
        defer { summarize(readings, completed: completed, session: session) }
        session.sample("Battery remaining", first, "%")
        let start = BenchClock.seconds
        let startDate = Date()
        var nextSample = min(5, duration)
        var worker = 0
        repeat {
            try session.poll()
            let elapsed = BenchClock.seconds - start
            if abs(Date().timeIntervalSince(startDate) - elapsed) > 15 {
                throw BenchStop.inconclusive("Sleep or a clock change interrupted the controlled discharge.")
            }
            guard session.latest.onAC == false, session.latest.charging != true else {
                throw BenchStop.inconclusive("The power source changed or charging resumed. No endurance estimate.")
            }
            if elapsed >= nextSample {
                try session.poll(force: true)
                guard let percent = session.latest.percent, (0...100).contains(percent),
                      session.latest.onAC == false, session.latest.charging != true else {
                    throw BenchStop.inconclusive("The discharge signal became unavailable or external power returned.")
                }
                guard let previous = readings.last, elapsed - previous.seconds <= 12 else {
                    throw BenchStop.inconclusive("A measurement gap interrupted the discharge.")
                }
                let reading = BenchBatteryReading(seconds: elapsed, percent: percent, watts: session.latest.dischargeWatts)
                readings.append(reading)
                session.sample("Battery remaining", percent, "%")
                if previous.percent - percent > 3 {
                    throw BenchStop.safety("The reported charge dropped by over three points between samples. Check battery condition before continuing.")
                }
                if percent - previous.percent > 1 {
                    throw BenchStop.inconclusive("The reported charge rose unexpectedly while unplugged. Check the adapter and repeat.")
                }
                nextSample = min(duration, nextSample + 5)
                if elapsed >= duration { break }
            }

            session.progress(elapsed / duration, "Leave brightness fixed and keep the Mac awake · \(Int(elapsed)) s")
            // A repeatable light workload targets 50 ms on one CPU thread per 250 ms.
            let cycle = BenchClock.seconds
            repeat {
                let vector = BenchCPU.testVectors[worker % BenchCPU.testVectors.count]
                guard BenchCPU.mix(vector.seed) == vector.expected else { throw BenchStop.mismatch("Battery test CPU workload") }
                worker += 1
            } while BenchClock.seconds - cycle < 0.05
            let next = min(start + duration, cycle + 0.25)
            let pause = next - BenchClock.seconds
            if pause > 0 { Thread.sleep(forTimeInterval: pause) }
        } while true
        completed = true
    }

    private static func summarize(_ samples: [BenchBatteryReading], completed: Bool, session: BenchSession) {
        guard let first = samples.first, let last = samples.last, samples.count > 1 else { return }
        let drop = first.percent - last.percent
        let title = "\(BenchFormat.number(first.percent))% → \(BenchFormat.number(last.percent))% in \(Int(last.seconds)) s"
        let method = "One CPU thread targets 20% duty. The screen, radios and other apps also consume power. Samples roughly every five seconds."
        let status: Status = drop > 15 ? .warning : (completed ? .info : .inconclusive)
        session.findings.append(Finding("battery.discharge", .battery, "Unplugged discharge", title, status: status,
                                        detail: method + (drop > 15 ? " Rapid indicated drain. Check background load and battery condition." : ""),
                                        source: session.source, samples: samples.map(\.percent)))
        let watts = samples.compactMap(\.watts)
        if watts.count >= 5 {
            let mean = watts.reduce(0, +) / Double(watts.count)
            session.findings.append(Finding("battery.discharge.watts", .battery, "Sampled power draw",
                                            "\(BenchFormat.number(mean, 2)) W mean",
                                            detail: "Current × voltage at \(watts.count) valid discharging samples. Not a wall power reading.",
                                            source: "Battery controller", confidence: .medium, samples: watts))
        }
        if completed, !session.displaySlept, let range = BenchEndurance(samples: samples, stable: !session.conditionsChanged) {
            let value = "\(BenchFormat.number(range.lowHours))–\(BenchFormat.number(range.highHours)) h"
            session.findings.append(Finding("battery.endurance", .battery, "100% to 20% under this load", value,
                                            detail: "Linear extrapolation with ±1 point of rounding uncertainty only. Real use can fall outside this range.",
                                            source: session.source, confidence: .low))
        } else {
            session.findings.append(Finding("battery.endurance", .battery, "Endurance estimate", "Insufficient data",
                                            status: .inconclusive,
                                            detail: session.displaySlept ?
                                                "The main display slept or became inactive, changing the load. Keep the display on for a controlled result." :
                                                "Requires ten uninterrupted minutes, stable conditions and a consistent 3–15 point drop. Small charge changes are too imprecise.",
                                            source: session.source, confidence: .low))
        }
    }
}
