//
//  AntiMeridianSplitterTests.swift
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

@Suite("Anti-Meridian Splitter Tests")
struct AntiMeridianSplitterTests {

  private func coordinate(_ latitude: Double, _ longitude: Double) -> CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
  }

  @Test("Fewer than 2 coordinates yield no part")
  func tooShortYieldsNothing() {
    #expect(AntiMeridianSplitter.split([]).isEmpty)
    #expect(AntiMeridianSplitter.split([coordinate(10, 20)]).isEmpty)
  }

  @Test("A polyline that never crosses the anti-meridian is returned unchanged as a single part")
  func nonCrossingIsUntouched() {
    let line = [coordinate(46.0, -1.0), coordinate(46.5, -1.5), coordinate(47.0, -2.0)]
    let parts = AntiMeridianSplitter.split(line)
    #expect(parts.count == 1)
    #expect(parts[0] == line)
  }

  @Test("A route crossing east splits at +180 / -180 with the interpolated latitude")
  func eastwardCrossing() throws {
    // 179° → -179° with latitudes -17 → -19: the crossing is at the midpoint, latitude -18
    let parts = AntiMeridianSplitter.split([coordinate(-17.0, 179.0), coordinate(-19.0, -179.0)])

    #expect(parts.count == 2)
    #expect(parts[0] == [coordinate(-17.0, 179.0), coordinate(-18.0, 180.0)])
    #expect(parts[1] == [coordinate(-18.0, -180.0), coordinate(-19.0, -179.0)])
  }

  @Test("A route crossing west splits at -180 / +180")
  func westwardCrossing() {
    let parts = AntiMeridianSplitter.split([coordinate(-19.0, -179.0), coordinate(-17.0, 179.0)])

    #expect(parts.count == 2)
    #expect(parts[0] == [coordinate(-19.0, -179.0), coordinate(-18.0, -180.0)])
    #expect(parts[1] == [coordinate(-18.0, 180.0), coordinate(-17.0, 179.0)])
  }

  @Test("Every produced coordinate is valid (within [-180, 180])")
  func allCoordinatesAreValid() {
    let parts = AntiMeridianSplitter.split([
      coordinate(-17.0, 178.0), coordinate(-18.0, -178.0), coordinate(-19.0, 177.0)
    ])
    #expect(parts.count == 3)
    for coordinate in parts.flatMap({ $0 }) {
      #expect(CLLocationCoordinate2DIsValid(coordinate))
    }
  }

  @Test("Crossing back and forth produces one part per side, in order")
  func multipleCrossings() {
    let parts = AntiMeridianSplitter.split([
      coordinate(0.0, 170.0), coordinate(0.0, -170.0), coordinate(0.0, 170.0)
    ])
    #expect(parts.count == 3)
    #expect(parts[0].first == coordinate(0.0, 170.0))
    #expect(parts[2].last == coordinate(0.0, 170.0))
  }

  @Test("A leg of exactly 180° of longitude difference is not treated as a crossing")
  func exactlyHalfTurnIsNotACrossing() {
    let parts = AntiMeridianSplitter.split([coordinate(0.0, -90.0), coordinate(0.0, 90.0)])
    #expect(parts.count == 1)
  }
}
