package ru.aniparser.aniparser_mobile

internal fun resumeOAuth(deliver: (() -> Boolean)?, restart: () -> Unit) {
    if (deliver?.invoke() != true) restart()
}
