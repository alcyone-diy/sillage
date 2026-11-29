//
//  WaypointMagneticSnapTests.swift
//  Alcyone SillageTests
//
//  Created by Alcyone on 2026-11-22.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import XCTest
import CoreLocation
@testable import Sillage

final class WaypointMagneticSnapTests: XCTestCase {

  private let reticle = CGPoint(x: 200, y: 300)

  func testAttachWhenWithinSnapRadius() {
    let wpCoord = CLLocationCoordinate2D(latitude: 47.0, longitude: -3.0)
    let candidate = WaypointSnapCandidate(
      id: "wp-1",
      coordinate: wpCoord,
      screenPoint: CGPoint(x: 210, y: 305) // dist ~11.18 <= 16
    )

    let result = WaypointMagneticSnap.evaluate(
      reticlePoint: reticle,
      candidates: [candidate],
      currentlySnappedID: nil,
      attachRadius: 16,
      detachHysteresis: 6
    )

    XCTAssertEqual(result?.waypointID, "wp-1")
    XCTAssertEqual(result?.coordinate.latitude, wpCoord.latitude)
    XCTAssertEqual(result?.coordinate.longitude, wpCoord.longitude)
    XCTAssertEqual(result?.visualOffset.width ?? 0, 10, accuracy: 0.001)
    XCTAssertEqual(result?.visualOffset.height ?? 0, 5, accuracy: 0.001)
  }

  func testDoesNotAttachOutsideSnapRadius() {
    let candidate = WaypointSnapCandidate(
      id: "wp-1",
      coordinate: CLLocationCoordinate2D(latitude: 47.0, longitude: -3.0),
      screenPoint: CGPoint(x: 217, y: 300) // dist 17 > 16
    )

    let result = WaypointMagneticSnap.evaluate(
      reticlePoint: reticle,
      candidates: [candidate],
      currentlySnappedID: nil,
      attachRadius: 16,
      detachHysteresis: 6
    )

    XCTAssertNil(result)
  }

  func testHysteresisKeepsLockUntilDetachRadiusExceeded() {
    let wpCoord = CLLocationCoordinate2D(latitude: 47.0, longitude: -3.0)
    let withinHysteresis = WaypointSnapCandidate(
      id: "wp-1",
      coordinate: wpCoord,
      screenPoint: CGPoint(x: 220, y: 300) // dist 20: > 16 attach, <= 22 detach
    )

    let kept = WaypointMagneticSnap.evaluate(
      reticlePoint: reticle,
      candidates: [withinHysteresis],
      currentlySnappedID: "wp-1",
      attachRadius: 16,
      detachHysteresis: 6
    )

    XCTAssertEqual(kept?.waypointID, "wp-1")
    XCTAssertEqual(kept?.visualOffset.width ?? 0, 20, accuracy: 0.001)

    let beyondHysteresis = WaypointSnapCandidate(
      id: "wp-1",
      coordinate: wpCoord,
      screenPoint: CGPoint(x: 223, y: 300) // dist 23 > 22 detach
    )

    let detached = WaypointMagneticSnap.evaluate(
      reticlePoint: reticle,
      candidates: [beyondHysteresis],
      currentlySnappedID: "wp-1",
      attachRadius: 16,
      detachHysteresis: 6
    )

    XCTAssertNil(detached)
  }

  func testSelectsClosestWaypointWhenMultipleWithinAttachRadius() {
    let farCandidate = WaypointSnapCandidate(
      id: "wp-far",
      coordinate: CLLocationCoordinate2D(latitude: 47.01, longitude: -3.01),
      screenPoint: CGPoint(x: 214, y: 300) // dist 14
    )
    let nearCandidate = WaypointSnapCandidate(
      id: "wp-near",
      coordinate: CLLocationCoordinate2D(latitude: 47.02, longitude: -3.02),
      screenPoint: CGPoint(x: 205, y: 300) // dist 5
    )

    let result = WaypointMagneticSnap.evaluate(
      reticlePoint: reticle,
      candidates: [farCandidate, nearCandidate],
      currentlySnappedID: nil,
      attachRadius: 16,
      detachHysteresis: 6
    )

    XCTAssertEqual(result?.waypointID, "wp-near")
  }

  func testDoesNotTransferLockWhenOtherWaypointIsWithinHysteresisMargin() {
    let currentCandidate = WaypointSnapCandidate(
      id: "wp-current",
      coordinate: CLLocationCoordinate2D(latitude: 47.01, longitude: -3.01),
      screenPoint: CGPoint(x: 215, y: 300) // dist 15 (locked)
    )
    let slightlyCloserCandidate = WaypointSnapCandidate(
      id: "wp-neighbor",
      coordinate: CLLocationCoordinate2D(latitude: 47.02, longitude: -3.02),
      screenPoint: CGPoint(x: 211, y: 300) // dist 11: 11 + 6 = 17 >= 15 -> must NOT steal lock
    )

    let result = WaypointMagneticSnap.evaluate(
      reticlePoint: reticle,
      candidates: [currentCandidate, slightlyCloserCandidate],
      currentlySnappedID: "wp-current",
      attachRadius: 16,
      detachHysteresis: 6
    )

    XCTAssertEqual(result?.waypointID, "wp-current")
  }

  func testTransfersLockToCloserWaypointInsideAttachRadius() {
    let currentCandidate = WaypointSnapCandidate(
      id: "wp-current",
      coordinate: CLLocationCoordinate2D(latitude: 47.01, longitude: -3.01),
      screenPoint: CGPoint(x: 218, y: 300) // dist 18 (inside hysteresis)
    )
    let closerCandidate = WaypointSnapCandidate(
      id: "wp-closer",
      coordinate: CLLocationCoordinate2D(latitude: 47.02, longitude: -3.02),
      screenPoint: CGPoint(x: 204, y: 300) // dist 4: 4 + 6 = 10 < 18 -> decisively closer
    )

    let result = WaypointMagneticSnap.evaluate(
      reticlePoint: reticle,
      candidates: [currentCandidate, closerCandidate],
      currentlySnappedID: "wp-current",
      attachRadius: 16,
      detachHysteresis: 6
    )

    XCTAssertEqual(result?.waypointID, "wp-closer")
  }

  func testSnapResultIsAlignedOnlyWhenTheReticleIsOnTheWaypoint() {
    let coordinate = CLLocationCoordinate2D(latitude: 47.0, longitude: -3.0)
    func snap(at point: CGPoint) -> WaypointSnapResult? {
      WaypointMagneticSnap.evaluate(
        reticlePoint: reticle,
        candidates: [WaypointSnapCandidate(id: "wp", coordinate: coordinate, screenPoint: point)],
        currentlySnappedID: nil,
        attachRadius: 16,
        detachHysteresis: 6
      )
    }

    XCTAssertEqual(snap(at: reticle)?.isAligned, true)
    // A quarter of a point: below what a pixel can show.
    XCTAssertEqual(snap(at: CGPoint(x: 200.25, y: 300))?.isAligned, true)
    // 10 pt away: attached, but the map still has to be pulled onto it.
    XCTAssertEqual(snap(at: CGPoint(x: 210, y: 300))?.isAligned, false)
  }

  // MARK: - Holding (zoom, programmatic move, session start): keep, never pull

  private func holding(
    attachedID: String?,
    candidates: [WaypointSnapCandidate]
  ) -> WaypointSnapResult? {
    WaypointMagneticSnap.evaluateHolding(
      reticlePoint: reticle,
      candidates: candidates,
      attachedID: attachedID,
      isGloveMode: false
    )
  }

  private func candidate(_ id: String, dx: CGFloat, dy: CGFloat = 0) -> WaypointSnapCandidate {
    WaypointSnapCandidate(
      id: id,
      coordinate: CLLocationCoordinate2D(latitude: 47.0, longitude: -3.0),
      screenPoint: CGPoint(x: reticle.x + dx, y: reticle.y + dy)
    )
  }

  func testHoldingKeepsTheAttachedWaypointWithinTheDetachRadius() {
    // 20 pt: beyond the 16 pt attach radius, inside 16 + 6 = 22 pt.
    XCTAssertEqual(holding(attachedID: "held", candidates: [candidate("held", dx: 20)])?.waypointID, "held")
    // 25 pt: released.
    XCTAssertNil(holding(attachedID: "held", candidates: [candidate("held", dx: 25)]))
  }

  func testHoldingNeverAcquiresAWaypointFromADistance() {
    // 10 pt away, well inside the attach radius: a user pan would attach it, a zoom or a programmatic move must not.
    XCTAssertNil(holding(attachedID: nil, candidates: [candidate("near", dx: 10)]))
    // Not even when another waypoint is attached but gone: no hand-over to the neighbor.
    XCTAssertNil(holding(attachedID: "gone", candidates: [candidate("near", dx: 10)]))
  }

  func testHoldingAttachesAWaypointTheCrosshairIsAlreadyExactlyOn() {
    XCTAssertEqual(holding(attachedID: nil, candidates: [candidate("on-top", dx: 0.3)])?.waypointID, "on-top")
    XCTAssertNil(holding(attachedID: nil, candidates: [candidate("almost", dx: 1.5)]))
  }

  func testHoldingPrefersTheAttachedWaypointOverACloserNeighbor() {
    let result = holding(attachedID: "held", candidates: [candidate("held", dx: 12), candidate("closer", dx: 5)])
    XCTAssertEqual(result?.waypointID, "held")
  }
}
