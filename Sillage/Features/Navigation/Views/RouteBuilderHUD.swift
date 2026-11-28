//
//  RouteBuilderHUD.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import SwiftUI
import CoreLocation

/// Overlay driving on-chart route creation: aiming crosshair, leg telemetry from the last point,
/// and a bottom card with large `Undo` / `Add Point` controls (Glove Mode friendly).
public struct RouteBuilderHUD: View {
  @Environment(ChartViewModel.self) private var chartViewModel
  @Environment(WaypointService.self) private var waypointService
  @Environment(PanelManagerViewModel.self) private var panelManagerViewModel: PanelManagerViewModel?
  @Environment(\.marineTheme) private var marineTheme
  @Environment(\.physicalSafeArea) private var physicalSafeArea

  @State private var showDiscardConfirmation = false
  /// Bumped on every rejected "Add Point" so the haptic and the transient warning fire even on repeated rejections.
  @State private var duplicateRejectionCount = 0
  @State private var isDuplicateWarningVisible = false

  public init() {}

  public var body: some View {
    let builder = chartViewModel.routeBuilderViewModel

    ZStack {
      MarineCrosshairView.targetAiming(theme: marineTheme)

      VStack {
        RouteBuilderSightlineView(chartViewModel: chartViewModel, builder: builder)
          .padding(.top, physicalSafeArea.top + MarineTheme.Spacing.hudCardTopPadding)

        Spacer()

        MarineActionConfirmationCard(
          cancelTitle: "Cancel",
          onCancel: { requestCancel(builder) },
          confirmTitle: "Finish",
          isConfirmDisabled: !builder.canFinish,
          onConfirm: { builder.finish() },
          onHeightChange: { height in
            panelManagerViewModel?.actionConfirmationCardHeight = height
            panelManagerViewModel?.actionConfirmationCardBottomPadding = MarineTheme.Spacing.overlayCardBottom
          },
          headerContent: {
            RouteBuilderCardHeader(
              builder: builder,
              chartViewModel: chartViewModel,
              waypointService: waypointService,
              showsDuplicateWarning: isDuplicateWarningVisible,
              onAddPoint: { addPoint(to: builder) }
            )
          }
        )
        .padding(.horizontal, MarineTheme.Spacing.medium)
        .padding(.bottom, MarineTheme.Spacing.overlayCardBottom)
      }
    }
    // Must ignore all safe areas so the crosshair center matches the MapLibreView center beneath it.
    .ignoresSafeArea()
    // A silent refusal is dangerous with gloves or in a seaway: the user must feel that the tap was rejected.
    .sensoryFeedback(.warning, trigger: duplicateRejectionCount)
    .task(id: duplicateRejectionCount) {
      guard duplicateRejectionCount > 0 else { return }
      isDuplicateWarningVisible = true
      try? await Task.sleep(for: .seconds(2))
      guard !Task.isCancelled else { return }
      isDuplicateWarningVisible = false
    }
    .alert("Discard Route?", isPresented: $showDiscardConfirmation) {
      Button("Discard", role: .destructive) {
        builder.cancel()
      }
      Button("Keep Editing", role: .cancel) { }
    } message: {
      Text("The points you placed will be lost.")
    }
    .alert(
      "Unable to Save Route",
      isPresented: Binding(
        get: { builder.saveError != nil },
        set: { if !$0 { builder.saveError = nil } }
      )
    ) {
      Button("OK", role: .cancel) { }
    } message: {
      Text(builder.saveError?.localizedDescription ?? "")
    }
  }

  // MARK: - Actions

  /// Asks for confirmation only when there is something to lose.
  private func requestCancel(_ builder: RouteBuilderViewModel) {
    if builder.points.isEmpty {
      builder.cancel()
    } else {
      showDiscardConfirmation = true
    }
  }

  /// Reads the crosshair position and map scale here (an action, not `body`) so the HUD never observes them.
  private func addPoint(to builder: RouteBuilderViewModel) {
    let outcome = builder.addPoint(
      at: chartViewModel.centerCoordinate,
      snappingTo: waypointService.currentWaypoints,
      snapRadius: RouteBuilderViewModel.snapRadius(
        mapScale: chartViewModel.mapScale,
        isGloveMode: marineTheme.isGloveMode
      )
    )
    switch outcome {
    case .added:
      isDuplicateWarningVisible = false
    case .duplicateOfLastPoint:
      duplicateRejectionCount += 1
    case .invalidCoordinate, .sessionNotReady:
      break
    }
  }
}

// MARK: - Card Header

private struct RouteBuilderCardHeader: View {
  let builder: RouteBuilderViewModel
  let chartViewModel: ChartViewModel
  let waypointService: WaypointService
  let showsDuplicateWarning: Bool
  let onAddPoint: () -> Void

  var body: some View {
    VStack(spacing: MarineTheme.Spacing.small) {
      RouteBuilderStatusLine(
        builder: builder,
        chartViewModel: chartViewModel,
        waypointService: waypointService,
        showsDuplicateWarning: showsDuplicateWarning
      )

      HStack(spacing: MarineTheme.Spacing.medium) {
        Button {
          builder.undoLastPoint()
        } label: {
          Label("Undo", systemImage: MarineIcon.undo.rawValue)
        }
        .buttonStyle(MarineButtonStyle(.secondary))
        .disabled(!builder.canUndo)

        Button(action: onAddPoint) {
          Label("Add Point", systemImage: MarineIcon.add.rawValue)
        }
        .buttonStyle(MarineButtonStyle(.primary))
        .disabled(builder.isSaving)
      }
    }
  }
}

// MARK: - Status Line

/// Isolated sub-view: it alone reads the crosshair position and map scale (≈10 Hz while panning),
/// so the card, its buttons and the alerts are not re-evaluated on every camera update.
private struct RouteBuilderStatusLine: View {
  let builder: RouteBuilderViewModel
  let chartViewModel: ChartViewModel
  let waypointService: WaypointService
  let showsDuplicateWarning: Bool

  @Environment(\.marineTheme) private var marineTheme
  @Environment(\.locale) private var locale

  var body: some View {
    VStack(spacing: MarineTheme.Spacing.tiny) {
      if showsDuplicateWarning {
        Text("Same position as the previous point")
          .foregroundStyle(marineTheme.colors.warning)
      } else if let snapTarget {
        Text("Next point snaps to \(snapTarget.name)")
          .foregroundStyle(marineTheme.colors.accent)
      } else if builder.points.isEmpty {
        Text("Aim the crosshair, then tap Add Point")
          .foregroundStyle(marineTheme.colors.textSecondary)
      } else if let total = builder.draftDistance {
        Text("\(builder.points.count) points · \(total.marineNauticalMilesFormatted(locale: locale))")
          .foregroundStyle(marineTheme.colors.textSecondary)
      } else {
        Text("\(builder.points.count) point · add at least one more")
          .foregroundStyle(marineTheme.colors.textSecondary)
      }
    }
    .marineFont(.subheadline)
    .multilineTextAlignment(.center)
  }

  private var snapTarget: Waypoint? {
    guard let radius = RouteBuilderViewModel.snapRadius(
      mapScale: chartViewModel.mapScale,
      isGloveMode: marineTheme.isGloveMode
    ) else {
      return nil
    }
    return RouteBuilderViewModel.nearestWaypoint(
      to: chartViewModel.centerCoordinate,
      in: waypointService.currentWaypoints,
      within: radius
    )
  }
}

// MARK: - Sightline

/// Isolated sub-view so the high-frequency crosshair updates never invalidate the card.
private struct RouteBuilderSightlineView: View {
  let chartViewModel: ChartViewModel
  let builder: RouteBuilderViewModel

  var body: some View {
    // Distance/bearing from the last placed point is the next leg; before any point exists, from the vessel.
    MarineLineOfSightHUDView(
      vesselCoordinate: builder.points.last?.coordinate ?? chartViewModel.currentCoordinate,
      targetCoordinate: chartViewModel.centerCoordinate
    )
  }
}
