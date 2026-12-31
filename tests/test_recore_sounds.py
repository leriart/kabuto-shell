"""Contrato de los sonidos ReCore (RECORD Signal Pack, CC0 1.0).

- assets/sounds/recore/ contiene los 32 WAV originales de la raíz del RECORD
  Signal Pack de leriart/ReCord, su LICENSE.txt CC0 y manifest.json, sin sets
  de terceros (Kenney, uisfx).
- integration/sounds/recore/ es un tema de sonido XDG/KDE «ReCore» con
  index.theme, LICENSE.txt y copias reales (no symlinks) en stereo/: los
  nombres originales del pack y los eventos estándar de KDE/XDG.
- Cada WAV del tema es copia byte a byte de un WAV del pack CC0.
"""

from __future__ import annotations

import hashlib
import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = REPOSITORY_ROOT / "assets" / "sounds" / "recore"
THEME_DIR = REPOSITORY_ROOT / "integration" / "sounds" / "recore"
STEREO_DIR = THEME_DIR / "stereo"

# Los 32 WAV de la raíz de leriart/ReCord/sounds.
PACK_WAVS = (
    "back",
    "boot",
    "camera-off",
    "camera-on",
    "clip",
    "close",
    "deafen",
    "disconnect",
    "error",
    "hover",
    "join",
    "leave",
    "mention",
    "mute",
    "navigate",
    "open",
    "ptt-off",
    "ptt-on",
    "receive",
    "reconnect",
    "reply",
    "ring",
    "select",
    "send",
    "stage",
    "stream-off",
    "stream-on",
    "success",
    "toggle",
    "type",
    "undeafen",
    "unmute",
)

# Eventos estándar de KDE ocean que pide el contrato.
STANDARD_EVENTS = (
    "alarm-clock-elapsed",
    "audio-volume-change",
    "battery-caution",
    "battery-full",
    "battery-low",
    "bell-window-system",
    "bell",
    "button-pressed-modifier",
    "button-pressed",
    "complete-media-burn",
    "complete-media-error",
    "completion-fail",
    "completion-partial",
    "completion-rotation",
    "completion-success",
    "desktop-login",
    "desktop-logout",
    "device-added",
    "device-removed",
    "dialog-error-critical",
    "dialog-error-serious",
    "dialog-error",
    "dialog-information",
    "dialog-question",
    "dialog-warning-auth",
    "dialog-warning",
    "game-over-loser",
    "game-over-winner",
    "media-insert-request",
    "message-attention",
    "message-contact-in",
    "message-contact-out",
    "message-highlight",
    "message-new-email",
    "message-new-instant",
    "message-sent-instant",
    "outcome-failure",
    "outcome-success",
    "phone-incoming-call",
    "power-plug",
    "power-unplug",
    "service-login",
    "service-logout",
    "theme-demo",
    "trash-empty",
)

EXTRA_EVENTS = (
    "system-ready",
    "window-attention",
    "window-new",
    "window-close",
    "window-slide-in",
    "window-slide-out",
    "window-question",
    "camera-shutter",
    "screen-capture",
    "suspend-start",
    "suspend-stop",
    "suspend-error",
    "network-connectivity-established",
    "network-connectivity-lost",
)

SHELL_EVENTS = (
    "audio-volume-change",
    "dialog-error",
    "dialog-warning",
    "dialog-information",
    "completion-success",
    "message-new-instant",
)

ALLOWED_SOURCE_FILES = {
    *(f"{name}.wav" for name in PACK_WAVS),
    "LICENSE.txt",
    "manifest.json",
    "README.md",
}

SAFE_WAV_NAME = re.compile(r"^[a-z0-9][a-z0-9-]*\.wav$")


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def parse_index_theme(path: Path) -> dict[str, dict[str, str]]:
    sections: dict[str, dict[str, str]] = {}
    current = ""
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            current = line[1:-1].strip()
            sections.setdefault(current, {})
            continue
        if "=" in line and current:
            key, value = line.split("=", 1)
            sections[current][key.strip()] = value.strip()
    return sections


def is_riff_wave(path: Path) -> bool:
    data = path.read_bytes()[:12]
    return (
        len(data) == 12
        and data[0:4] == b"RIFF"
        and data[8:12] == b"WAVE"
    )


def test_source_pack_files_exist_and_are_wav() -> None:
    assert SOURCE_DIR.is_dir(), "falta assets/sounds/recore"
    for name in PACK_WAVS:
        wav = SOURCE_DIR / f"{name}.wav"
        assert wav.is_file(), f"falta el WAV origen {wav.name}"
        assert not wav.is_symlink(), f"{wav.name} no debe ser un symlink"
        assert wav.stat().st_size > 1024, f"{wav.name} es demasiado pequeño"
        assert is_riff_wave(wav), f"{wav.name} no tiene cabecera RIFF/WAVE"


def test_source_pack_has_no_third_party_sets_or_junk() -> None:
    entries = {entry.name for entry in SOURCE_DIR.iterdir()}
    assert entries == ALLOWED_SOURCE_FILES, (
        "assets/sounds/recore debe contener sólo los WAV originales y sus "
        f"metadatos; sobran/faltan: {sorted(entries ^ ALLOWED_SOURCE_FILES)}"
    )
    for entry in SOURCE_DIR.iterdir():
        assert entry.is_file() and not entry.is_symlink(), entry.name
        if entry.name.endswith(".wav"):
            assert SAFE_WAV_NAME.match(entry.name), entry.name


def test_source_license_is_cc0_and_credits_leriart() -> None:
    license_text = read(SOURCE_DIR / "LICENSE.txt")
    assert "CC0 1.0" in license_text
    assert "leriart" in license_text.lower()
    assert "RECORD Signal Pack" in license_text
    assert "not contain audio extracted" in license_text

    theme_license = read(THEME_DIR / "LICENSE.txt")
    assert "CC0 1.0" in theme_license
    assert "leriart" in theme_license.lower()


def test_source_manifest_is_the_cc0_pack() -> None:
    import json

    manifest = json.loads(read(SOURCE_DIR / "manifest.json"))
    assert manifest["name"] == "RECORD Signal Pack"
    assert manifest["license"] == "CC0-1.0"
    assert "synthesized" in manifest["description"].lower()
    # Los sets con créditos de terceros no deben venir copiados en el árbol.
    for name in PACK_WAVS:
        assert (SOURCE_DIR / f"{name}.wav").is_file()


def test_source_readme_documents_provenance() -> None:
    readme = read(SOURCE_DIR / "README.md")
    assert "leriart/ReCord" in readme
    assert "CC0 1.0" in readme
    assert "ReCore" in readme
    assert "no contiene audio extraído" in readme.lower() or (
        "no contiene audio extraido" in readme.lower()
    )


def test_theme_index_theme_contract() -> None:
    theme_index = THEME_DIR / "index.theme"
    assert theme_index.is_file(), "falta integration/sounds/recore/index.theme"
    sections = parse_index_theme(theme_index)
    assert "Sound Theme" in sections, "falta la sección [Sound Theme]"
    sound_theme = sections["Sound Theme"]
    assert sound_theme.get("Name") == "ReCore"
    assert sound_theme.get("Directories") == "stereo"
    inherits = [
        item.strip()
        for item in sound_theme.get("Inherits", "").split(",")
        if item.strip()
    ]
    assert "ocean" in inherits and "freedesktop" in inherits
    assert sound_theme.get("Comment"), "el tema debe describirse"
    assert "stereo" in sections
    assert (THEME_DIR / "README.md").is_file()
    theme_readme = read(THEME_DIR / "README.md")
    assert "CC0 1.0" in theme_readme
    assert "leriart/ReCord" in theme_readme


def test_stereo_dir_has_only_safe_real_wavs() -> None:
    assert STEREO_DIR.is_dir(), "falta integration/sounds/recore/stereo"
    entries = sorted(STEREO_DIR.iterdir())
    assert entries, "stereo/ está vacío"
    for entry in entries:
        assert entry.is_file(), f"{entry.name} no es un archivo regular"
        assert not entry.is_symlink(), f"{entry.name} es un symlink"
        assert SAFE_WAV_NAME.match(entry.name), (
            f"nombre de evento inseguro o no canónico: {entry.name}"
        )
        assert entry.name == entry.name.lower()
        assert entry.stat().st_size > 1024, f"{entry.name} es demasiado pequeño"
        assert is_riff_wave(entry), f"{entry.name} no tiene cabecera RIFF/WAVE"


def test_pack_original_names_are_preserved_byte_for_byte() -> None:
    for name in PACK_WAVS:
        dest = STEREO_DIR / f"{name}.wav"
        assert dest.is_file(), f"falta el nombre original {dest.name} en stereo/"
        assert dest.read_bytes() == (SOURCE_DIR / f"{name}.wav").read_bytes(), (
            f"{dest.name} no es copia del WAV original del pack"
        )


def test_standard_and_extra_events_exist_and_are_pack_copies() -> None:
    pack_hashes = {
        sha256(SOURCE_DIR / f"{name}.wav") for name in PACK_WAVS
    }
    for event in STANDARD_EVENTS + EXTRA_EVENTS:
        wav = STEREO_DIR / f"{event}.wav"
        assert wav.is_file(), f"falta el evento estándar {event}.wav"
        assert not wav.is_symlink()
        assert sha256(wav) in pack_hashes, (
            f"{wav.name} no es copia byte a byte de un WAV del pack CC0"
        )


def test_shell_events_are_present() -> None:
    for event in SHELL_EVENTS:
        wav = STEREO_DIR / f"{event}.wav"
        assert wav.is_file(), f"falta el evento del shell {event}.wav"
        assert is_riff_wave(wav)


def test_no_third_party_audio_in_theme() -> None:
    pack_hashes = {
        sha256(SOURCE_DIR / f"{name}.wav") for name in PACK_WAVS
    }
    stereo_names = {entry.name for entry in STEREO_DIR.iterdir()}
    assert stereo_names <= {
        *(f"{name}.wav" for name in PACK_WAVS),
        *(f"{event}.wav" for event in STANDARD_EVENTS + EXTRA_EVENTS),
    }
    for wav in STEREO_DIR.iterdir():
        assert sha256(wav) in pack_hashes, (
            f"{wav.name} no procede del RECORD Signal Pack CC0 de leriart"
        )
