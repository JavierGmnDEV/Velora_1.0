//
//  DistanceUnits.swift
//  VELORA
//
//  Distance is stored in kilometres internally. Display and sliders follow the
//  measurement system of the device locale (proxy for the App Store country).
//

import Foundation

enum DistanceUnits {
    /// True when the user's region uses the metric system (most of the world).
    static var usesMetric: Bool {
        Locale.current.measurementSystem == .metric
    }

    static var unitLabel: String {
        usesMetric
            ? T("km", "km")
            : T("mi", "mi")
    }

    /// Formats a stored kilometre value for the UI.
    static func format(km: Int) -> String {
        if usesMetric {
            return "\(max(0, km)) \(unitLabel)"
        }
        return "\(miles(fromKilometers: km)) \(unitLabel)"
    }

    static func miles(fromKilometers km: Int) -> Int {
        max(1, Int((Double(km) * 0.621371).rounded()))
    }

    static func kilometers(fromMiles miles: Int) -> Int {
        max(1, Int((Double(miles) / 0.621371).rounded()))
    }

    /// Slider range in the user's unit (metric: 1…200 km, imperial: 1…125 mi).
    static var sliderRange: ClosedRange<Double> {
        usesMetric ? 1...200 : 1...125
    }

    static func sliderValue(fromKilometers km: Int) -> Double {
        usesMetric ? Double(km) : Double(miles(fromKilometers: km))
    }

    static func kilometers(fromSlider value: Double) -> Int {
        usesMetric ? Int(value) : kilometers(fromMiles: Int(value))
    }
}
