//
//  RoutePointEditing.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-29.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation
import CoreLocation

/// Pure edit operations on an ordered list of route points.
///
/// They never validate the result: `Route.validate(points:)` (run by `RouteService`) is the single authority,
/// so an edit that would create a one-point route or two identical consecutive points is rejected there.
public enum RoutePointEditing {

  /// Moves the elements at `offsets` so they end up before the element currently at `destination`
  /// (same semantics as SwiftUI's `onMove`, without importing SwiftUI into `Core`).
  public static func moving(
    _ points: [RoutePoint],
    fromOffsets offsets: IndexSet,
    toOffset destination: Int
  ) -> [RoutePoint] {
    let validOffsets = offsets.filter { points.indices.contains($0) }
    guard !validOffsets.isEmpty else { return points }

    let moved = validOffsets.map { points[$0] }
    let remaining = points.enumerated().filter { !validOffsets.contains($0.offset) }.map(\.element)

    // `destination` is expressed in indices of the original array: shift it by the removed elements before it.
    let removedBeforeDestination = validOffsets.filter { $0 < destination }.count
    let insertionIndex = min(max(destination - removedBeforeDestination, 0), remaining.count)

    var result = remaining
    result.insert(contentsOf: moved, at: insertionIndex)
    return result
  }

  /// Removes the elements at `offsets`; out-of-range offsets are ignored.
  public static func removing(_ points: [RoutePoint], atOffsets offsets: IndexSet) -> [RoutePoint] {
    points.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
  }

  /// Inserts `point` at `index` (`0...points.count`); `nil` when the index is out of range.
  public static func inserting(_ point: RoutePoint, at index: Int, into points: [RoutePoint]) -> [RoutePoint]? {
    guard (0...points.count).contains(index) else { return nil }
    var result = points
    result.insert(point, at: index)
    return result
  }

  public static func reversed(_ points: [RoutePoint]) -> [RoutePoint] {
    points.reversed()
  }
}

extension Route {

  /// Great-circle midpoint of the leg starting at `index`, used as the starting aim when inserting a point on it.
  /// `nil` when the index is out of range or the leg is degenerate (no usable distance or bearing).
  public func midpoint(ofLegAt index: Int) -> CLLocationCoordinate2D? {
    let legs = self.legs
    guard legs.indices.contains(index),
          let distance = legs[index].distance,
          let bearing = legs[index].bearing else {
      return nil
    }
    return points[index].coordinate.greatCircleCoordinate(atDistance: distance * 0.5, bearing: bearing)
  }
}
