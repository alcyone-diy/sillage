//
//  ActiveRouteStatusView.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI

/// Compact chart overlay for the route being sailed: "WP 3/7" badge with the target name (opens the route screen),
/// and the banner raised when a waypoint is passed or the route is finished.
@MainActor
struct ActiveRouteStatusView: View {
  @Environment(\.marineTheme) private var marineTheme
  @Environment(ActiveRouteService.self) private var activeRouteService
  @Environment(ActiveRouteAlertViewModel.self) private var alerts
  @Environment(PanelManagerViewModel.self) private var panelManager

  var body: some View {
    VStack(spacing: MarineTheme.Spacing.small) {
      if let banner = alerts.banner {
        bannerView(banner)
          .transition(.move(edge: .top).combined(with: .opacity))
      }
      if let resolved = activeRouteService.resolved {
        badge(for: resolved)
      }
    }
    .animation(.easeInOut(duration: 0.25), value: alerts.banner)
  }

  private func badge(for resolved: ResolvedActiveRoute) -> some View {
    Button {
      panelManager.openRouteDetailPanel(routeID: resolved.route.id)
    } label: {
      HStack(spacing: MarineTheme.Spacing.small) {
        Image(marineIcon: .route)
        Text("WP \(resolved.targetPosition)/\(resolved.pointCount)")
          .marineFont(.instrumentData)
        Text(resolved.target.displayName(ordinal: resolved.targetPosition))
          .marineFont(.body)
          .lineLimit(1)
      }
      .padding(.horizontal, MarineTheme.Spacing.medium)
      .frame(minHeight: marineTheme.minTouchTarget)
      .background(.ultraThinMaterial, in: Capsule())
    }
    .buttonStyle(.plain)
    .foregroundStyle(.primary)
    .accessibilityLabel(Text("Route navigation, waypoint \(resolved.targetPosition) of \(resolved.pointCount)"))
  }

  private func bannerView(_ banner: ActiveRouteAlertViewModel.Banner) -> some View {
    Button {
      alerts.dismiss()
    } label: {
      VStack(alignment: .leading, spacing: MarineTheme.Spacing.tiny) {
        Text(banner.title)
          .marineFont(.headline)
        Text(banner.detail)
          .marineFont(.body)
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(MarineTheme.Spacing.medium)
      .frame(minHeight: marineTheme.minTouchTarget)
      .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: MarineTheme.Metrics.cornerRadius))
      .overlay {
        // The arrival stands out from a simple passage.
        if banner.isFinal {
          RoundedRectangle(cornerRadius: MarineTheme.Metrics.cornerRadius)
            .stroke(marineTheme.colors.primary, lineWidth: MarineTheme.Metrics.borderWidth * 2)
        }
      }
    }
    .buttonStyle(.plain)
    .foregroundStyle(.primary)
  }
}
