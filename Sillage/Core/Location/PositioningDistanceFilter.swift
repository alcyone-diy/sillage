//
//  PositioningDistanceFilter.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-30.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation

/// Minimum displacement a consumer needs before the positioning service delivers a new fix.
///
/// Why an enum rather than a `Measurement` sentinel: "no filter" is a distinct request, not a distance of
/// `0` or `-1` (Apple's `kCLDistanceFilterNone`). Keeping it explicit avoids dummy values in the domain;
/// the mapping to CoreLocation happens only in the Infrastructure layer.
/// The case is named `unfiltered` rather than `none` so it can never be read as `Optional.none`
/// when the filter is wrapped in an optional (e.g. `filter == .none`).
public enum PositioningDistanceFilter: Sendable, Equatable {
  /// Every fix is delivered, which gives a steady GNSS heartbeat even when the vessel is stationary.
  case unfiltered
  /// Fixes are delivered once the vessel moved by at least this distance.
  case distance(Measurement<UnitLength>)

  /// Returns `true` when this filter delivers strictly more fixes than `other`.
  /// `.unfiltered` always wins over any distance; two distances compare by value.
  public func isFiner(than other: PositioningDistanceFilter) -> Bool {
    switch (self, other) {
    case (.unfiltered, .unfiltered):
      return false
    case (.unfiltered, .distance):
      return true
    case (.distance, .unfiltered):
      return false
    case let (.distance(lhs), .distance(rhs)):
      return lhs < rhs
    }
  }
}
