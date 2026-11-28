//
//  MapLibreFeatureFactory+Routes.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation
import MapLibre

extension MapLibreFeatureFactory {

  /// One feature per route (≥ 2 coordinates), colored per feature. A route crossing the anti-meridian becomes a
  /// multi-polyline split at ±180° so MapLibre never draws a leg across the whole world.
  static func createRouteLinesFeature(from states: [RouteVisualState]) -> MLNShapeCollectionFeature? {
    let features: [MLNShape & MLNFeature] = states.compactMap { state in
      let parts = AntiMeridianSplitter.split(state.coordinates)
      guard !parts.isEmpty else { return nil }

      let feature: MLNShape & MLNFeature
      if parts.count == 1 {
        var coordinates = parts[0]
        feature = MLNPolylineFeature(coordinates: &coordinates, count: UInt(coordinates.count))
      } else {
        let polylines = parts.map { part -> MLNPolyline in
          var coordinates = part
          return MLNPolyline(coordinates: &coordinates, count: UInt(coordinates.count))
        }
        feature = MLNMultiPolylineFeature(polylines: polylines)
      }
      feature.attributes = [
        MapFeatureKey.type.rawValue: MapFeatureType.routeLine.rawValue,
        MapFeatureKey.id.rawValue: state.id,
        MapFeatureKey.color.rawValue: state.colorHex
      ]
      return feature
    }
    guard !features.isEmpty else { return nil }
    return MLNShapeCollectionFeature(shapes: features)
  }

  /// One point per route vertex, carrying its colour and the sprite name of its 1-based ordinal.
  static func createRoutePointsFeature(from states: [RouteVisualState]) -> MLNShapeCollectionFeature? {
    var features: [MLNPointFeature] = []
    for state in states {
      for (index, coordinate) in state.coordinates.enumerated() {
        let feature = MLNPointFeature()
        feature.coordinate = coordinate
        feature.attributes = [
          MapFeatureKey.type.rawValue: MapFeatureType.routePoint.rawValue,
          MapFeatureKey.id.rawValue: state.id,
          MapFeatureKey.color.rawValue: state.colorHex,
          MapFeatureKey.icon.rawValue: MapSpriteIdentifier.routePointLabel(number: index + 1)
        ]
        features.append(feature)
      }
    }
    guard !features.isEmpty else { return nil }
    return MLNShapeCollectionFeature(shapes: features)
  }
}
