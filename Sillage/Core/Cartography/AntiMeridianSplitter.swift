//
//  AntiMeridianSplitter.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation
import CoreLocation

/// Splits a polyline at the ±180° anti-meridian so each part stays inside the valid `[-180, 180]` range.
///
/// Why split instead of "unwrapping" longitudes past 180°: unwrapped coordinates are invalid for
/// `CLLocationCoordinate2DIsValid`, and a line living only on the `[0°, 360°]` world copy can disappear
/// when the camera is centered on the western side. Without any treatment, MapLibre would draw a leg from
/// 179° to -179° across the whole world.
public enum AntiMeridianSplitter {

  /// A segment is considered to cross the anti-meridian when its longitudes differ by more than half a turn
  /// (the shortest arc is then the one through ±180°).
  private static let crossingThresholdDegrees: CLLocationDegrees = 180.0

  /// Returns the polyline parts, each with at least 2 coordinates. A polyline that never crosses is returned as-is
  /// (single part); fewer than 2 input coordinates yield no part.
  public static func split(_ coordinates: [CLLocationCoordinate2D]) -> [[CLLocationCoordinate2D]] {
    guard coordinates.count >= 2 else { return [] }

    var parts: [[CLLocationCoordinate2D]] = []
    var current: [CLLocationCoordinate2D] = [coordinates[0]]

    for index in 1..<coordinates.count {
      let previous = coordinates[index - 1]
      let next = coordinates[index]

      if let crossing = crossingLatitude(from: previous, to: next) {
        // Close the current part on the meridian it is heading to, and open the next one on the opposite side.
        let exitLongitude: CLLocationDegrees = previous.longitude > next.longitude ? 180.0 : -180.0
        current.append(CLLocationCoordinate2D(latitude: crossing, longitude: exitLongitude))
        parts.append(current)
        current = [CLLocationCoordinate2D(latitude: crossing, longitude: -exitLongitude)]
      }
      current.append(next)
    }
    parts.append(current)

    return parts.filter { $0.count >= 2 }
  }

  /// Latitude where the segment `from → to` meets the anti-meridian, or `nil` if it does not cross it.
  /// Linear interpolation on the unwrapped longitude, matching how the segment is drawn on the chart.
  private static func crossingLatitude(
    from start: CLLocationCoordinate2D,
    to end: CLLocationCoordinate2D
  ) -> CLLocationDegrees? {
    let deltaLongitude = end.longitude - start.longitude
    guard abs(deltaLongitude) > crossingThresholdDegrees else { return nil }

    // Going east past +180° (start.lon > end.lon) or west past -180°.
    let unwrappedEnd = deltaLongitude < 0 ? end.longitude + 360.0 : end.longitude - 360.0
    let boundary: CLLocationDegrees = deltaLongitude < 0 ? 180.0 : -180.0
    let span = unwrappedEnd - start.longitude
    guard span != 0 else { return nil }

    let fraction = (boundary - start.longitude) / span
    return start.latitude + fraction * (end.latitude - start.latitude)
  }
}
