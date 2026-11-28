//
//  SystemRouteAlertFeedback.swift
//  Alcyone Sillage
//
//  Created by Alcyone on 2026-11-28.
//  Copyright © 2026 Alcyone.
//  This file is released under the MIT License.
//  See LICENSE file in the project root for full license information.
//

import AudioToolbox
import UIKit

/// Route alerts through system sounds and haptics. Deliberately short and distinct from the anchor siren: a passage
/// is information, not an emergency, but it must be noticed on a vibrating deck with wet hands.
@MainActor
public final class SystemRouteAlertFeedback: RouteAlertFeedbackProviding {
  /// System "Tri-tone" style sounds (no bundled asset to ship).
  private static let passageSoundID: SystemSoundID = 1007
  private static let arrivalSoundID: SystemSoundID = 1005

  private let notificationGenerator = UINotificationFeedbackGenerator()

  public init() {}

  public func waypointReached() {
    notificationGenerator.notificationOccurred(.success)
    AudioServicesPlayAlertSound(Self.passageSoundID)
  }

  public func routeCompleted() {
    notificationGenerator.notificationOccurred(.success)
    AudioServicesPlayAlertSound(Self.arrivalSoundID)
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
  }
}
