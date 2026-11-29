//
//  MarineDetailListModifier.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-29.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

/// Shared look of the entity detail screens (route, waypoint, track).
///
/// Why the minimum row height lives here: a `Form`/`List` without it silently drops below the Glove Mode touch
/// target, which is exactly the kind of screen-specific drift this modifier prevents.
struct MarineDetailListModifier: ViewModifier {
  @Environment(\.marineTheme) private var marineTheme

  func body(content: Content) -> some View {
    content
      .listStyle(.insetGrouped)
      .marineListBackground()
      .environment(\.defaultMinListRowHeight, marineTheme.minTouchTarget)
  }
}

extension View {
  /// Applies the standard inset-grouped list style, marine background and Glove Mode row height of detail screens.
  func marineDetailList() -> some View {
    modifier(MarineDetailListModifier())
  }
}
