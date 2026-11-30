//
//  MarineFABStyle.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-04-05.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

/// Diameter of the circular floating action buttons: the theme's minimum touch target (Glove Mode aware),
/// scaled by Dynamic Type.
///
/// Single source of truth: `MarineFABStyle` sizes its buttons with it, and anything that must line up with those
/// buttons (e.g. the native MapLibre compass, which lives outside SwiftUI) reads the same value, so they cannot drift apart.
@propertyWrapper
struct MarineFABDiameter: DynamicProperty {
  @Environment(\.marineTheme) private var marineTheme
  @ScaledMetric(relativeTo: .body) private var scaleFactor: CGFloat = 1.0

  var wrappedValue: CGFloat {
    marineTheme.minTouchTarget * scaleFactor
  }
}

struct MarineFABStyle: ButtonStyle {
  let backgroundColor: Color
  @MarineFABDiameter private var diameter

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .frame(width: diameter, height: diameter)
      .background(backgroundColor)
      .clipShape(Circle())
      .shadow(radius: 5)
      .opacity(configuration.isPressed ? 0.7 : 1.0)
      .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
      .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
  }
}
