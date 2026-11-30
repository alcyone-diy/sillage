//
//  DefaultBackgroundMonitoringServiceTests.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-08-02.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import XCTest
import CoreLocation
import os
@testable import Sillage

@MainActor
final class DefaultBackgroundMonitoringServiceTests: XCTestCase {

  private final class MockLocationUpdateToken: LocationUpdateToken {
    var invalidateCallCount = 0
    func invalidate() { invalidateCallCount += 1 }
  }

  private final class MockBackgroundLocationToken: BackgroundLocationToken {
    var invalidateCallCount = 0
    func invalidate() { invalidateCallCount += 1 }
  }

  private final class MockPositioningService: PositioningService {
    var currentAuthorizationStatus: CLAuthorizationStatus = .authorizedAlways
    var locationContinuation: AsyncStream<PositioningState>.Continuation?
    var locationUpdates: AsyncStream<PositioningState>
    var authorizationStatusStream: AsyncStream<CLAuthorizationStatus>
    var currentDistanceFilter: PositioningDistanceFilter = .distance(Measurement(value: 10, unit: .meters))
    var lastKnownLocation: NavigationFix?

    var requestLocationUpdatesCallCount = 0
    var requestBackgroundLocationCallCount = 0
    var lastUpdateToken: MockLocationUpdateToken?
    var lastBackgroundToken: MockBackgroundLocationToken?

    init() {
      let (locStream, locCont) = AsyncStream.makeStream(of: PositioningState.self)
      self.locationUpdates = locStream
      self.locationContinuation = locCont

      let (authStream, _) = AsyncStream.makeStream(of: CLAuthorizationStatus.self)
      self.authorizationStatusStream = authStream
    }

    func requestAuthorization() {}
    var requestedFilters: [String: PositioningDistanceFilter] = [:]
    func requestDistanceFilter(_ filter: PositioningDistanceFilter, for identifier: String) {
      requestedFilters[identifier] = filter
    }
    func removeDistanceFilter(for identifier: String) {
      requestedFilters.removeValue(forKey: identifier)
    }

    func requestBackgroundLocation() -> any BackgroundLocationToken {
      requestBackgroundLocationCallCount += 1
      let token = MockBackgroundLocationToken()
      lastBackgroundToken = token
      return token
    }

    func requestLocationUpdates() -> any LocationUpdateToken {
      requestLocationUpdatesCallCount += 1
      let token = MockLocationUpdateToken()
      lastUpdateToken = token
      return token
    }
  }

  func testStartMonitoring_requestsTokens() async throws {
    let mockPositioning = MockPositioningService()
    let service = DefaultBackgroundMonitoringService(positioningService: mockPositioning)

    // Act
    let token = service.startMonitoring(
      ownerIdentifier: "test",
      distanceFilter: .distance(Measurement(value: 1, unit: .meters))
    )

    // Assert
    XCTAssertEqual(mockPositioning.requestBackgroundLocationCallCount, 1)
    XCTAssertEqual(mockPositioning.requestLocationUpdatesCallCount, 1)
    XCTAssertNotNil(token)

    // Invalidate
    token.invalidate()

    // Wait for the async task inside invalidateToken to finish
    try await waitFor {
      mockPositioning.lastBackgroundToken?.invalidateCallCount == 1 &&
      mockPositioning.lastUpdateToken?.invalidateCallCount == 1
    }

    // Assert Cleanup
    XCTAssertEqual(mockPositioning.lastBackgroundToken?.invalidateCallCount, 1)
    XCTAssertEqual(mockPositioning.lastUpdateToken?.invalidateCallCount, 1)
  }

  func testUpdateDistanceFilter_replacesOwnerRequestAndIsReleasedOnInvalidate() async throws {
    let mockPositioning = MockPositioningService()
    let service = DefaultBackgroundMonitoringService(positioningService: mockPositioning)

    let token = service.startMonitoring(
      ownerIdentifier: "AnchorWatch",
      distanceFilter: .distance(Measurement(value: 1, unit: .meters))
    )
    XCTAssertEqual(mockPositioning.requestedFilters["AnchorWatch"], .distance(Measurement(value: 1, unit: .meters)))

    // Arming switches the same session to an unfiltered stream without restarting background tokens.
    token.update(distanceFilter: .unfiltered)
    XCTAssertEqual(mockPositioning.requestedFilters["AnchorWatch"], PositioningDistanceFilter.unfiltered)
    XCTAssertEqual(mockPositioning.requestBackgroundLocationCallCount, 1)

    token.invalidate()
    try await waitFor { mockPositioning.requestedFilters["AnchorWatch"] == nil }

    // An invalidated session must not re-request a filter.
    token.update(distanceFilter: .unfiltered)
    XCTAssertNil(mockPositioning.requestedFilters["AnchorWatch"])
  }
}
