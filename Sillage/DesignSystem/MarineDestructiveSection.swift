//
//  MarineDestructiveSection.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-29.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

/// Dedicated last section holding the delete action of a detail screen, as a full-width list row (large target).
/// The confirmation alert stays with the caller, which knows what the deletion affects.
struct MarineDestructiveSection: View {
  let title: LocalizedStringKey
  var isDisabled: Bool = false
  let action: () -> Void

  var body: some View {
    Section {
      Button(role: .destructive, action: action) {
        Label(title, systemImage: MarineIcon.delete.rawValue)
          .marineFont(.body)
      }
      .disabled(isDisabled)
      .marineListCell()
    }
  }
}
