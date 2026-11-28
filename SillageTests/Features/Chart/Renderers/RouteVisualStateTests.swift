//
//  RouteVisualStateTests.swift
//  Alcyone SillageTests
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import CoreLocation
import Foundation
import MapLibre
import Testing
@testable import Sillage

@MainActor
@Suite("Route Visual State & Feature Factory Tests")
struct RouteVisualStateTests {

  private static let laRochelle = CLLocationCoordinate2D(latitude: 46.1591, longitude: -1.1520)
  private static let ileDeRe = CLLocationCoordinate2D(latitude: 46.2031, longitude: -1.3670)
  private static let oleron = CLLocationCoordinate2D(latitude: 45.9325, longitude: -1.3090)

  private func makeRoute(id: String, isVisible: Bool = true) -> Route {
    Route(
      id: id,
      name: id,
      isVisible: isVisible,
      points: [
        RoutePoint(coordinate: Self.laRochelle),
        RoutePoint(coordinate: Self.ileDeRe),
        RoutePoint(coordinate: Self.oleron)
      ]
    )
  }

  @Test("Hidden routes are not drawn; the draft is appended with the distinct draft color")
  func makeStatesFiltersHiddenAndAppendsDraft() {
    let states = RouteVisualState.makeStates(
      routes: [makeRoute(id: "shown"), makeRoute(id: "hidden", isVisible: false)],
      draftPoints: [RoutePoint(coordinate: Self.laRochelle)]
    )

    #expect(states.map(\.id) == ["shown", RouteVisualState.draftID])
    #expect(states[0].colorHex == Route.defaultColorHex)
    #expect(states[0].coordinates.count == 3)
    #expect(states[1].isDraft)
    #expect(states[1].colorHex == RouteVisualState.draftColorHex)
  }

  @Test("The route being sailed is drawn even when hidden; other hidden routes stay hidden")
  func makeStatesDrawsHiddenActiveRoute() {
    let routes = [
      makeRoute(id: "active-hidden", isVisible: false),
      makeRoute(id: "other-hidden", isVisible: false),
      makeRoute(id: "shown")
    ]

    let sailing = RouteVisualState.makeStates(routes: routes, draftPoints: [], activeRouteID: "active-hidden")
    #expect(Set(sailing.map(\.id)) == ["active-hidden", "shown"])

    // Once the navigation stops, the saved preference applies again.
    let stopped = RouteVisualState.makeStates(routes: routes, draftPoints: [], activeRouteID: nil)
    #expect(stopped.map(\.id) == ["shown"])
  }

  @Test("No routes and no draft produce no visual state")
  func makeStatesEmpty() {
    #expect(RouteVisualState.makeStates(routes: [], draftPoints: []).isEmpty)
  }

  @Test("Lines need at least 2 coordinates; a single-point draft still gets its point badge")
  func featuresForSinglePointDraft() {
    let draft = RouteVisualState(
      id: RouteVisualState.draftID,
      colorHex: RouteVisualState.draftColorHex,
      coordinates: [Self.laRochelle],
      isDraft: true
    )

    #expect(MapLibreFeatureFactory.createRouteLinesFeature(from: [draft]) == nil)
    let points = MapLibreFeatureFactory.createRoutePointsFeature(from: [draft])
    #expect(points?.shapes.count == 1)
  }

  @Test("Each route vertex becomes a point carrying its 1-based ordinal sprite and the route color")
  func pointFeaturesCarryOrdinalSprite() throws {
    let state = RouteVisualState(
      id: "route-1",
      colorHex: "#112233",
      coordinates: [Self.laRochelle, Self.ileDeRe, Self.oleron]
    )

    let collection = try #require(MapLibreFeatureFactory.createRoutePointsFeature(from: [state]))
    let features = try #require(collection.shapes as? [MLNPointFeature])
    #expect(features.count == 3)
    #expect(features[0].attributes[MapFeatureKey.icon.rawValue] as? String == MapSpriteIdentifier.routePointLabel(number: 1))
    #expect(features[2].attributes[MapFeatureKey.icon.rawValue] as? String == MapSpriteIdentifier.routePointLabel(number: 3))
    #expect(features[1].attributes[MapFeatureKey.color.rawValue] as? String == "#112233")

    let lines = try #require(MapLibreFeatureFactory.createRouteLinesFeature(from: [state]))
    #expect(lines.shapes.count == 1)
  }

  @Test("A route crossing the anti-meridian is drawn as a multi-polyline split at ±180°")
  func lineCrossingAntiMeridianIsSplit() throws {
    let state = RouteVisualState(
      id: "pacific",
      colorHex: Route.defaultColorHex,
      coordinates: [
        CLLocationCoordinate2D(latitude: -17.0, longitude: 179.0),
        CLLocationCoordinate2D(latitude: -19.0, longitude: -179.0)
      ]
    )

    let collection = try #require(MapLibreFeatureFactory.createRouteLinesFeature(from: [state]))
    let feature = try #require(collection.shapes.first as? MLNMultiPolylineFeature)
    #expect(feature.polylines.count == 2)
    #expect(feature.attributes[MapFeatureKey.color.rawValue] as? String == Route.defaultColorHex)

    // Points are not split: both vertices keep their own badge.
    let points = try #require(MapLibreFeatureFactory.createRoutePointsFeature(from: [state]))
    #expect(points.shapes.count == 2)
  }
}
