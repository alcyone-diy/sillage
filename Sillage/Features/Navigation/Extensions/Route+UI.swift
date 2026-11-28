//
//  Route+UI.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

public extension Route {
  var validDisplayColorHex: String {
    if let hex = colorHex, Color(hex: hex) != nil {
      return hex
    }
    return Route.defaultColorHex
  }

  var displayColor: Color {
    Color(hex: validDisplayColorHex) ?? .purple
  }
}

public extension RoutePoint {
  /// Name shown in lists: the stored name, or "Point N" for a free point (`ordinal` is 1-based).
  func displayName(ordinal: Int) -> String {
    if let name, !name.isEmpty {
      return name
    }
    return String(localized: "Point \(ordinal)")
  }
}
