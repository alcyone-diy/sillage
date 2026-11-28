//
//  RouteStyleRenderer.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import MapLibre
import OSLog
import SwiftUI
import UIKit

/// Manages the planned-route layers: colored leg lines, direction chevrons, and numbered point badges.
@MainActor
enum RouteStyleRenderer {

  private static let lineWidth = 3.5
  private static let arrowSpacing = 90.0
  private static let pointCircleRadius = 11.0
  private static let pointCircleStrokeWidth = 2.0

  static func ensureLayers(in style: MLNStyle) {
    // Same GeoJSON quantization ceiling as waypoints so route points stay pixel-locked to the aiming crosshair.
    let sourceOptions: [MLNShapeSourceOption: Any] = [
      .maximumZoomLevel: NSNumber(value: AppConstants.Cartography.Zoom.globalMaximum)
    ]

    // 1. Leg lines (color driven per feature) and 2. direction chevrons repeated along them
    let linesSource = MapStyleStack.ensureShapeSource(.routeLines, options: sourceOptions, in: style)
    if style.layer(withIdentifier: MapLayerIdentifier.routeLine.rawValue) == nil {
      let layer = MLNLineStyleLayer(identifier: MapLayerIdentifier.routeLine.rawValue, source: linesSource)
      layer.lineWidth = NSExpression(forConstantValue: lineWidth)
      layer.lineColor = NSExpression(forKeyPath: MapFeatureKey.color.rawValue)
      layer.lineCap = NSExpression(forConstantValue: "round")
      layer.lineJoin = NSExpression(forConstantValue: "round")
      MapStyleStack.insertLayer(layer, identifier: .routeLine, into: style)
    }
    if style.layer(withIdentifier: MapLayerIdentifier.routeDirectionArrows.rawValue) == nil {
      let layer = MLNSymbolStyleLayer(identifier: MapLayerIdentifier.routeDirectionArrows.rawValue, source: linesSource)
      layer.symbolPlacement = NSExpression(forConstantValue: "line")
      layer.symbolSpacing = NSExpression(forConstantValue: arrowSpacing)
      layer.iconImageName = NSExpression(forConstantValue: MapSpriteIdentifier.routeDirectionArrow)
      layer.iconRotationAlignment = NSExpression(forConstantValue: "map")
      layer.iconAllowsOverlap = NSExpression(forConstantValue: true)
      layer.iconIgnoresPlacement = NSExpression(forConstantValue: true)
      MapStyleStack.insertLayer(layer, identifier: .routeDirectionArrows, into: style)
    }

    // 3. Point badges: colored circle + numbered sprite on top
    let pointsSource = MapStyleStack.ensureShapeSource(.routePoints, options: sourceOptions, in: style)
    if style.layer(withIdentifier: MapLayerIdentifier.routePointCircles.rawValue) == nil {
      let layer = MLNCircleStyleLayer(identifier: MapLayerIdentifier.routePointCircles.rawValue, source: pointsSource)
      layer.circleRadius = NSExpression(forConstantValue: pointCircleRadius)
      layer.circleColor = NSExpression(forKeyPath: MapFeatureKey.color.rawValue)
      layer.circleStrokeWidth = NSExpression(forConstantValue: pointCircleStrokeWidth)
      MapStyleStack.insertLayer(layer, identifier: .routePointCircles, into: style)
    }
    if style.layer(withIdentifier: MapLayerIdentifier.routePointLabels.rawValue) == nil {
      let layer = MLNSymbolStyleLayer(identifier: MapLayerIdentifier.routePointLabels.rawValue, source: pointsSource)
      layer.iconImageName = NSExpression(forKeyPath: MapFeatureKey.icon.rawValue)
      layer.iconAnchor = NSExpression(forConstantValue: "center")
      layer.iconRotationAlignment = NSExpression(forConstantValue: "viewport")
      layer.iconAllowsOverlap = NSExpression(forConstantValue: true)
      layer.iconIgnoresPlacement = NSExpression(forConstantValue: true)
      MapStyleStack.insertLayer(layer, identifier: .routePointLabels, into: style)
    }
  }

  static func applyTheme(_ theme: MarineTheme, in style: MLNStyle) {
    // TODO(night mode): the chevron fill and the numbered point labels (`registerMissingPointLabels`) are pure
    // white/black sprites, which would hurt night vision. When the night palette lands, take their colors from
    // `MarineTheme` and re-render the already registered label sprites here (track the highest registered ordinal).
    let haloColor = UIColor(theme.colors.chartSymbolHalo)

    if let circleLayer = style.layer(withIdentifier: MapLayerIdentifier.routePointCircles.rawValue) as? MLNCircleStyleLayer {
      circleLayer.circleStrokeColor = NSExpression(forConstantValue: haloColor)
    }

    if let arrow = RouteGraphicsFactory.createDirectionArrowImage(fill: .white, halo: haloColor) {
      style.setImage(arrow, forName: MapSpriteIdentifier.routeDirectionArrow)
    }
  }

  static func updateRoutes(states: [RouteVisualState], in style: MLNStyle) {
    registerMissingPointLabels(for: states, in: style)

    if let linesSource = style.source(withIdentifier: MapSourceIdentifier.routeLines.rawValue) as? MLNShapeSource {
      linesSource.shape = MapLibreFeatureFactory.createRouteLinesFeature(from: states)
    }
    if let pointsSource = style.source(withIdentifier: MapSourceIdentifier.routePoints.rawValue) as? MLNShapeSource {
      pointsSource.shape = MapLibreFeatureFactory.createRoutePointsFeature(from: states)
    }
  }

  /// Uploads the numbered sprites strictly on demand (one per ordinal), since routes have no fixed size.
  /// Sprites are theme-independent (white digit, dark outline over a colored circle), so they never need regenerating.
  private static func registerMissingPointLabels(for states: [RouteVisualState], in style: MLNStyle) {
    let highestOrdinal = states.map(\.coordinates.count).max() ?? 0
    guard highestOrdinal > 0 else { return }
    for number in 1...highestOrdinal {
      let name = MapSpriteIdentifier.routePointLabel(number: number)
      guard style.image(forName: name) == nil else { continue }
      if let image = RouteGraphicsFactory.createPointLabelImage(number: number) {
        style.setImage(image, forName: name)
      } else {
        Logger.mapStyle.warning("Failed to render route point label sprite \(name, privacy: .public)")
      }
    }
  }
}
