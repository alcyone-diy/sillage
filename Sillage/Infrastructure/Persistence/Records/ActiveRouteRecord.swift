//
//  ActiveRouteRecord.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation
import CoreLocation
import GRDB

/// GRDB singleton record (`id = 1`) of the progress of the route being sailed.
public struct ActiveRouteRecord: Codable, FetchableRecord, PersistableRecord, Sendable, Equatable {
  public static let databaseTableName = "active_route"
  nonisolated public static let singletonID = 1

  nonisolated private static let plannedOriginMode = "planned"
  nonisolated private static let boatOriginMode = "boat"

  public var id: Int
  public var route_id: String
  public var direction: String
  public var target_index: Int
  public var origin_mode: String
  public var origin_latitude_deg: CLLocationDegrees?
  public var origin_longitude_deg: CLLocationDegrees?
  public var activated_at_unix: Double

  public enum Columns: String, ColumnExpression {
    case id
    case route_id
    case direction
    case target_index
    case origin_mode
    case origin_latitude_deg
    case origin_longitude_deg
    case activated_at_unix
  }

  nonisolated public init(domainModel: ActiveRoute) {
    self.id = Self.singletonID
    self.route_id = domainModel.routeID
    self.direction = domainModel.direction.rawValue
    self.target_index = domainModel.targetIndex
    self.activated_at_unix = domainModel.activatedAt.timeIntervalSince1970
    switch domainModel.origin {
    case .plannedPreviousPoint:
      self.origin_mode = Self.plannedOriginMode
      self.origin_latitude_deg = nil
      self.origin_longitude_deg = nil
    case .boat(let coordinate):
      self.origin_mode = Self.boatOriginMode
      self.origin_latitude_deg = coordinate?.latitude
      self.origin_longitude_deg = coordinate?.longitude
    }
  }

  /// `nil` for a row that does not describe a valid progress (unknown direction or origin mode).
  nonisolated public func toDomain() -> ActiveRoute? {
    guard let direction = RouteDirection(rawValue: direction) else { return nil }
    let origin: ActiveRouteLegOrigin
    switch origin_mode {
    case Self.plannedOriginMode:
      origin = .plannedPreviousPoint
    case Self.boatOriginMode:
      if let latitude = origin_latitude_deg, let longitude = origin_longitude_deg {
        origin = .boat(CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
      } else {
        origin = .boat(nil)
      }
    default:
      return nil
    }
    return ActiveRoute(
      routeID: route_id,
      direction: direction,
      targetIndex: target_index,
      origin: origin,
      activatedAt: Date(timeIntervalSince1970: activated_at_unix)
    )
  }
}
