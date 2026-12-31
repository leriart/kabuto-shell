"""Regresión del aviso de pista nueva en MediaChip.

Al cambiar de reproductor activo no se debe borrar el aviso ni copiar el
título actual como si ya se hubiese mostrado: si el nuevo reproductor ya está
sonando con una pista distinta, esa pista debe anunciarse. Tampoco se debe
repetir el aviso de una pista ya anunciada por señales de metadata.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
MEDIA = REPOSITORY_ROOT / "modules" / "bar" / "MediaChip.qml"


def contents() -> str:
    """Devuelve el contenido del chip de música."""
    return MEDIA.read_text(encoding="utf-8")


def test_titles_are_remembered_per_player() -> None:
    """Cada reproductor tiene su último título anunciado (por dbusName)."""
    media = contents()

    assert "property var announcedTitles: ({})" in media
    assert "function playerKey(p)" in media
    assert "p.dbusName || p.identity" in media
    assert "function wasAnnounced(p, title)" in media
    assert "function rememberAnnounced(p, title)" in media
    assert "announcedTitles[key] === title" in media
    assert "next[key] = title;" in media


def test_show_track_does_not_repeat_an_announced_title() -> None:
    """La misma pista no reactiva el aviso ni reinicia su temporizador."""
    media = contents()
    show = media.split("function showTrack()", 1)[1].split(
        "onPlayerChanged:", 1
    )[0]

    assert "if (title === \"\" || title === lastTitle)" in show
    assert "if (wasAnnounced(player, title))" in show
    assert show.index("wasAnnounced(player, title)") < show.index(
        "hideTimer.restart()"
    )
    assert "rememberAnnounced(player, title);" in show
    assert "shownPlayer = playerKey(player);" in show


def test_player_change_shows_a_playing_unannounced_track() -> None:
    """Cambiar a otro reproductor que ya suena con pista nueva sí avisa."""
    media = contents()
    change = media.split("onPlayerChanged: {", 1)[1].split("Connections {", 1)[0]

    assert "lastTitle = player ?" not in media
    assert "player.isPlaying" in change
    assert "!wasAnnounced(player, title)" in change
    assert "showTrack();" in change
    # El camino de pista nueva actualiza el aviso y sale antes de ocultarlo:
    # si ya estaba visible no hay parpadeo active=false → active=true.
    new_track = change.split("if (title !== \"\" && player.isPlaying", 1)[1]
    new_track = new_track.split("return;", 1)[0]
    assert "showTrack();" in new_track
    assert "active = false" not in new_track


def test_player_change_without_a_new_track_hides_the_stale_notice() -> None:
    """Si el nuevo reproductor no trae pista nueva, se retira el aviso ajeno."""
    media = contents()
    change = media.split("onPlayerChanged: {", 1)[1].split("Connections {", 1)[0]

    assert "if (active && shownPlayer !== playerKey(player))" in change
    assert "active = false;" in change
    assert "hideTimer.stop();" in change
