//
//  RouteService.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation
import GRDB
import Observation
import OSLog

/// Domain orchestrator owning the saved routes (CRUD + live observation of the `route` / `route_point` tables).
///
/// Pure initializer: call `start()` during `AppEnvironment.bootstrap()` to hydrate state and begin observing.
@MainActor
@Observable
public final class RouteService {

  public private(set) var currentRoutes: [Route] = []

  private let databaseManager: DatabaseManager
  @ObservationIgnored private let dateProvider: @Sendable () -> Date
  @ObservationIgnored private var observationTask: TaskCancellable?
  @ObservationIgnored private var isStarted = false

  public init(
    databaseManager: DatabaseManager,
    dateProvider: @escaping @Sendable () -> Date = { Date() }
  ) {
    self.databaseManager = databaseManager
    self.dateProvider = dateProvider
  }

  // MARK: - Lifecycle

  /// Hydrates `currentRoutes` from SQLite, then keeps it in sync with any change on routes, points or linked waypoints.
  ///
  /// Returns once the observation has delivered its first value (rather than doing a separate read): this guarantees
  /// no stale "initial" emission can land after a later write and overwrite fresher state.
  public func start() async {
    guard !isStarted else { return }
    isStarted = true

    let observation = ValueObservation.tracking { db in
      try RouteRecord.fetchDomainRoutes(db)
    }
    let reader = databaseManager.reader
    let (firstValueSignal, firstValueContinuation) = AsyncStream.makeStream(of: Void.self)

    observationTask = TaskCancellable(Task { [weak self] in
      // Always release `start()`, even if the observation fails or is cancelled before its first value.
      defer { firstValueContinuation.finish() }
      do {
        for try await routes in observation.values(in: reader) {
          guard !Task.isCancelled else { break }
          self?.currentRoutes = routes
          firstValueContinuation.finish()
        }
      } catch is CancellationError {
        return
      } catch {
        Logger.database.error("Route observation failed: \(error.localizedDescription, privacy: .public)")
      }
    })

    for await _ in firstValueSignal { }
  }

  public func stop() {
    observationTask?.cancel()
    observationTask = nil
    isStarted = false
  }

  // MARK: - Queries

  public func route(id: String) -> Route? {
    currentRoutes.first { $0.id == id }
  }

  /// Next free default name ("Route 1", "Route 2", …), never reusing a number that already exists.
  public func nextDefaultName() -> String {
    let baseName = String(localized: "Route")
    var highest = 0
    for route in currentRoutes {
      guard route.name.hasPrefix("\(baseName) "),
            let number = Int(route.name.dropFirst(baseName.count + 1)) else { continue }
      highest = max(highest, number)
    }
    return "\(baseName) \(max(currentRoutes.count, highest) + 1)"
  }

  // MARK: - Commands

  /// Validates and persists a new route atomically (header + ordered points).
  ///
  /// - Throws: `RouteError` when the points violate the route invariants, or a `GRDB.DatabaseError` on I/O failure.
  @discardableResult
  public func createRoute(name: String? = nil, points: [RoutePoint]) async throws -> Route {
    try Route.validate(points: points)

    let now = dateProvider()
    let route = Route(
      name: Self.trimmedNonEmpty(name) ?? nextDefaultName(),
      points: points,
      createdAt: now
    )
    try await databaseManager.write { db in
      try RouteRecord.insert(route, in: db)
    }
    // Reflect immediately; the GRDB observation will confirm with the same data.
    currentRoutes.insert(route, at: 0)
    Logger.database.info("Created route \(route.id, privacy: .public) with \(route.points.count, privacy: .public) points")
    return route
  }

  public func renameRoute(id: String, to name: String) async throws {
    guard let newName = Self.trimmedNonEmpty(name) else { return }
    let now = dateProvider()
    try await updateHeader(id: id) { record in
      record.name = newName
      record.updated_at_unix = now.timeIntervalSince1970
    }
  }

  public func setRouteVisibility(id: String, isVisible: Bool) async throws {
    try await updateHeader(id: id) { record in
      record.is_visible = isVisible
    }
  }

  public func deleteRoute(id: String) async throws {
    let deleted = try await databaseManager.write { db in
      try RouteRecord.deleteOne(db, key: id)
    }
    guard deleted else { throw RouteError.notFound }
    currentRoutes.removeAll { $0.id == id }
    Logger.database.info("Deleted route \(id, privacy: .public)")
  }

  // MARK: - Private

  private func updateHeader(
    id: String,
    mutation: @escaping @Sendable (inout RouteRecord) -> Void
  ) async throws {
    let updated = try await databaseManager.write { db -> Route? in
      guard var record = try RouteRecord.fetchOne(db, key: id) else { return nil }
      mutation(&record)
      try record.update(db)
      return try RouteRecord.fetchDomainRoute(db, id: id)
    }
    guard let updated else { throw RouteError.notFound }
    if let index = currentRoutes.firstIndex(where: { $0.id == id }) {
      currentRoutes[index] = updated
      // Same order as the SQL query: a rename bumps `updatedAt`, so the optimistic copy must move to the top
      // right away instead of jumping there when the GRDB observation catches up.
      currentRoutes.sort { lhs, rhs in
        if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
        return lhs.createdAt > rhs.createdAt
      }
    }
  }

  private static func trimmedNonEmpty(_ value: String?) -> String? {
    guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
      return nil
    }
    return trimmed
  }
}
