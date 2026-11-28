//
//  RouteServiceTests.swift
//  Alcyone SillageTests
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import CoreLocation
import Foundation
import GRDB
import Testing
@testable import Sillage

@MainActor
@Suite("Route Service & Persistence Tests")
struct RouteServiceTests {

  private static let laRochelle = CLLocationCoordinate2D(latitude: 46.1591, longitude: -1.1520)
  private static let ileDeRe = CLLocationCoordinate2D(latitude: 46.2031, longitude: -1.3670)
  private static let oleron = CLLocationCoordinate2D(latitude: 45.9325, longitude: -1.3090)

  private func makeSUT() async throws -> (service: RouteService, waypoints: WaypointService, db: DatabaseManager) {
    let db = try DatabaseManager.inMemory()
    let service = RouteService(databaseManager: db)
    await service.start()
    return (service, WaypointService(databaseManager: db), db)
  }

  /// Point IDs are global primary keys, so each route needs its own fresh set.
  private func threePoints() -> [RoutePoint] {
    [
      RoutePoint(coordinate: Self.laRochelle),
      RoutePoint(coordinate: Self.ileDeRe),
      RoutePoint(coordinate: Self.oleron)
    ]
  }

  // MARK: - Create

  @Test("Creating a route persists it with its points in order and survives a re-read")
  func createPersistsOrderedPoints() async throws {
    let (service, _, db) = try await makeSUT()

    let points = [
      RoutePoint(id: "p1", coordinate: Self.laRochelle),
      RoutePoint(id: "p2", coordinate: Self.ileDeRe),
      RoutePoint(id: "p3", coordinate: Self.oleron)
    ]
    let route = try await service.createRoute(name: "  Tour de l'île  ", points: points)
    #expect(route.name == "Tour de l'île")
    #expect(service.currentRoutes.map(\.id) == [route.id])

    let fetched = try await db.reader.read { db in
      try RouteRecord.fetchDomainRoute(db, id: route.id)
    }
    let stored = try #require(fetched)
    #expect(stored.points.map(\.id) == ["p1", "p2", "p3"])
    #expect(stored.points[1].coordinate == Self.ileDeRe)
    #expect(stored.isVisible)
  }

  @Test("A route with fewer than 2 points is rejected and nothing is stored")
  func createRejectsTooFewPoints() async throws {
    let (service, _, db) = try await makeSUT()
    let singlePoint = [RoutePoint(coordinate: Self.laRochelle)]

    await #expect(throws: RouteError.tooFewPoints) {
      try await service.createRoute(points: singlePoint)
    }

    let count = try await db.reader.read { try RouteRecord.fetchCount($0) }
    #expect(count == 0)
    #expect(service.currentRoutes.isEmpty)
  }

  @Test("Default names increment and never reuse an existing number")
  func defaultNamesIncrement() async throws {
    let (service, _, _) = try await makeSUT()
    let first = try await service.createRoute(points: threePoints())
    let second = try await service.createRoute(points: threePoints())
    #expect(first.name.hasSuffix("1"))
    #expect(second.name.hasSuffix("2"))

    try await service.deleteRoute(id: first.id)
    let third = try await service.createRoute(points: threePoints())
    #expect(third.name.hasSuffix("3"))
  }

  // MARK: - Update & delete

  @Test("Rename trims the name and ignores a blank one")
  func renameTrimsAndRejectsBlank() async throws {
    let (service, _, _) = try await makeSUT()
    let route = try await service.createRoute(name: "Original", points: threePoints())

    try await service.renameRoute(id: route.id, to: "  Renamed  ")
    #expect(service.route(id: route.id)?.name == "Renamed")

    try await service.renameRoute(id: route.id, to: "   ")
    #expect(service.route(id: route.id)?.name == "Renamed")
  }

  @Test("Visibility toggle is persisted")
  func visibilityIsPersisted() async throws {
    let (service, _, db) = try await makeSUT()
    let route = try await service.createRoute(points: threePoints())

    try await service.setRouteVisibility(id: route.id, isVisible: false)

    let stored = try await db.reader.read { try RouteRecord.fetchDomainRoute($0, id: route.id) }
    #expect(stored?.isVisible == false)
    #expect(service.route(id: route.id)?.isVisible == false)
  }

  @Test("Deleting a route removes its points; deleting an unknown route throws notFound")
  func deleteCascadesToPoints() async throws {
    let (service, _, db) = try await makeSUT()
    let route = try await service.createRoute(points: threePoints())

    try await service.deleteRoute(id: route.id)

    let pointCount = try await db.reader.read { try RoutePointRecord.fetchCount($0) }
    #expect(pointCount == 0)
    #expect(service.currentRoutes.isEmpty)

    await #expect(throws: RouteError.notFound) {
      try await service.deleteRoute(id: route.id)
    }
  }

  @Test("Renaming an older route moves it to the top immediately, like the SQL ordering")
  func renameReordersImmediately() async throws {
    let db = try DatabaseManager.inMemory()
    let clock = TestClock()
    let service = RouteService(databaseManager: db, dateProvider: { clock.now() })
    await service.start()

    clock.advance()
    let older = try await service.createRoute(name: "Older", points: threePoints())
    clock.advance()
    let newer = try await service.createRoute(name: "Newer", points: threePoints())
    #expect(service.currentRoutes.map(\.id) == [newer.id, older.id])

    clock.advance()
    try await service.renameRoute(id: older.id, to: "Older (renamed)")

    #expect(service.currentRoutes.map(\.id) == [older.id, newer.id])
  }

  // MARK: - Waypoint link semantics

  @Test("Deleting a linked waypoint detaches the point but keeps its position and name (route never breaks)")
  func deletingWaypointDetachesPoint() async throws {
    let (service, waypoints, db) = try await makeSUT()
    let waypoint = Waypoint(id: "wpt-1", name: "Bouée Nord", coordinate: Self.ileDeRe)
    try await waypoints.saveWaypoint(waypoint)

    let route = try await service.createRoute(points: [
      RoutePoint(id: "p1", coordinate: Self.laRochelle),
      RoutePoint(linkedTo: waypoint, id: "p2")
    ])

    try await waypoints.deleteWaypoint(id: "wpt-1")

    // The live state (GRDB observation) must reflect the detachment too, not only SQLite.
    try await waitUntil { service.route(id: route.id)?.points.last?.waypointID == nil }
    #expect(service.route(id: route.id)?.points.last?.name == "Bouée Nord")
    #expect(service.route(id: route.id)?.points.last?.coordinate == Self.ileDeRe)

    let stored = try await db.reader.read { try RouteRecord.fetchDomainRoute($0, id: route.id) }
    let detached = try #require(stored?.points.last)
    #expect(stored?.points.count == 2)
    #expect(detached.waypointID == nil)
    #expect(detached.name == "Bouée Nord")
    #expect(detached.coordinate == Self.ileDeRe)
  }

  @Test("Saving a moved/renamed waypoint updates the route points linked to it, and only those")
  func movingWaypointUpdatesLinkedPoints() async throws {
    let (service, waypoints, db) = try await makeSUT()
    let waypoint = Waypoint(id: "wpt-1", name: "Bouée Nord", coordinate: Self.ileDeRe)
    try await waypoints.saveWaypoint(waypoint)

    let route = try await service.createRoute(points: [
      RoutePoint(id: "free", coordinate: Self.laRochelle),
      RoutePoint(linkedTo: waypoint, id: "linked")
    ])

    let moved = Waypoint(id: "wpt-1", name: "Bouée Nord (déplacée)", coordinate: Self.oleron)
    try await waypoints.saveWaypoint(moved)

    // The live state (GRDB observation) must follow the moved waypoint too, not only SQLite.
    try await waitUntil { service.route(id: route.id)?.points.last?.coordinate == Self.oleron }
    #expect(service.route(id: route.id)?.points.last?.name == "Bouée Nord (déplacée)")
    #expect(service.route(id: route.id)?.points.first?.coordinate == Self.laRochelle)

    let stored = try await db.reader.read { try RouteRecord.fetchDomainRoute($0, id: route.id) }
    let points = try #require(stored?.points)
    #expect(points[0].coordinate == Self.laRochelle)
    #expect(points[0].name == nil)
    #expect(points[1].coordinate == Self.oleron)
    #expect(points[1].name == "Bouée Nord (déplacée)")
    #expect(points[1].waypointID == "wpt-1")
  }

  // MARK: - Schema constraints

  @Test("route_point rejects out-of-range coordinates and duplicate sort orders")
  func schemaConstraints() async throws {
    let (service, _, db) = try await makeSUT()
    let route = try await service.createRoute(points: [
      RoutePoint(id: "p1", coordinate: Self.laRochelle),
      RoutePoint(id: "p2", coordinate: Self.ileDeRe)
    ])
    let routeID = route.id
    let duplicate = RoutePoint(id: "dup", coordinate: Self.oleron)

    await #expect(throws: GRDB.DatabaseError.self) {
      try await db.write { db in
        try db.execute(sql: "UPDATE route_point SET latitude_deg = 123.0 WHERE id = 'p1'")
      }
    }
    await #expect(throws: GRDB.DatabaseError.self) {
      try await db.write { db in
        try RoutePointRecord(domainModel: duplicate, routeID: routeID, sortOrder: 0).insert(db)
      }
    }
  }

  // MARK: - Helpers

  private func waitUntil(timeout: Duration = .seconds(2), _ condition: @MainActor () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
      guard ContinuousClock.now < deadline else {
        Issue.record("Timed out waiting for the live route state to update")
        return
      }
      try await Task.sleep(for: .milliseconds(10))
    }
  }

  /// Deterministic, thread-safe test clock (the service's date provider is `@Sendable`).
  private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var seconds: TimeInterval = 1_700_000_000

    func now() -> Date {
      lock.lock(); defer { lock.unlock() }
      return Date(timeIntervalSince1970: seconds)
    }

    func advance() {
      lock.lock(); defer { lock.unlock() }
      seconds += 10
    }
  }
}
