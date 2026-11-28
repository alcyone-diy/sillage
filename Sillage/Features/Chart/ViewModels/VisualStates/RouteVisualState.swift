//
//  RouteVisualState.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation
import CoreLocation

/// Visual rendering attributes for one route on the chart: ordered coordinates and a display color.
/// Also used for the in-progress (unsaved) route while the user is placing points.
public struct RouteVisualState: Equatable, Sendable, Identifiable {
  /// Distinct from `Route.defaultColorHex` so an unsaved route is never mistaken for a saved one.
  public static let draftColorHex = "#FF9F0A"
  public static let draftID = "route-draft"

  public let id: String
  public let colorHex: String
  public let coordinates: [CLLocationCoordinate2D]
  public let isDraft: Bool

  public init(id: String, colorHex: String, coordinates: [CLLocationCoordinate2D], isDraft: Bool = false) {
    self.id = id
    self.colorHex = colorHex
    self.coordinates = coordinates
    self.isDraft = isDraft
  }

  /// Maps the visible saved routes (plus the draft being built, if any) to chart visual states.
  ///
  /// The route being sailed is drawn even when the user hid it: the boat steers by it, and a bearing line toward an
  /// isolated point would be meaningless. Its saved `isVisible` preference is left untouched, so it hides again once
  /// the navigation stops.
  @MainActor
  public static func makeStates(
    routes: [Route],
    draftPoints: [RoutePoint],
    activeRouteID: String? = nil
  ) -> [RouteVisualState] {
    var states = routes
      .filter { ($0.isVisible || $0.id == activeRouteID) && !$0.points.isEmpty }
      .map { route in
        RouteVisualState(
          id: route.id,
          colorHex: route.validDisplayColorHex,
          coordinates: route.points.map(\.coordinate)
        )
      }
    if !draftPoints.isEmpty {
      states.append(
        RouteVisualState(
          id: draftID,
          colorHex: draftColorHex,
          coordinates: draftPoints.map(\.coordinate),
          isDraft: true
        )
      )
    }
    return states
  }
}
