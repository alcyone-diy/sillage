//
//  MarineIdentitySection.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-29.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

/// Name (and optional description) of an entity on its detail screen.
/// Editing: labelled fields. Reading: only the description, since the screen title already shows the name.
struct MarineIdentitySection: View {
  @Environment(\.marineTheme) private var marineTheme

  let isEditing: Bool
  @Binding var name: String
  /// `nil` for entities without a description (routes).
  var description: Binding<String>? = nil
  /// Trimmed description shown while reading; `nil` hides the section.
  var readOnlyDescription: String? = nil
  /// Called when the keyboard's Done key is pressed on the name field (e.g. to persist the name right away).
  var onNameSubmit: (() -> Void)? = nil

  var body: some View {
    if isEditing {
      Section {
        VStack(alignment: .leading, spacing: MarineTheme.Spacing.small) {
          Text("Name")
            .marineFont(.caption)
            .foregroundStyle(marineTheme.colors.textSecondary)
          TextField("Name", text: $name)
            .marineFont(.body)
            .submitLabel(.done)
            .onSubmit { onNameSubmit?() }
        }
        .marineListCell()

        if let description {
          VStack(alignment: .leading, spacing: MarineTheme.Spacing.small) {
            Text("Description")
              .marineFont(.caption)
              .foregroundStyle(marineTheme.colors.textSecondary)
            MarineExpandingTextEditor(
              placeholder: "Description (Optional)",
              text: description
            )
          }
          .marineListCell()
        }
      }
    } else if let readOnlyDescription {
      Section {
        VStack(alignment: .leading, spacing: MarineTheme.Spacing.small) {
          Text("Description")
            .marineFont(.caption)
            .foregroundStyle(marineTheme.colors.textSecondary)
          Text(readOnlyDescription)
            .marineFont(.body)
            .foregroundStyle(marineTheme.colors.textPrimary)
        }
        .marineListCell()
      }
    }
  }
}
