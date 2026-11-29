//
//  RouteBuilderViewModel.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation
import CoreLocation
import Observation
import OSLog

/// Drives the on-chart route creation flow: the user aims the crosshair, taps "Add Point", and may undo.
///
/// Why a crosshair + button instead of tapping the chart: a direct tap is unreliable with gloves or in a seaway.
/// The draft lives in memory only and is persisted atomically on `finish()`.
@MainActor
@Observable
public final class RouteBuilderViewModel {

  public enum AddPointOutcome: Equatable, Sendable {
    case added(RoutePoint)
    /// Rejected: the position is the same as the previous point (zero-length leg).
    case duplicateOfLastPoint
    case invalidCoordinate
    /// No session is running, or it is busy saving: the request is ignored, not an error of the position.
    case sessionNotReady
  }

  public private(set) var isActive = false
  public private(set) var points: [RoutePoint] = []
  public private(set) var isSaving = false
  public var saveError: (any Error)?

  public var canUndo: Bool { !points.isEmpty && !isSaving }
  public var canFinish: Bool { points.count >= Route.minimumPointCount && !isSaving }

  /// Total length of the draft, or `nil` until it has at least one leg.
  public var draftDistance: Measurement<UnitLength>? {
    Route.totalDistance(for: points)
  }

  @ObservationIgnored private weak var routeService: RouteService?
  @ObservationIgnored private var onCancel: (@MainActor () -> Void)?
  @ObservationIgnored private var onSaved: (@MainActor (Route) -> Void)?
  @ObservationIgnored private var saveTask: TaskCancellable?

  public init() {}

  // MARK: - Session Lifecycle

  /// Starts a creation session. No-op if one is already running.
  public func start(
    routeService: RouteService,
    onCancel: @escaping @MainActor () -> Void,
    onSaved: @escaping @MainActor (Route) -> Void
  ) {
    guard !isActive else { return }
    self.routeService = routeService
    self.onCancel = onCancel
    self.onSaved = onSaved
    self.points = []
    self.saveError = nil
    self.isSaving = false
    self.isActive = true
  }

  /// Discards the draft and ends the session.
  public func cancel() {
    guard isActive, !isSaving else { return }
    let callback = onCancel
    reset()
    callback?()
  }

  /// Persists the draft as a new route, then ends the session. Errors are published in `saveError`
  /// and the session stays open so no work is lost.
  public func finish() {
    guard isActive, canFinish, let routeService else { return }
    isSaving = true
    let pointsToSave = points
    saveTask = TaskCancellable(Task { [weak self] in
      do {
        let route = try await routeService.createRoute(points: pointsToSave)
        self?.completeSaving(route)
      } catch {
        Logger.navigation.error("Failed to save route: \(error.localizedDescription, privacy: .public)")
        self?.isSaving = false
        self?.saveError = error
      }
    })
  }

  private func completeSaving(_ route: Route) {
    let callback = onSaved
    reset()
    callback?(route)
  }

  private func reset() {
    saveTask?.cancel()
    saveTask = nil
    isActive = false
    isSaving = false
    points = []
    onCancel = nil
    onSaved = nil
    routeService = nil
  }

  // MARK: - Editing

  /// Appends a point at `coordinate`, or — when the crosshair is attached to a waypoint — a point linked to and
  /// positioned exactly on that waypoint.
  @discardableResult
  public func addPoint(
    at coordinate: CLLocationCoordinate2D,
    linkedTo waypoint: Waypoint? = nil
  ) -> AddPointOutcome {
    guard isActive, !isSaving else { return .sessionNotReady }
    guard CLLocationCoordinate2DIsValid(coordinate) else { return .invalidCoordinate }

    let newPoint = waypoint.map { RoutePoint(linkedTo: $0) } ?? RoutePoint(coordinate: coordinate)

    if let last = points.last, last.isSameLocation(as: newPoint) {
      return .duplicateOfLastPoint
    }
    points.append(newPoint)
    return .added(newPoint)
  }

  public func undoLastPoint() {
    guard canUndo else { return }
    points.removeLast()
  }
}
