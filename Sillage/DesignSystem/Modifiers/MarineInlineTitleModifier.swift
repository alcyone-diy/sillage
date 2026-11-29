//
//  MarineInlineTitleModifier.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-29.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

/// Shows an inline navigation title preceded by the icon of the screen's category.
///
/// `navigationTitle` is kept on purpose: it feeds the back button label and accessibility, while the principal
/// toolbar item only replaces how the title is drawn. Other toolbar items (e.g. a trailing add button) are
/// declared by the caller in its own `.toolbar` and combine with this one.
struct MarineInlineTitleModifier: ViewModifier {
  @Environment(\.marineTheme) private var marineTheme

  let title: LocalizedStringKey
  let icon: MarineIcon

  func body(content: Content) -> some View {
    content
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .principal) {
          Label {
            Text(title)
          } icon: {
            Image(marineIcon: icon).foregroundStyle(marineTheme.colors.accent)
          }
          // Toolbar labels default to icon-only; the text must stay so the screen is still named.
          .labelStyle(.titleAndIcon)
          .marineFont(.headline)
          .accessibilityAddTraits(.isHeader)
        }
      }
  }
}

extension View {
  /// Inline navigation title with the category icon in the theme accent color.
  func marineInlineTitle(_ title: LocalizedStringKey, icon: MarineIcon) -> some View {
    modifier(MarineInlineTitleModifier(title: title, icon: icon))
  }
}
