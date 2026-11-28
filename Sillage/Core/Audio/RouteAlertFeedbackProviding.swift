//
//  RouteAlertFeedbackProviding.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation

/// Cross-cutting port for the sound and haptic feedback of route progress alerts.
@MainActor
public protocol RouteAlertFeedbackProviding: AnyObject {
  /// The boat passed a waypoint and the route moved on.
  func waypointReached()
  /// The boat reached the last waypoint: the route is finished.
  func routeCompleted()
}
