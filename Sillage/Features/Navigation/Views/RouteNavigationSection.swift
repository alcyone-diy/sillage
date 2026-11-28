//
//  RouteNavigationSection.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

/// "Start Route" entry for an idle route, or the live controls (next / previous / direct to / reverse / stop) when this
/// route is the one being sailed. Reads the navigation state straight from `ActiveRouteService` (no middleman ViewModel).
@MainActor
struct RouteNavigationSection: View {
  let route: Route

  @Environment(\.marineTheme) private var marineTheme
  @Environment(ActiveRouteService.self) private var activeRouteService

  var body: some View {
    Section {
      if let resolved = activeRouteService.resolved, resolved.route.id == route.id {
        activeControls(for: resolved)
      } else {
        NavigationLink(value: PanelManagerViewModel.CommandDestination.routeStart(route.id)) {
          Label("Start Route", systemImage: MarineIcon.start.rawValue)
            .marineFont(.body)
        }
        .marineListCell()
      }
    } header: {
      Text("Navigation").marineSectionHeader()
    }
  }

  @ViewBuilder
  private func activeControls(for resolved: ResolvedActiveRoute) -> some View {
    let targetName = resolved.target.displayName(ordinal: resolved.progress.targetIndex + 1)

    VStack(alignment: .leading, spacing: MarineTheme.Spacing.tiny) {
      Text("Heading to \(targetName)")
        .marineFont(.body)
      Text("Waypoint \(resolved.targetPosition) of \(resolved.pointCount)")
        .foregroundStyle(.secondary)
        .marineFont(.caption)
    }
    .marineListCell()

    Button {
      activeRouteService.nextWaypoint()
    } label: {
      Label("Next Waypoint", systemImage: MarineIcon.nextWaypoint.rawValue)
        .marineFont(.body)
    }
    .disabled(resolved.isLastLeg)
    .marineListCell()

    Button {
      activeRouteService.previousWaypoint()
    } label: {
      Label("Previous Waypoint", systemImage: MarineIcon.previousWaypoint.rawValue)
        .marineFont(.body)
    }
    .disabled(resolved.progress.targetIndex == 0)
    .marineListCell()

    Menu {
      ForEach(Array(resolved.travelPoints.enumerated()), id: \.element.id) { index, point in
        Button("\(index + 1). \(point.displayName(ordinal: index + 1))") {
          activeRouteService.directTo(index: index)
        }
      }
    } label: {
      Label("Direct To", systemImage: MarineIcon.directTo.rawValue)
        .marineFont(.body)
    }
    .marineListCell()

    Button {
      activeRouteService.reverse()
    } label: {
      Label("Reverse Direction", systemImage: MarineIcon.reverse.rawValue)
        .marineFont(.body)
    }
    .marineListCell()

    Button(role: .destructive) {
      activeRouteService.stopRoute()
    } label: {
      Label("Stop Route", systemImage: MarineIcon.stop.rawValue)
        .marineFont(.body)
        .foregroundStyle(marineTheme.colors.destructive)
    }
    .marineListCell()
  }
}
