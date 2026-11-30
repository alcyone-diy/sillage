//
//  PositioningDistanceFilterTests.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-30.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Testing
import Foundation
@testable import Sillage

struct PositioningDistanceFilterTests {

  private func meters(_ value: Double) -> PositioningDistanceFilter {
    .distance(Measurement(value: value, unit: .meters))
  }

  @Test(".unfiltered is finer than any distance and never finer than itself")
  func testUnfilteredIsFinest() {
    #expect(PositioningDistanceFilter.unfiltered.isFiner(than: meters(1)))
    #expect(!meters(1).isFiner(than: .unfiltered))
    #expect(!PositioningDistanceFilter.unfiltered.isFiner(than: .unfiltered))
  }

  @Test("Distances compare by value regardless of unit")
  func testDistancesCompareByValue() {
    #expect(meters(1).isFiner(than: meters(5)))
    #expect(!meters(5).isFiner(than: meters(1)))
    #expect(PositioningDistanceFilter.distance(Measurement(value: 1, unit: .feet)).isFiner(than: meters(1)))
  }
}
