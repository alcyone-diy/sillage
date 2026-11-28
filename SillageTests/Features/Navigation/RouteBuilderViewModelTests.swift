//
//  RouteBuilderViewModelTests.swift
//  Alcyone SillageTests
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import CoreLocation
import Foundation
import Testing
@testable import Sillage

@MainActor
@Suite("Route Builder ViewModel Tests")
struct RouteBuilderViewModelTests {

  private static let laRochelle = CLLocationCoordinate2D(latitude: 46.1591, longitude: -1.1520)
  private static let ileDeRe = CLLocationCoordinate2D(latitude: 46.2031, longitude: -1.3670)
  private static let oleron = CLLocationCoordinate2D(latitude: 45.9325, longitude: -1.3090)

  private final class Probe {
    var cancelCount = 0
    var savedRoutes: [Route] = []
  }

  private func makeStartedSUT() async throws -> (sut: RouteBuilderViewModel, service: RouteService, probe: Probe) {
    let service = RouteService(databaseManager: try DatabaseManager.inMemory())
    await service.start()
    let sut = RouteBuilderViewModel()
    let probe = Probe()
    sut.start(
      routeService: service,
      onCancel: { probe.cancelCount += 1 },
      onSaved: { probe.savedRoutes.append($0) }
    )
    return (sut, service, probe)
  }

  private let snapRadius = Measurement<UnitLength>(value: 50.0, unit: .meters)

  // MARK: - Adding points

  @Test("Adding points builds an ordered draft and enables Finish only from 2 points")
  func addingPointsEnablesFinishAtTwo() async throws {
    let (sut, _, _) = try await makeStartedSUT()
    #expect(sut.isActive)
    #expect(!sut.canFinish)

    sut.addPoint(at: Self.laRochelle, snappingTo: [], snapRadius: snapRadius)
    #expect(sut.points.count == 1)
    #expect(!sut.canFinish)
    #expect(sut.draftDistance == nil)

    sut.addPoint(at: Self.ileDeRe, snappingTo: [], snapRadius: snapRadius)
    #expect(sut.points.count == 2)
    #expect(sut.canFinish)
    #expect(sut.draftDistance != nil)
  }

  @Test("A point at the same position as the previous one is rejected")
  func duplicateOfLastPointIsRejected() async throws {
    let (sut, _, _) = try await makeStartedSUT()
    sut.addPoint(at: Self.laRochelle, snappingTo: [], snapRadius: snapRadius)

    let outcome = sut.addPoint(at: Self.laRochelle, snappingTo: [], snapRadius: snapRadius)
    #expect(outcome == .duplicateOfLastPoint)
    #expect(sut.points.count == 1)
  }

  @Test("An invalid coordinate is rejected")
  func invalidCoordinateIsRejected() async throws {
    let (sut, _, _) = try await makeStartedSUT()
    let outcome = sut.addPoint(
      at: CLLocationCoordinate2D(latitude: 500.0, longitude: 0.0),
      snappingTo: [],
      snapRadius: snapRadius
    )
    #expect(outcome == .invalidCoordinate)
    #expect(sut.points.isEmpty)
  }

  @Test("Undo removes the last point and is disabled when empty")
  func undoRemovesLastPoint() async throws {
    let (sut, _, _) = try await makeStartedSUT()
    #expect(!sut.canUndo)

    sut.addPoint(at: Self.laRochelle, snappingTo: [], snapRadius: snapRadius)
    sut.addPoint(at: Self.ileDeRe, snappingTo: [], snapRadius: snapRadius)
    sut.undoLastPoint()

    #expect(sut.points.count == 1)
    #expect(sut.points.first?.coordinate == Self.laRochelle)
  }

  // MARK: - Snapping

  @Test("A point placed near a visible waypoint is linked to it and positioned exactly on it")
  func snapsToNearbyWaypoint() async throws {
    let (sut, _, _) = try await makeStartedSUT()
    let waypoint = Waypoint(id: "wpt-1", name: "Phare", coordinate: Self.ileDeRe)
    // ~11 m north of the waypoint: well inside the 50 m radius
    let nearby = CLLocationCoordinate2D(latitude: Self.ileDeRe.latitude + 0.0001, longitude: Self.ileDeRe.longitude)

    let outcome = sut.addPoint(at: nearby, snappingTo: [waypoint], snapRadius: snapRadius)

    guard case .added(let point) = outcome else {
      Issue.record("Expected the point to be added")
      return
    }
    #expect(point.waypointID == "wpt-1")
    #expect(point.name == "Phare")
    #expect(point.coordinate == Self.ileDeRe)
  }

  @Test("A waypoint outside the radius, a hidden waypoint, or an unknown scale never snaps")
  func doesNotSnapWhenOutOfRangeHiddenOrUnscaled() async throws {
    let (sut, _, _) = try await makeStartedSUT()
    let far = Waypoint(id: "far", name: "Far", coordinate: Self.oleron)
    let hidden = Waypoint(id: "hidden", name: "Hidden", isVisible: false, coordinate: Self.ileDeRe)

    let outOfRange = sut.addPoint(at: Self.laRochelle, snappingTo: [far], snapRadius: snapRadius)
    guard case .added(let free) = outOfRange else {
      Issue.record("Expected the point to be added")
      return
    }
    #expect(free.waypointID == nil)

    let onHidden = sut.addPoint(at: Self.ileDeRe, snappingTo: [hidden], snapRadius: snapRadius)
    guard case .added(let notSnapped) = onHidden else {
      Issue.record("Expected the point to be added")
      return
    }
    #expect(notSnapped.waypointID == nil)

    let visible = Waypoint(id: "visible", name: "Visible", coordinate: Self.oleron)
    let noScale = sut.addPoint(at: Self.oleron, snappingTo: [visible], snapRadius: nil)
    guard case .added(let unscaled) = noScale else {
      Issue.record("Expected the point to be added")
      return
    }
    #expect(unscaled.waypointID == nil)
  }

  @Test("The closest waypoint wins when several are in range")
  func closestWaypointWins() {
    let near = Waypoint(id: "near", name: "Near", coordinate: CLLocationCoordinate2D(latitude: 46.00005, longitude: -1.0))
    let nearest = Waypoint(id: "nearest", name: "Nearest", coordinate: CLLocationCoordinate2D(latitude: 46.00001, longitude: -1.0))
    let target = CLLocationCoordinate2D(latitude: 46.0, longitude: -1.0)

    let result = RouteBuilderViewModel.nearestWaypoint(
      to: target,
      in: [near, nearest],
      within: Measurement(value: 100.0, unit: .meters)
    )
    #expect(result?.id == "nearest")
  }

  @Test("Adding a point without an active session reports sessionNotReady, not an invalid coordinate")
  func addWithoutSessionIsNotReady() {
    let sut = RouteBuilderViewModel()
    let outcome = sut.addPoint(at: Self.laRochelle, snappingTo: [], snapRadius: snapRadius)
    #expect(outcome == .sessionNotReady)
    #expect(sut.points.isEmpty)
  }

  @Test("Snap radius scales with the map scale, is wider in Glove Mode, and is nil on an unknown scale")
  func snapRadiusScalesWithMapScale() throws {
    let scale = Measurement<UnitLength>(value: 2.0, unit: .meters)

    let normal = try #require(RouteBuilderViewModel.snapRadius(mapScale: scale, isGloveMode: false))
    let glove = try #require(RouteBuilderViewModel.snapRadius(mapScale: scale, isGloveMode: true))
    #expect(glove > normal)
    #expect(RouteBuilderViewModel.snapRadius(mapScale: nil, isGloveMode: false) == nil)
  }

  // MARK: - Session lifecycle

  @Test("Finish saves the route, ends the session and reports the saved route")
  func finishSavesAndEndsSession() async throws {
    let (sut, service, probe) = try await makeStartedSUT()
    sut.addPoint(at: Self.laRochelle, snappingTo: [], snapRadius: snapRadius)
    sut.addPoint(at: Self.ileDeRe, snappingTo: [], snapRadius: snapRadius)

    sut.finish()
    try await waitUntil { !probe.savedRoutes.isEmpty }

    #expect(probe.savedRoutes.count == 1)
    #expect(probe.savedRoutes.first?.points.count == 2)
    #expect(service.currentRoutes.count == 1)
    #expect(!sut.isActive)
    #expect(sut.points.isEmpty)
  }

  @Test("Finish is a no-op below 2 points")
  func finishRequiresTwoPoints() async throws {
    let (sut, service, probe) = try await makeStartedSUT()
    sut.addPoint(at: Self.laRochelle, snappingTo: [], snapRadius: snapRadius)

    sut.finish()
    try await Task.sleep(for: .milliseconds(100))

    #expect(probe.savedRoutes.isEmpty)
    #expect(service.currentRoutes.isEmpty)
    #expect(sut.isActive)
  }

  @Test("Cancel discards the draft, ends the session and notifies once")
  func cancelDiscardsDraft() async throws {
    let (sut, service, probe) = try await makeStartedSUT()
    sut.addPoint(at: Self.laRochelle, snappingTo: [], snapRadius: snapRadius)

    sut.cancel()

    #expect(!sut.isActive)
    #expect(sut.points.isEmpty)
    #expect(probe.cancelCount == 1)
    #expect(service.currentRoutes.isEmpty)
  }

  @Test("Starting a second session while one is active is ignored")
  func startWhileActiveIsIgnored() async throws {
    let (sut, service, probe) = try await makeStartedSUT()
    sut.addPoint(at: Self.laRochelle, snappingTo: [], snapRadius: snapRadius)

    sut.start(routeService: service, onCancel: { probe.cancelCount += 100 }, onSaved: { _ in })

    #expect(sut.points.count == 1)
    sut.cancel()
    #expect(probe.cancelCount == 1)
  }

  // MARK: - Helpers

  private func waitUntil(timeout: Duration = .seconds(2), _ condition: @MainActor () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
      guard ContinuousClock.now < deadline else {
        Issue.record("Timed out waiting for condition")
        return
      }
      try await Task.sleep(for: .milliseconds(10))
    }
  }
}
