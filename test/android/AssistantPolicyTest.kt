package io.github.alexcore123r.vetdosis

// Android policy JVM smoke test. No emulator, framework mocks or live account.
fun main() {
    val values = listOf(false, true)
    for (foreground in values) for (interactive in values) for (locked in values) for (permission in values) {
        val shown = AssistantPolicy.showOverlay(foreground, interactive, locked, permission)
        if (locked || !permission || foreground || !interactive) check(!shown) else check(shown)
    }
    for (requested in values) for (permission in values) for (service in values) {
        val posted = AssistantPolicy.showShortcut(requested, permission, service)
        if (service || !requested || !permission) check(!posted) else check(posted)
    }
    println("24 assistant policy cases passed")
}
