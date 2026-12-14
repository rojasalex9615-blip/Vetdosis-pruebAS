package io.github.alexcore123r.vetdosis

internal object AssistantPolicy {
    fun showOverlay(foreground: Boolean, interactive: Boolean, locked: Boolean, granted: Boolean) =
        granted && !foreground && interactive && !locked

    fun showShortcut(requested: Boolean, granted: Boolean, overlayActive: Boolean) =
        requested && granted && !overlayActive
}
