//
//  RouteRecord.swift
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

/// GRDB persistence model for a `Route` header (`route` table).
public struct RouteRecord: Codable, FetchableRecord, PersistableRecord, Sendable, Equatable {
  public static let databaseTableName = "route"

  public var id: String
  public var name: String
  public var color_hex: String?
  public var is_visible: Bool
  public var created_at_unix: Double
  public var updated_at_unix: Double

  public enum Columns: String, ColumnExpression {
    case id
    case name
    case color_hex
    case is_visible
    case created_at_unix
    case updated_at_unix
  }

  nonisolated public init(domainModel: Route) {
    self.id = domainModel.id
    self.name = domainModel.name
    self.color_hex = domainModel.colorHex
    self.is_visible = domainModel.isVisible
    self.created_at_unix = domainModel.createdAt.timeIntervalSince1970
    self.updated_at_unix = domainModel.updatedAt.timeIntervalSince1970
  }
}

/// GRDB persistence model for an ordered `RoutePoint` (`route_point` table).
/// `waypoint_id` is `ON DELETE SET NULL` so deleting a waypoint never breaks a route.
public struct RoutePointRecord: Codable, FetchableRecord, PersistableRecord, Sendable, Equatable {
  public static let databaseTableName = "route_point"

  public var id: String
  public var route_id: String
  public var sort_order: Int
  public var name: String?
  public var latitude_deg: CLLocationDegrees
  public var longitude_deg: CLLocationDegrees
  public var waypoint_id: String?

  public enum Columns: String, ColumnExpression {
    case id
    case route_id
    case sort_order
    case name
    case latitude_deg
    case longitude_deg
    case waypoint_id
  }

  nonisolated public init(domainModel: RoutePoint, routeID: String, sortOrder: Int) {
    self.id = domainModel.id
    self.route_id = routeID
    self.sort_order = sortOrder
    self.name = domainModel.name
    self.latitude_deg = domainModel.coordinate.latitude
    self.longitude_deg = domainModel.coordinate.longitude
    self.waypoint_id = domainModel.waypointID
  }

  nonisolated public func toDomain() -> RoutePoint {
    RoutePoint(
      id: id,
      name: name,
      coordinate: CLLocationCoordinate2D(latitude: latitude_deg, longitude: longitude_deg),
      waypointID: waypoint_id
    )
  }
}

// MARK: - Domain Mapping & Queries

extension RouteRecord {
  nonisolated public func toDomain(points: [RoutePoint]) -> Route {
    Route(
      id: id,
      name: name,
      colorHex: color_hex,
      isVisible: is_visible,
      points: points,
      createdAt: Date(timeIntervalSince1970: created_at_unix),
      updatedAt: Date(timeIntervalSince1970: updated_at_unix)
    )
  }

  /// Fetches every route with its ordered points, most recently updated first.
  nonisolated public static func fetchDomainRoutes(_ db: Database) throws -> [Route] {
    let headers = try RouteRecord
      .order(Columns.updated_at_unix.desc, Columns.created_at_unix.desc)
      .fetchAll(db)
    let pointRecords = try RoutePointRecord
      .order(RoutePointRecord.Columns.route_id, RoutePointRecord.Columns.sort_order)
      .fetchAll(db)
    let pointsByRoute = Dictionary(grouping: pointRecords, by: \.route_id)
    return headers.map { header in
      header.toDomain(points: (pointsByRoute[header.id] ?? []).map { $0.toDomain() })
    }
  }

  /// Fetches a single route with its ordered points.
  nonisolated public static func fetchDomainRoute(_ db: Database, id: String) throws -> Route? {
    guard let header = try RouteRecord.fetchOne(db, key: id) else { return nil }
    let points = try RoutePointRecord
      .filter(RoutePointRecord.Columns.route_id == id)
      .order(RoutePointRecord.Columns.sort_order)
      .fetchAll(db)
      .map { $0.toDomain() }
    return header.toDomain(points: points)
  }

  /// Inserts a full route (header + ordered points) inside the caller's transaction.
  nonisolated public static func insert(_ route: Route, in db: Database) throws {
    try RouteRecord(domainModel: route).insert(db)
    for (index, point) in route.points.enumerated() {
      try RoutePointRecord(domainModel: point, routeID: route.id, sortOrder: index).insert(db)
    }
  }
}
