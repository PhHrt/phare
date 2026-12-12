import AppKit
import PhareCore
import SwiftUI

extension IslandModel {
    func startPrompter() {
        prompter = PrompterClock(speed: Prefs.prompterSpeed)
        // Deux secondes pour regarder la caméra avant que le texte ne bouge.
        prompter.play(at: Date(), after: 2)
        isExpanded = false
        prompterOn = true
        DebugLog.write("prompteur: démarré")
    }

    func stopPrompter() {
        prompterOn = false
        isExpanded = false
        DebugLog.write("prompteur: arrêté")
    }

    func togglePrompterPause() { prompter.toggle(at: Date(), maxOffset: prompterMaxOffset) }

    func changePrompterSpeed(by steps: Double) {
        prompter.setSpeed(prompter.speed + steps * PrompterClock.speedStep, at: Date(), maxOffset: prompterMaxOffset)
        Prefs.prompterSpeed = prompter.speed
    }

    func nudgePrompter(by delta: Double) { prompter.nudge(by: delta, at: Date(), maxOffset: prompterMaxOffset) }
}
