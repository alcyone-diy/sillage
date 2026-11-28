//
//  RouteService+WaypointUsage.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-29.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation

extension RouteService {

  /// Localized sentence naming the routes that contain a point linked to the waypoint ("Used in routes: A and B."),
  /// or `nil` when no route uses it. Shown before moving or deleting a waypoint so route changes are never silent.
  func usageDescription(forWaypointID waypointID: String) -> String? {
    let names = routes(using: waypointID).map(\.name)
    guard !names.isEmpty else { return nil }
    return String(localized: "Used in routes: \(names.formatted(.list(type: .and))).")
  }

  /// Confirmation text for deleting a waypoint. When routes use it, names them and says what happens to their points
  /// (they stay in place as free points) before the usual irreversibility warning.
  func waypointDeletionMessage(forWaypointID waypointID: String?) -> String {
    let base = String(localized: "Are you sure you want to delete this waypoint? This action cannot be undone.")
    guard let waypointID, let usage = usageDescription(forWaypointID: waypointID) else {
      return base
    }
    let consequence = String(localized: "Their points stay in place as free points.")
    return [usage, consequence, base].joined(separator: " ")
  }
}
