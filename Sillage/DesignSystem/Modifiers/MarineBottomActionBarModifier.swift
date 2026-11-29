//
//  MarineBottomActionBarModifier.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-29.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

/// Pins the primary action(s) of a detail screen at the bottom, always at the same place under the thumb.
///
/// Why a safe-area inset rather than a stacked `VStack`: the list content is inset by the bar's height, so the last
/// section (e.g. Delete) can always be scrolled fully above it.
struct MarineBottomActionBarModifier<Bar: View>: ViewModifier {
  @Environment(\.marineTheme) private var marineTheme

  let isPresented: Bool
  let bar: () -> Bar

  func body(content: Content) -> some View {
    content
      .safeAreaInset(edge: .bottom, spacing: 0) {
        if isPresented {
          VStack(spacing: MarineTheme.Spacing.small) {
            bar()
          }
          .padding(MarineTheme.Spacing.medium)
          .frame(maxWidth: .infinity)
          .background(marineTheme.colors.surfaceBackground)
        }
      }
  }
}

extension View {
  /// Adds a fixed bottom bar holding the primary action of the screen. Pass `isPresented: false` to hide it
  /// (e.g. while editing).
  func marineBottomActionBar<Bar: View>(
    isPresented: Bool = true,
    @ViewBuilder _ bar: @escaping () -> Bar
  ) -> some View {
    modifier(MarineBottomActionBarModifier(isPresented: isPresented, bar: bar))
  }
}
