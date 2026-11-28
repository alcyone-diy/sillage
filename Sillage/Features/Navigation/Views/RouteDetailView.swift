//
//  RouteDetailView.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

/// Pushable detail screen of a saved route: name, summary, chart visibility, ordered points and legs.
@MainActor
struct RouteDetailContainer: View {
  @State private var viewModel: RouteDetailViewModel

  init(routeID: String, routeService: RouteService) {
    _viewModel = State(wrappedValue: RouteDetailViewModel(routeID: routeID, routeService: routeService))
  }

  var body: some View {
    RouteDetailView(viewModel: viewModel)
  }
}

@MainActor
struct RouteDetailView: View {
  @Bindable var viewModel: RouteDetailViewModel

  @Environment(\.marineTheme) private var marineTheme
  @Environment(\.locale) private var locale
  @Environment(\.dismiss) private var dismiss
  @Environment(ChartViewModel.self) private var chartViewModel
  @Environment(PanelManagerViewModel.self) private var panelManager

  @State private var showDeleteConfirmation = false

  var body: some View {
    Group {
      if let route = viewModel.route {
        content(for: route)
          .navigationTitle(route.name)
      } else {
        ContentUnavailableView("Route Not Found", systemImage: MarineIcon.route.rawValue)
      }
    }
    .navigationBarTitleDisplayMode(.inline)
    .onDisappear {
      viewModel.commitName()
    }
    .alert("Delete Route?", isPresented: $showDeleteConfirmation) {
      Button("Delete", role: .destructive) {
        Task {
          if await viewModel.deleteRoute() {
            dismiss()
          }
        }
      }
      Button("Cancel", role: .cancel) { }
    } message: {
      Text("Are you sure you want to delete this route? This action cannot be undone.")
    }
    .alert(
      "Error",
      isPresented: Binding(
        get: { viewModel.activeError != nil },
        set: { if !$0 { viewModel.activeError = nil } }
      ),
      presenting: viewModel.activeError
    ) { _ in
      Button("OK", role: .cancel) { }
    } message: { error in
      Text(error.localizedDescription)
    }
  }

  // MARK: - Content

  @ViewBuilder
  private func content(for route: Route) -> some View {
    List {
      nameSection
      summarySection(for: route)
      chartSection(for: route)
      pointsSection(for: route)
      legsSection(for: route)
      deleteSection
    }
    .listStyle(.insetGrouped)
    .marineListBackground()
    .environment(\.defaultMinListRowHeight, marineTheme.minTouchTarget)
  }

  private var nameSection: some View {
    Section {
      TextField("Route name", text: $viewModel.nameDraft)
        .marineFont(.body)
        .submitLabel(.done)
        .onSubmit { viewModel.commitName() }
        .marineListCell()
    } header: {
      Text("Name").marineSectionHeader()
    }
  }

  private func summarySection(for route: Route) -> some View {
    Section {
      LabeledContent("Points", value: "\(route.points.count)")
        .marineFont(.body)
        .marineListCell()
      LabeledContent(
        "Distance",
        value: route.totalDistance?.marineNauticalMilesFormatted(locale: locale) ?? "---"
      )
      .marineFont(.body)
      .marineListCell()
    } header: {
      Text("Summary").marineSectionHeader()
    }
  }

  private func chartSection(for route: Route) -> some View {
    Section {
      Toggle(
        "Show on Chart",
        isOn: Binding(
          get: { route.isVisible },
          set: { viewModel.setVisibility($0) }
        )
      )
      .marineFont(.body)
      .marineListCell()
      .tint(marineTheme.colors.primary)

      if let bounds = route.boundingBox {
        Button {
          // A hidden route would be framed but invisible: make it visible first.
          if !route.isVisible {
            viewModel.setVisibility(true)
          }
          // Same insets as the Go To framing: keeps the route clear of the top HUD and the bottom floating buttons.
          chartViewModel.fitBounds(bounds, padding: MarineTheme.navigationTargetFramingPadding)
          panelManager.closePanel()
        } label: {
          Label("Zoom to Route", systemImage: MarineIcon.route.rawValue)
            .marineFont(.body)
        }
        .marineListCell()
      }
    } header: {
      Text("Chart").marineSectionHeader()
    }
  }

  private func pointsSection(for route: Route) -> some View {
    Section {
      ForEach(Array(route.points.enumerated()), id: \.element.id) { index, point in
        HStack(spacing: MarineTheme.Spacing.medium) {
          Text("\(index + 1)")
            .marineFont(.instrumentData)
            .foregroundStyle(.secondary)

          VStack(alignment: .leading, spacing: MarineTheme.Spacing.tiny) {
            Text(point.displayName(ordinal: index + 1))
              .marineFont(.body)
            Text(point.coordinate, format: CoordinateFormatStyle())
              .foregroundStyle(.secondary)
              .marineFont(.caption)
          }

          Spacer()

          if point.waypointID != nil {
            Image(marineIcon: .waypoint)
              .foregroundStyle(.secondary)
              .marineFont(.body)
          }
        }
        .marineListCell()
      }
    } header: {
      Text("Points").marineSectionHeader()
    }
  }

  private func legsSection(for route: Route) -> some View {
    Section {
      ForEach(route.legs) { leg in
        HStack {
          Text("\(leg.fromIndex + 1) → \(leg.toIndex + 1)")
            .marineFont(.body)

          Spacer()

          Text(leg.bearing?.marineBearingFormatted ?? "---")
            .marineFont(.instrumentData)
            .foregroundStyle(.secondary)

          Text(leg.distance?.marineNauticalMilesFormatted(locale: locale) ?? "---")
            .marineFont(.instrumentData)
        }
        .marineListCell()
      }
    } header: {
      Text("Legs").marineSectionHeader()
    }
  }

  private var deleteSection: some View {
    Section {
      Button(role: .destructive) {
        showDeleteConfirmation = true
      } label: {
        Label("Delete Route", systemImage: MarineIcon.delete.rawValue)
          .marineFont(.body)
      }
      .marineListCell()
    }
  }
}
