//
//  RouteListView.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

@MainActor
struct RouteListView: View {
  @Environment(\.marineTheme) private var marineTheme
  @Environment(RouteService.self) private var routeService
  @Environment(ChartViewModel.self) private var chartViewModel
  @Environment(PanelManagerViewModel.self) private var panelManager

  @State private var routeToDelete: Route?
  @State private var activeError: (any Error)?

  var body: some View {
    List {
      Section {
        if routeService.currentRoutes.isEmpty {
          Text("No saved routes yet")
            .foregroundStyle(.secondary)
            .marineFont(.body)
            .listRowBackground(Color.clear)
            .marineListCell()
        } else {
          ForEach(routeService.currentRoutes) { route in
            NavigationLink(value: PanelManagerViewModel.CommandDestination.routeDetail(route.id)) {
              RouteRowView(route: route)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
              // The route being sailed cannot be deleted: no action rather than one that ends in an error.
              if route.id != routeService.lockedRouteID {
                Button(role: .destructive) {
                  routeToDelete = route
                } label: {
                  Label("Delete", systemImage: MarineIcon.delete.rawValue)
                }
                .tint(marineTheme.colors.destructive)
              }
            }
            .marineListCell()
          }
        }
      } header: {
        Text("Saved Routes").marineSectionHeader()
      }
    }
    .listStyle(.insetGrouped)
    .marineListBackground()
    .navigationTitle("Routes")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button {
          startRouteBuilding()
        } label: {
          Image(marineIcon: .add)
        }
      }
    }
    .environment(\.defaultMinListRowHeight, marineTheme.minTouchTarget)
    .alert(
      "Delete Route?",
      isPresented: Binding(
        get: { routeToDelete != nil },
        set: { if !$0 { routeToDelete = nil } }
      ),
      presenting: routeToDelete
    ) { route in
      Button("Delete", role: .destructive) {
        delete(route)
      }
      Button("Cancel", role: .cancel) {
        routeToDelete = nil
      }
    } message: { _ in
      Text("Are you sure you want to delete this route? This action cannot be undone.")
    }
    .alert(
      "Error",
      isPresented: Binding(
        get: { activeError != nil },
        set: { if !$0 { activeError = nil } }
      ),
      presenting: activeError
    ) { _ in
      Button("OK", role: .cancel) { }
    } message: { error in
      Text(error.localizedDescription)
    }
  }

  // MARK: - Actions

  /// Hands the screen over to the chart: the panel is suspended (path preserved) while the user places points,
  /// then resumed on the new route's detail, or on this list if the creation is cancelled.
  private func startRouteBuilding() {
    let panelManager = self.panelManager
    chartViewModel.startRouteBuilding(
      routeService: routeService,
      onCancel: { [weak panelManager] in
        panelManager?.resumePanel()
      },
      onSaved: { [weak panelManager] route in
        panelManager?.commandPath.append(.routeDetail(route.id))
        panelManager?.resumePanel()
      }
    )
    panelManager.suspendPanel()
  }

  private func delete(_ route: Route) {
    let routeService = self.routeService
    Task { [weak routeService] in
      do {
        try await routeService?.deleteRoute(id: route.id)
      } catch {
        activeError = error
      }
    }
  }
}

// MARK: - Row

private struct RouteRowView: View {
  let route: Route
  @Environment(\.locale) private var locale

  var body: some View {
    HStack(spacing: MarineTheme.Spacing.medium) {
      Image(marineIcon: .route)
        .foregroundStyle(route.displayColor)
        .marineFont(.body)

      VStack(alignment: .leading, spacing: MarineTheme.Spacing.tiny) {
        Text(route.name)
          .foregroundStyle(.primary)
          .marineFont(.body)

        Text(subtitle)
          .foregroundStyle(.secondary)
          .marineFont(.caption)
      }

      Spacer()

      if !route.isVisible {
        Image(marineIcon: .visibilityOff)
          .foregroundStyle(.secondary)
          .marineFont(.body)
      }
    }
  }

  private var subtitle: String {
    let count = route.points.count
    let pointsText = String(localized: "\(count) points")
    guard let total = route.totalDistance else { return pointsText }
    return "\(pointsText) · \(total.marineNauticalMilesFormatted(locale: locale))"
  }
}
