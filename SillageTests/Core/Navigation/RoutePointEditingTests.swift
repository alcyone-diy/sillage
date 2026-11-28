//
//  RoutePointEditingTests.swift
//  Alcyone SillageTests
//
//  Created by Alcyone on 2026-11-29.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import CoreLocation
import Foundation
import Testing
@testable import Sillage

@Suite("Route Point Editing Tests")
struct RoutePointEditingTests {

  private func points(_ ids: [String]) -> [RoutePoint] {
    ids.enumerated().map { index, id in
      RoutePoint(id: id, coordinate: CLLocationCoordinate2D(latitude: 46.0 + Double(index) * 0.1, longitude: -1.0))
    }
  }

  private func ids(_ points: [RoutePoint]) -> [String] { points.map(\.id) }

  // MARK: - Moving (same semantics as SwiftUI onMove)

  @Test("Moving an element forward puts it before the destination element")
  func moveForward() {
    let result = RoutePointEditing.moving(points(["a", "b", "c", "d"]), fromOffsets: IndexSet(integer: 0), toOffset: 3)
    #expect(ids(result) == ["b", "c", "a", "d"])
  }

  @Test("Moving an element backward")
  func moveBackward() {
    let result = RoutePointEditing.moving(points(["a", "b", "c", "d"]), fromOffsets: IndexSet(integer: 3), toOffset: 1)
    #expect(ids(result) == ["a", "d", "b", "c"])
  }

  @Test("Moving to the very end and the very start")
  func moveToEnds() {
    let source = points(["a", "b", "c"])
    #expect(ids(RoutePointEditing.moving(source, fromOffsets: IndexSet(integer: 0), toOffset: 3)) == ["b", "c", "a"])
    #expect(ids(RoutePointEditing.moving(source, fromOffsets: IndexSet(integer: 2), toOffset: 0)) == ["c", "a", "b"])
  }

  @Test("Moving several elements keeps their relative order")
  func moveSeveral() {
    let result = RoutePointEditing.moving(points(["a", "b", "c", "d", "e"]), fromOffsets: IndexSet([0, 1]), toOffset: 4)
    #expect(ids(result) == ["c", "d", "a", "b", "e"])
  }

  @Test("Moving to its own position, or with invalid offsets, changes nothing")
  func moveNoOp() {
    let source = points(["a", "b", "c"])
    #expect(ids(RoutePointEditing.moving(source, fromOffsets: IndexSet(integer: 1), toOffset: 1)) == ["a", "b", "c"])
    #expect(ids(RoutePointEditing.moving(source, fromOffsets: IndexSet(integer: 9), toOffset: 0)) == ["a", "b", "c"])
  }

  // MARK: - Removing / inserting / reversing

  @Test("Removing drops the given offsets and ignores out-of-range ones")
  func remove() {
    let source = points(["a", "b", "c", "d"])
    #expect(ids(RoutePointEditing.removing(source, atOffsets: IndexSet([1, 2]))) == ["a", "d"])
    #expect(ids(RoutePointEditing.removing(source, atOffsets: IndexSet(integer: 9))) == ["a", "b", "c", "d"])
  }

  @Test("Inserting works from 0 to count and rejects anything else")
  func insert() throws {
    let source = points(["a", "b"])
    let newPoint = RoutePoint(id: "n", coordinate: CLLocationCoordinate2D(latitude: 10, longitude: 10))

    #expect(ids(try #require(RoutePointEditing.inserting(newPoint, at: 1, into: source))) == ["a", "n", "b"])
    #expect(ids(try #require(RoutePointEditing.inserting(newPoint, at: 2, into: source))) == ["a", "b", "n"])
    #expect(ids(try #require(RoutePointEditing.inserting(newPoint, at: 0, into: source))) == ["n", "a", "b"])
    #expect(RoutePointEditing.inserting(newPoint, at: 3, into: source) == nil)
    #expect(RoutePointEditing.inserting(newPoint, at: -1, into: source) == nil)
  }

  @Test("Reversing flips the order and keeps point identities")
  func reverse() {
    #expect(ids(RoutePointEditing.reversed(points(["a", "b", "c"]))) == ["c", "b", "a"])
  }

  // MARK: - Leg midpoint

  @Test("The midpoint of a leg lies about halfway between its two points")
  func legMidpoint() throws {
    let start = CLLocationCoordinate2D(latitude: 46.0, longitude: -1.0)
    let end = CLLocationCoordinate2D(latitude: 46.2, longitude: -1.0)
    let route = Route(name: "Test", points: [RoutePoint(coordinate: start), RoutePoint(coordinate: end)])

    let midpoint = try #require(route.midpoint(ofLegAt: 0))
    let toMid = try #require(start.geodesicDistance(to: midpoint))
    let fromMid = try #require(midpoint.geodesicDistance(to: end))
    // `geodesicDistance` is ellipsoidal while the destination point is spherical: a few meters apart over ~22 km.
    // The midpoint is only the starting aim of the crosshair, so 50 m is plenty.
    #expect(abs(toMid.converted(to: .meters).value - fromMid.converted(to: .meters).value) < 50.0)

    #expect(route.midpoint(ofLegAt: 1) == nil)
    #expect(route.midpoint(ofLegAt: -1) == nil)
  }
}
