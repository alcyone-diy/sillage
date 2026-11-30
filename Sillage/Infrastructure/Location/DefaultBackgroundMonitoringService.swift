//
//  DefaultBackgroundMonitoringService.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-08-02.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation
import OSLog

@MainActor
final class DefaultBackgroundMonitoringService: BackgroundMonitoringService {
  private let positioningService: PositioningService
  private var activeSessions: [UUID: SessionState] = [:]

  private struct SessionState {
    let ownerIdentifier: String
    let backgroundLocationToken: any BackgroundLocationToken
    let locationUpdateToken: any LocationUpdateToken
  }

  init(positioningService: PositioningService) {
    self.positioningService = positioningService
  }

  func startMonitoring(
    ownerIdentifier: String,
    distanceFilter: PositioningDistanceFilter
  ) -> any BackgroundMonitoringToken {
    let tokenID = UUID()
    let bgToken = positioningService.requestBackgroundLocation()
    let updateToken = positioningService.requestLocationUpdates()
    positioningService.requestDistanceFilter(distanceFilter, for: ownerIdentifier)
    
    activeSessions[tokenID] = SessionState(
      ownerIdentifier: ownerIdentifier,
      backgroundLocationToken: bgToken,
      locationUpdateToken: updateToken
    )
    
    return MonitoringToken(
      id: tokenID,
      onUpdate: { [weak self] id, filter in
        self?.updateFilter(id: id, filter: filter)
      },
      onDeinit: { @Sendable [weak self] id in
        guard let self = self else { return }
        Task { @MainActor in
          self.invalidateToken(id: id)
        }
      }
    )
  }

  private func updateFilter(id: UUID, filter: PositioningDistanceFilter) {
    guard let session = activeSessions[id] else { return }
    positioningService.requestDistanceFilter(filter, for: session.ownerIdentifier)
  }

  private func invalidateToken(id: UUID) {
    guard let session = activeSessions.removeValue(forKey: id) else { return }
    
    session.backgroundLocationToken.invalidate()
    session.locationUpdateToken.invalidate()
    positioningService.removeDistanceFilter(for: session.ownerIdentifier)
  }
}

@MainActor
private final class MonitoringToken: BackgroundMonitoringToken {
  private let id: UUID
  private let onUpdate: @MainActor (UUID, PositioningDistanceFilter) -> Void
  private let onDeinit: @Sendable (UUID) -> Void
  private var isInvalidated = false

  init(
    id: UUID,
    onUpdate: @escaping @MainActor (UUID, PositioningDistanceFilter) -> Void,
    onDeinit: @escaping @Sendable (UUID) -> Void
  ) {
    self.id = id
    self.onUpdate = onUpdate
    self.onDeinit = onDeinit
  }

  func update(distanceFilter: PositioningDistanceFilter) {
    guard !isInvalidated else { return }
    onUpdate(id, distanceFilter)
  }

  func invalidate() {
    guard !isInvalidated else { return }
    isInvalidated = true
    onDeinit(id)
  }

  nonisolated deinit {
    onDeinit(id)
  }
}
