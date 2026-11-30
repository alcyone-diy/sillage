//
//  ActiveRouteServiceTests.swift
//  Alcyone SillageTests
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Testing
import Foundation
import CoreLocation
import GRDB
@testable import Sillage

@Suite("ActiveRouteService")
@MainActor
struct ActiveRouteServiceTests {

  // Four points on one parallel, 0.1° of longitude (~7.7 km) apart: far beyond the 0.1 nm arrival radius.
  private static let longitudes = [-1.40, -1.30, -1.20, -1.10]

  @MainActor
  private final class Harness {
    final class StateBox { var state: InstrumentState? }
    let box = StateBox()
    let db: DatabaseManager
    let routeService: RouteService
    let navigationService: ActiveNavigationService
    let service: ActiveRouteService
    let continuation: AsyncStream<InstrumentState>.Continuation
    var events: [ActiveRouteEvent] = []
    var eventsTask: Task<Void, Never>?
    final class HeartbeatRecorder { var requests: [Bool] = [] }
    let heartbeat = HeartbeatRecorder()
    var heartbeatRequests: [Bool] { heartbeat.requests }

    init(db: DatabaseManager) async {
      self.db = db
      let (stream, continuation) = AsyncStream<InstrumentState>.makeStream()
      self.continuation = continuation
      let box = self.box
      let heartbeat = self.heartbeat
      routeService = RouteService(databaseManager: db)
      await routeService.start()
      navigationService = ActiveNavigationService(
        databaseManager: db,
        currentInstrumentState: { box.state },
        observeInstrumentState: { AsyncStream { $0.finish() } }
      )
      service = ActiveRouteService(
        databaseManager: db,
        routeService: routeService,
        activeNavigationService: navigationService,
        currentInstrumentState: { box.state },
        observeInstrumentState: { stream },
        setPositioningHeartbeat: { heartbeat.requests.append($0) }
      )
      await service.start()
      let eventStream = service.events
      eventsTask = Task { @MainActor [weak self] in
        for await event in eventStream { self?.events.append(event) }
      }
    }

    func send(_ state: InstrumentState) {
      box.state = state
      continuation.yield(state)
    }
  }

  private static func state(
    longitude: Double,
    latitude: Double = 46.0,
    gps: GPSState = .active,
    cog: Double = 90
  ) -> InstrumentState {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    return InstrumentState(
      coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
      horizontalAccuracy: Measurement(value: 5, unit: .meters),
      smoothedSOG: Measurement(value: 5, unit: .knots),
      smoothedCOG: Measurement(value: cog, unit: .degrees),
      courseState: .active,
      gpsState: gps,
      sensorTimestamp: now,
      systemDate: now
    )
  }

  private func makeRoute(in harness: Harness) async throws -> Route {
    let points = Self.longitudes.map {
      RoutePoint(coordinate: CLLocationCoordinate2D(latitude: 46.0, longitude: $0))
    }
    return try await harness.routeService.createRoute(name: "Coastal", points: points)
  }

  private func waitUntil(timeout: Duration = .seconds(2), _ condition: @MainActor () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
      guard ContinuousClock.now < deadline else {
        Issue.record("Condition not met in time")
        return
      }
      try await Task.sleep(for: .milliseconds(10))
    }
  }

  private func persistedProgress(_ db: DatabaseManager) async throws -> ActiveRoute? {
    try await db.reader.read { db in
      try ActiveRouteRecord.fetchOne(db, key: ActiveRouteRecord.singletonID)?.toDomain()
    }
  }

  // MARK: - Start & persistence

  @Test("Starting a route sets the progress, locks the geometry and persists it")
  func startPersistsAndLocks() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let route = try await makeRoute(in: harness)
    harness.send(Self.state(longitude: -1.45))

    try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 0)
    await harness.service.flushPersistence()

    #expect(harness.service.activeRouteID == route.id)
    #expect(harness.routeService.lockedRouteID == route.id)
    let stored = try await persistedProgress(harness.db)
    #expect(stored?.routeID == route.id)
    #expect(stored?.targetIndex == 0)
  }

  @Test("An active route requests the unfiltered positioning heartbeat and releases it when stopped")
  func routeRequestsPositioningHeartbeat() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let route = try await makeRoute(in: harness)
    harness.send(Self.state(longitude: -1.45))
    #expect(harness.heartbeatRequests.isEmpty)

    try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 0)
    #expect(harness.heartbeatRequests == [true])

    harness.service.stopRoute()
    #expect(harness.heartbeatRequests == [true, false])
  }

  @Test("A cached fix inside the arrival radius flags GPS stale and never advances the route")
  func cachedFixInsideRadiusDoesNotArrive() async throws {
    let db = try DatabaseManager.inMemory()
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let positioning = MockPositioningService()
    let damping = InstrumentDampingService(
      positioningService: positioning,
      clock: ContinuousClock(),
      dateProvider: { now }
    )
    damping.start()
    defer { damping.stop() }

    let routeService = RouteService(databaseManager: db)
    await routeService.start()
    let navigationService = ActiveNavigationService(databaseManager: db, instrumentDampingService: damping)
    let service = ActiveRouteService(
      databaseManager: db,
      routeService: routeService,
      activeNavigationService: navigationService,
      instrumentDampingService: damping
    )
    await service.start()
    defer { service.stop() }

    final class EventBox { var events: [ActiveRouteEvent] = [] }
    let eventBox = EventBox()
    let eventStream = service.events
    let eventsTask = Task { @MainActor in
      for await event in eventStream { eventBox.events.append(event) }
    }
    defer { eventsTask.cancel() }

    func fix(longitude: Double, age: TimeInterval) -> NavigationFix {
      NavigationFix(
        coordinate: CLLocationCoordinate2D(latitude: 46.0, longitude: longitude),
        horizontalAccuracy: Measurement(value: 5, unit: .meters),
        courseOverGround: Measurement(value: 90, unit: .degrees),
        courseOverGroundAccuracy: nil,
        speedOverGround: Measurement(value: 5, unit: .knots),
        speedOverGroundAccuracy: nil,
        timestamp: now.addingTimeInterval(-age)
      )
    }

    let points = Self.longitudes.map {
      RoutePoint(coordinate: CLLocationCoordinate2D(latitude: 46.0, longitude: $0))
    }
    let route = try await routeService.createRoute(name: "Coastal", points: points)

    // Fresh fix ~3.8 km from the first waypoint, then the route starts.
    positioning.yieldLocation(.active(fix(longitude: -1.45, age: 0)))
    try await waitUntil { damping.state?.gpsState == .active }
    try await service.start(routeID: route.id, direction: .forward, startIndex: 0)
    #expect(service.activeRoute?.targetIndex == 0)

    // CoreLocation replays a cached fix, 60 s old, that sits right on the waypoint.
    positioning.yieldLocation(.active(fix(longitude: -1.4001, age: 60)))
    try await waitUntil { damping.state?.gpsState == .stale }
    try await Task.sleep(for: .milliseconds(100))

    #expect(service.activeRoute?.targetIndex == 0)
    #expect(eventBox.events.isEmpty)
    #expect(service.metrics == .empty)

    // Control: the very same position, delivered fresh, does arrive (the test would otherwise prove nothing).
    positioning.yieldLocation(.active(fix(longitude: -1.4001, age: 0)))
    try await waitUntil { service.activeRoute?.targetIndex == 1 }
    #expect(service.activeRoute?.targetIndex == 1)
  }

  @Test("A route deleted or shortened while a Go To is being cancelled is not started")
  func startRevalidatesAfterCancellingGoTo() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let route = try await makeRoute(in: harness)
    let waypointService = WaypointService(databaseManager: harness.db)
    let waypoint = Waypoint(id: "wpt-1", name: "Phare", coordinate: CLLocationCoordinate2D(latitude: 46.1, longitude: -1.3))
    try await waypointService.saveWaypoint(waypoint)
    try await harness.navigationService.setDestination(waypointID: waypoint.id)

    // Deleting the route while `start` is suspended on the Go To cancellation.
    let start = Task { try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 0) }
    try await harness.routeService.deleteRoute(id: route.id)

    var failure: ActiveRouteError?
    do { try await start.value } catch { failure = error as? ActiveRouteError }
    // Depending on scheduling the deletion lands before or during the cancellation; either way no route may be left active.
    if failure == nil {
      try await waitUntil { harness.service.activeRoute == nil }
    }
    #expect(harness.service.activeRoute == nil)
    #expect(harness.routeService.lockedRouteID == nil)
  }

  @Test("Starting an unknown route or an out-of-range point is refused")
  func startValidation() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let route = try await makeRoute(in: harness)

    await #expect(throws: ActiveRouteError.routeNotFound) {
      try await harness.service.start(routeID: "missing", direction: .forward, startIndex: 0)
    }
    await #expect(throws: ActiveRouteError.invalidStartIndex) {
      try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 4)
    }
    #expect(harness.service.activeRoute == nil)
  }

  @Test("The progress survives a restart, including a locked direct-leg origin")
  func restartRestoresProgress() async throws {
    let db = try DatabaseManager.inMemory()
    let harness = await Harness(db: db)
    let route = try await makeRoute(in: harness)
    harness.send(Self.state(longitude: -1.45))
    try await harness.service.start(routeID: route.id, direction: .backward, startIndex: 1)
    let origin = CLLocationCoordinate2D(latitude: 46.0, longitude: -1.45)
    try await waitUntil { harness.service.activeRoute?.origin == .boat(origin) }
    await harness.service.flushPersistence()

    let restarted = await Harness(db: db)
    #expect(restarted.service.activeRoute?.routeID == route.id)
    #expect(restarted.service.activeRoute?.direction == .backward)
    #expect(restarted.service.activeRoute?.targetIndex == 1)
    #expect(restarted.service.activeRoute?.origin == .boat(origin))
    #expect(restarted.routeService.lockedRouteID == route.id)
  }

  @Test("A persisted progress that no longer matches its route is discarded at startup")
  func danglingProgressIsDiscarded() async throws {
    let db = try DatabaseManager.inMemory()
    let setup = await Harness(db: db)
    let route = try await makeRoute(in: setup)
    // A target index beyond the route's points, as left by a route shortened while the app was not running.
    try await db.write { [routeID = route.id] db in
      try db.execute(
        sql: """
          INSERT INTO active_route (id, route_id, direction, target_index, origin_mode, activated_at_unix)
          VALUES (1, ?, 'forward', 99, 'planned', 0)
          """,
        arguments: [routeID]
      )
    }

    let harness = await Harness(db: db)
    await harness.service.flushPersistence()
    #expect(harness.service.activeRoute == nil)
    #expect(harness.routeService.lockedRouteID == nil)
    #expect(try await persistedProgress(db) == nil)
  }

  // MARK: - Auto-advance

  @Test("Reaching a waypoint advances to the next one, alerts, and measures XTE on the planned line")
  func autoAdvance() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let route = try await makeRoute(in: harness)
    harness.send(Self.state(longitude: -1.45))
    try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 0)

    // ~77 m from the first point: inside the 0.1 nm radius.
    harness.send(Self.state(longitude: -1.401))
    try await waitUntil { harness.service.activeRoute?.targetIndex == 1 }

    #expect(harness.service.activeRoute?.origin == .plannedPreviousPoint)
    try await waitUntil { !harness.events.isEmpty }
    guard case .waypointReached(_, let reachedPosition, _, let nextPosition, let count) = harness.events.first else {
      Issue.record("Expected a waypointReached event")
      return
    }
    #expect(reachedPosition == 1)
    #expect(nextPosition == 2)
    #expect(count == 4)

    // The boat is north of the planned line: XTE is measured against point 1 → point 2, not against the boat origin.
    harness.send(Self.state(longitude: -1.35, latitude: 46.01))
    try await waitUntil { abs(harness.service.crossTrackError?.converted(to: .meters).value ?? 0) > 500 }
    let xte = try #require(harness.service.crossTrackError?.converted(to: .meters).value)
    #expect(abs(abs(xte) - 1_111) < 60)
  }

  @Test("A degraded GPS never advances the route")
  func degradedGPSDoesNotAdvance() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let route = try await makeRoute(in: harness)
    harness.send(Self.state(longitude: -1.45))
    try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 0)

    harness.send(Self.state(longitude: -1.401, gps: .degraded))
    try await waitUntil { harness.service.rangeToWaypoint != nil }
    #expect(harness.service.activeRoute?.targetIndex == 0)

    harness.send(Self.state(longitude: -1.401, gps: .stale))
    try await waitUntil { harness.service.rangeToWaypoint == nil }
    #expect(harness.service.activeRoute?.targetIndex == 0)
    #expect(harness.events.isEmpty)
  }

  @Test("Reaching the last waypoint finishes the route: alert, no longer active, unlocked and unpersisted")
  func completion() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let route = try await makeRoute(in: harness)
    harness.send(Self.state(longitude: -1.15))
    try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 3)

    harness.send(Self.state(longitude: -1.101))
    try await waitUntil { harness.service.activeRoute == nil }
    await harness.service.flushPersistence()

    try await waitUntil { !harness.events.isEmpty }
    #expect(harness.events == [.routeCompleted(routeName: "Coastal")])
    #expect(harness.routeService.lockedRouteID == nil)
    #expect(harness.service.metrics == .empty)
    #expect(try await persistedProgress(harness.db) == nil)
  }

  // MARK: - Manual commands

  @Test("Next, previous, direct to and reverse move the target without alerting")
  func manualCommands() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let route = try await makeRoute(in: harness)
    harness.send(Self.state(longitude: -1.45))
    try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 0)

    #expect(harness.service.nextWaypoint())
    #expect(harness.service.activeRoute?.targetIndex == 1)
    #expect(harness.service.directTo(index: 3))
    #expect(harness.service.activeRoute?.targetIndex == 3)
    #expect(!harness.service.nextWaypoint())
    #expect(harness.service.previousWaypoint())
    #expect(harness.service.activeRoute?.targetIndex == 2)
    #expect(!harness.service.directTo(index: 9))

    #expect(harness.service.reverse())
    #expect(harness.service.activeRoute?.direction == .backward)
    #expect(harness.service.resolved?.target.id == route.points[1].id)

    harness.service.stopRoute()
    #expect(harness.service.activeRoute == nil)
    #expect(!harness.service.nextWaypoint())
    #expect(harness.events.isEmpty)
  }

  // MARK: - Exclusivity & lock

  @Test("Starting a route cancels the Go To, and a Go To cannot replace the route being sailed")
  func onlyOneNavigationAtATime() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let route = try await makeRoute(in: harness)
    let waypointService = WaypointService(databaseManager: harness.db)
    let waypoint = Waypoint(id: "wpt-1", name: "Phare", coordinate: CLLocationCoordinate2D(latitude: 46.1, longitude: -1.3))
    try await waypointService.saveWaypoint(waypoint)

    try await harness.navigationService.setDestination(waypointID: waypoint.id)
    #expect(harness.navigationService.activeLeg != nil)

    try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 0)
    #expect(harness.navigationService.activeLeg == nil)
    #expect(harness.service.activeRoute != nil)

    await #expect(throws: ActiveNavigationError.routeInProgress) {
      try await harness.navigationService.setDestination(waypointID: waypoint.id)
    }
    #expect(harness.service.activeRoute != nil)
    #expect(harness.navigationService.activeLeg == nil)

    harness.service.stopRoute()
    try await harness.navigationService.setDestination(waypointID: waypoint.id)
    #expect(harness.navigationService.activeLeg != nil)
  }

  @Test("The active route cannot be edited or deleted until it is stopped")
  func geometryIsLockedWhileActive() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let route = try await makeRoute(in: harness)
    try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 0)

    await #expect(throws: RouteError.routeIsActive) {
      try await harness.routeService.replacePoints(routeID: route.id, with: route.points.reversed())
    }
    await #expect(throws: RouteError.routeIsActive) {
      try await harness.routeService.insertPoint(
        at: CLLocationCoordinate2D(latitude: 46.05, longitude: -1.35), index: 1, inRoute: route.id
      )
    }
    await #expect(throws: RouteError.routeIsActive) {
      try await harness.routeService.deleteRoute(id: route.id)
    }
    // Renaming is not a geometry edit.
    try await harness.routeService.renameRoute(id: route.id, to: "Renamed")

    harness.service.stopRoute()
    try await harness.routeService.replacePoints(routeID: route.id, with: route.points.reversed())
  }

  @Test("A waypoint of the route being sailed is reported as in use until the route is stopped")
  func waypointInActiveRoute() async throws {
    let harness = await Harness(db: try DatabaseManager.inMemory())
    let waypointService = WaypointService(databaseManager: harness.db)
    let waypoint = Waypoint(id: "wpt-1", name: "Phare", coordinate: CLLocationCoordinate2D(latitude: 46.0, longitude: -1.3))
    try await waypointService.saveWaypoint(waypoint)
    let route = try await harness.routeService.createRoute(name: "Linked", points: [
      RoutePoint(coordinate: CLLocationCoordinate2D(latitude: 46.0, longitude: -1.4)),
      RoutePoint(linkedTo: waypoint)
    ])

    #expect(!harness.routeService.isWaypointInLockedRoute(waypoint.id))
    try await harness.service.start(routeID: route.id, direction: .forward, startIndex: 0)
    #expect(harness.routeService.isWaypointInLockedRoute(waypoint.id))
    #expect(!harness.routeService.isWaypointInLockedRoute("other"))
    harness.service.stopRoute()
    #expect(!harness.routeService.isWaypointInLockedRoute(waypoint.id))
  }
}
