//
//  ActiveRouteAlertViewModel.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import Foundation
import Observation

/// Turns route progress events into a banner (visual) plus sound and haptic feedback.
@MainActor
@Observable
public final class ActiveRouteAlertViewModel {

  public struct Banner: Equatable, Identifiable, Sendable {
    public let id = UUID()
    public let title: String
    public let detail: String
    /// The route is finished: the banner stays longer, since nothing else on screen announces the arrival.
    public let isFinal: Bool
  }

  public private(set) var banner: Banner?

  @ObservationIgnored private let feedback: any RouteAlertFeedbackProviding
  @ObservationIgnored private let passageDisplayDuration: Duration
  @ObservationIgnored private let finalDisplayDuration: Duration
  @ObservationIgnored private var dismissalTask: Task<Void, Never>?
  @ObservationIgnored private var eventsTask: TaskCancellable?

  public init(
    feedback: any RouteAlertFeedbackProviding,
    passageDisplayDuration: Duration = .seconds(8),
    finalDisplayDuration: Duration = .seconds(30)
  ) {
    self.feedback = feedback
    self.passageDisplayDuration = passageDisplayDuration
    self.finalDisplayDuration = finalDisplayDuration
  }

  /// Starts consuming `events` for the app's lifetime.
  ///
  /// Deliberately not tied to a view: the chart overlay disappears while a confirmation card (waypoint adjustment, route
  /// creation, anchor) is on screen, and a passage reached meanwhile must still sound and vibrate. Pass a stream
  /// obtained *before* the service starts so no event can be missed.
  public func start(events: AsyncStream<ActiveRouteEvent>) {
    eventsTask?.cancel()
    eventsTask = TaskCancellable(Task { @MainActor [weak self] in
      for await event in events {
        guard !Task.isCancelled, let self else { break }
        self.handle(event)
      }
    })
  }

  public func stop() {
    eventsTask?.cancel()
    eventsTask = nil
    dismiss()
  }

  public func handle(_ event: ActiveRouteEvent) {
    switch event {
    case .waypointReached(let reached, let reachedPosition, let next, let nextPosition, _):
      feedback.waypointReached()
      show(Banner(
        title: String(localized: "\(reached.displayName(ordinal: reachedPosition)) reached"),
        detail: String(localized: "Next: \(next.displayName(ordinal: nextPosition))"),
        isFinal: false
      ))
    case .routeCompleted(let routeName):
      feedback.routeCompleted()
      show(Banner(
        title: String(localized: "Route complete"),
        detail: routeName,
        isFinal: true
      ))
    }
  }

  public func dismiss() {
    dismissalTask?.cancel()
    dismissalTask = nil
    banner = nil
  }

  private func show(_ newBanner: Banner) {
    dismissalTask?.cancel()
    banner = newBanner
    let id = newBanner.id
    let duration = newBanner.isFinal ? finalDisplayDuration : passageDisplayDuration
    dismissalTask = Task { [weak self] in
      try? await Task.sleep(for: duration)
      guard !Task.isCancelled else { return }
      // Only the banner this task was started for may be dismissed by it.
      guard self?.banner?.id == id else { return }
      self?.banner = nil
    }
  }
}
