"""Cola de notificaciones activas, reemplazos y acciones múltiples.

El servidor conserva todas las notificaciones vivas (no descarta las
anteriores al llegar una nueva). El chip las recorre en orden FIFO y avanza al
expirar/cerrarse/pulsarse; el historial puede invocar acciones de cualquier
notificación viva por su entryId y ``mergeTrackedNotifications`` recupera todas
al recargar con ``keepOnReload``.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SHELL = REPOSITORY_ROOT / "shell.qml"
CHIP = REPOSITORY_ROOT / "modules" / "bar" / "NotificationChip.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
HISTORY = REPOSITORY_ROOT / "modules" / "secondmenu" / "NotificationHistory.qml"


def _read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _between(source: str, start: str, end: str) -> str:
    begin = source.index(start)
    finish = source.index(end, begin)
    return source[begin:finish]


def _server_handler(shell: str) -> str:
    start = shell.index("NotificationServer {")
    end = shell.index("\n    // Historial", start)
    return shell[start:end]


def test_new_notifications_do_not_dismiss_previous_ones() -> None:
    handler = _server_handler(_read(SHELL))

    assert "notification.tracked = true" in handler
    assert "trackedNotifications.values" not in handler
    assert ".dismiss()" not in handler
    assert "item.dismiss" not in handler


def test_live_notifications_map_keeps_every_entry_until_it_closes() -> None:
    shell = _read(SHELL)
    attach = _between(
        shell, "function attachLiveNotification(", "\n    function updateHistoryEntry"
    )
    closed = _between(
        shell, "function handleNotificationClosed(", "\n    function attachLiveNotification"
    )

    # El mapa se copia y se añade la entrada nueva sin borrar las anteriores.
    assert "Object.assign({}," in attach
    assert "shellRoot.quickState.liveNotifications || {}" in attach
    assert "const live = {};" not in attach
    # Cierre de una notificación: se elimina sólo su entrada y se recalcula
    # la principal heredada (liveEntryId/liveActions).
    assert "delete live[key]" in closed
    assert "shellRoot.quickState.liveNotifications = live" in closed
    assert "shellRoot.refreshPrimaryLiveNotification()" in closed
    assert "shellRoot.quickState.liveRevision += 1" in closed
    # El cierre se engancha desde el lifecycle de la notificación, también
    # para las recuperadas tras keepOnReload.
    assert "notification.closed.connect" in shell
    assert "shellRoot.hookNotificationClosed(notification)" in attach


def test_replacements_update_the_existing_history_entry() -> None:
    shell = _read(SHELL)
    handler = _server_handler(shell)
    record = _between(
        shell, "function recordNotification(", "\n    // Al recargar con keepOnReload"
    )

    assert "const replacement =" in handler
    assert "shellRoot.findLiveEntryId(notification)" in handler
    assert "shellRoot.recordNotification(notification)" in handler
    # Mismo objeto/id viva: se conserva el entryId y se actualiza la entrada.
    assert "makeHistoryEntry(notification, timestamp, forcedEntryId)" in shell
    assert "const existingId = shellRoot.findLiveEntryId(notification)" in record
    assert "shellRoot.updateHistoryEntry(updated)" in record
    assert "shellRoot.attachLiveNotification(notification, existingId)" in record
    assert "forcedEntryId && forcedEntryId.length > 0" in shell
    # Quickshell actualiza en sitio (replaces_id) sin emitir onNotification:
    # los cambios de propiedades se reflejan con un debounce.
    assert '"summaryChanged"' in shell
    assert '"actionsChanged"' in shell
    assert "function queueNotificationUpdate(notification)" in shell
    assert "id: notificationUpdateTimer" in shell
    assert "function flushNotificationUpdates()" in shell


def test_merge_tracked_notifications_recovers_every_live_notification() -> None:
    shell = _read(SHELL)
    merge = _between(
        shell, "function mergeTrackedNotifications()", "\n    function persistNotification"
    )

    assert "trackedNotifications" in merge
    assert "values.slice()" in merge
    assert "for (const notification of tracked)" in merge
    assert "tracked[tracked.length - 1]" not in merge
    # No enlaza dos vivas al mismo entryId del historial.
    assert "claimed" in merge
    assert "shellRoot.attachLiveNotification(notification, matched)" in merge
    assert "shellRoot.recordNotification(notification)" in merge


def test_actions_can_be_queried_and_invoked_for_any_live_entry() -> None:
    shell = _read(SHELL)
    quick_state = _between(shell, "property QtObject quickState", "\n    function setQuickStateValues")
    history = _read(HISTORY)

    assert "function liveNotification(entryId)" in quick_state
    assert "function liveActionsFor(entryId)" in quick_state
    assert "function invokeNotificationAction(entryId, identifier)" in quick_state
    assert "action.invoke()" in quick_state
    assert "liveRevision" in quick_state

    assert "function liveActionsFor(entryId)" in history
    assert "root.quickState.liveActionsFor(id)" in history
    assert "root.quickState.invokeNotificationAction(targetId, actionId)" in history
    assert "entryLiveActions" in history
    assert "entryItem.entryIdText" in history
    assert "root.invokeLiveAction(" in history
    # La fila inferior de la última viva y la compatibilidad se conservan.
    assert "liveEntryId" in history
    assert "liveActions" in history
    assert "invokeLiveAction" in history
    assert "root.collapsedInlineExtra" in history


def test_chip_queues_every_active_notification_and_advances() -> None:
    chip = _read(CHIP)
    timer = _between(chip, "id: expireTimer", "function notificationIndex")

    assert "readonly property int queueCount" in chip
    assert "property int currentNotificationId: -1" in chip
    assert "return list[0];" in chip
    assert "values[values.length - 1]" not in chip
    assert "readonly property int queueIndex" in chip
    # Avance al expirar/cerrarse o al pulsar: se captura el aviso actual antes
    # de elegir la siguiente (cambiar el id reengancha root.notification al
    # siguiente) y se actúa sobre el capturado, no sobre el nuevo.
    assert "function selectNextBeforeRemoval()" in chip
    assert "function advanceAfterExpire()" in chip
    assert "function dismissCurrentNotification()" in chip
    expire_fn = _between(
        chip, "function advanceAfterExpire()", "function dismissCurrentNotification"
    )
    assert "const target = root.notification;" in expire_fn
    assert expire_fn.index("const target = root.notification;") < expire_fn.index(
        "root.selectNextBeforeRemoval();"
    )
    assert expire_fn.index("root.selectNextBeforeRemoval();") < expire_fn.index(
        "target.expire();"
    )
    dismiss_fn = _between(
        chip, "function dismissCurrentNotification()", "function showNextNotification"
    )
    assert "const target = root.notification;" in dismiss_fn
    assert dismiss_fn.index("const target = root.notification;") < dismiss_fn.index(
        "root.selectNextBeforeRemoval();"
    )
    assert dismiss_fn.index("root.selectNextBeforeRemoval();") < dismiss_fn.index(
        "target.dismiss();"
    )
    assert "root.notification.expire()" not in chip
    assert "root.notification.dismiss()" not in chip
    # El clic delega en el helper que captura el aviso actual.
    click = _between(chip, "MouseArea {", "// En vertical el chip")
    assert "root.dismissCurrentNotification();" in click
    # expireTimeout 0 no bloquea la cola: rota sin cerrarla si hay más.
    assert "if (timeout === 0)" in timer
    assert "root.showNextNotification()" in timer
    assert "root.advanceAfterExpire()" in timer
    assert "function showNextNotification()" in chip
    assert "if (root.queueCount <= 1)" in chip
    assert "root.queueFallbackInterval" in chip
    # El temporizador no se reinicia con cualquier alta/baja de la cola: sólo
    # al cambiar el aviso actual o al pasar la cola de vacía a un único aviso.
    assert "onNotificationChanged: root.restartExpireTimer()" in chip
    assert "onQueueCountChanged: root.restartExpireTimer()" not in chip
    assert "property int previousQueueCount: 0" in chip
    queue_changed = _between(chip, "onQueueCountChanged: {", "HoverHandler {")
    assert "const wasEmpty = root.previousQueueCount === 0;" in queue_changed
    assert "root.previousQueueCount = root.queueCount;" in queue_changed
    assert "if (wasEmpty && root.queueCount === 1)" in queue_changed
    assert "root.restartExpireTimer()" in queue_changed
    # La pausa por hover y expireTimeout 0 se conservan en restartExpireTimer.
    restart = _between(chip, "function restartExpireTimer()", "onNotificationChanged:")
    assert "if (!root.notification || chipHover.hovered)" in restart
    assert "if (!isFinite(timeout) || timeout < 0)" in restart
    assert "if (root.queueCount <= 1)" in restart
    assert "expireTimer.interval = root.queueFallbackInterval;" in restart


def test_chip_shows_a_discreet_queue_indicator_in_both_orientations() -> None:
    chip = _read(CHIP)

    assert "id: queueIndicator" in chip
    assert "visible: !root.vertical && root.queueCount > 1" in chip
    assert 'text: root.queueIndex + "/" + root.queueCount' in chip
    assert "id: queueBadge" in chip
    assert "visible: root.vertical && root.queueCount > 1 && root.active" in chip
    assert "Theme.textDim" in chip
    assert "Theme.m3Primary" in chip
    assert "Theme.m3OnPrimary" in chip
    # Sigue integrado en la barra, sin overlay toast aparte.
    assert "NotificationToast" not in chip
    assert "NotificationToast" not in _read(BAR)


def test_dnd_sound_and_history_contract_survive_the_queue() -> None:
    shell = _read(SHELL)
    handler = _server_handler(shell)
    bar = _read(BAR)

    record_at = handler.index("shellRoot.recordNotification(notification)")
    sound_at = handler.index("if (!quickState.doNotDisturb)")
    assert record_at < sound_at
    assert "shellRoot.playEventSound(" in handler
    assert "soundPrefs.notificationVolume" in handler
    assert "NotificationUrgency.Critical" in handler
    assert "notificationVisible:" in bar
    assert "!(bar.quickState && bar.quickState.doNotDisturb)" in bar
    assert "suppressed:" in bar
