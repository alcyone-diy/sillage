//
//  RouteDetailViewModel.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation
import Observation
import OSLog

/// Local logic of the route detail screen: name editing/validation, visibility and deletion.
/// The route itself is always read live from `RouteService` so the screen reflects waypoint-driven updates.
@MainActor
@Observable
public final class RouteDetailViewModel {
  public let routeID: String
  public var nameDraft: String
  public var activeError: (any Error)?

  private let routeService: RouteService

  public var route: Route? {
    routeService.route(id: routeID)
  }

  /// Pure initializer: only reads in-memory state, no I/O.
  public init(routeID: String, routeService: RouteService) {
    self.routeID = routeID
    self.routeService = routeService
    self.nameDraft = routeService.route(id: routeID)?.name ?? ""
  }

  /// Persists the edited name. An empty/blank name is rejected and the field reverts to the saved name,
  /// so a route can never end up unnamed.
  public func commitName() {
    guard let route else { return }
    let trimmed = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      nameDraft = route.name
      return
    }
    guard trimmed != route.name else {
      nameDraft = trimmed
      return
    }
    nameDraft = trimmed
    let routeID = self.routeID
    // The service (app-lifetime) is captured strongly on purpose: the name is committed when the screen disappears,
    // and the ViewModel may already be deallocated by the time the task starts — a weak `self` would drop the rename.
    let routeService = self.routeService
    Task { [weak self] in
      do {
        try await routeService.renameRoute(id: routeID, to: trimmed)
      } catch {
        self?.activeError = error
      }
    }
  }

  public func setVisibility(_ isVisible: Bool) {
    let routeID = self.routeID
    let routeService = self.routeService
    Task { [weak self] in
      do {
        try await routeService.setRouteVisibility(id: routeID, isVisible: isVisible)
      } catch {
        self?.activeError = error
      }
    }
  }

  /// Deletes the route. Returns `true` on success so the view can pop itself.
  public func deleteRoute() async -> Bool {
    do {
      try await routeService.deleteRoute(id: routeID)
      return true
    } catch {
      Logger.navigation.error("Failed to delete route \(self.routeID, privacy: .public): \(error.localizedDescription, privacy: .public)")
      activeError = error
      return false
    }
  }
}
