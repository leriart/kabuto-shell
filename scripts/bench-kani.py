#!/usr/bin/env python3
"""Arnés de benchmark reproducible para el servicio vivo de Kani (Fase 0).

Muestrea un proceso de Kani en ejecución (normalmente el servicio de
usuario ``kabuto-shell.service``) leyendo solo ``/proc/<PID>`` y la
biblioteca estándar de Python: no requiere root ni dependencias externas.

Uso:
    bench-kani.py --service kabuto-shell.service [--seconds N]
                  [--interval S] [--json-out FILE] [--top-threads N]
    bench-kani.py --pid PID [--seconds N] [--interval S]
                  [--json-out FILE] [--top-threads N]

Argumentos:
    --pid PID             PID del proceso a medir (excluyente con --service)
    --service NOMBRE      Unidad systemd de usuario (p. ej.
                          kabuto-shell.service). Se resuelve su MainPID con
                          ``systemctl --user show -p MainPID --value``.
    --seconds N           Duración de la ventana de medición (default: 5)
    --interval S          Intervalo nominal entre muestras (default: 0.5)
    --json-out FILE       Escribe también el resultado en JSON en FILE
    --top-threads N       Hilos a mostrar en el ranking por CPU (default: 8)

Ejemplos:
    # Medición base de 8 s del servicio vivo, con JSON para comparar luego:
    python3 scripts/bench-kani.py --service kabuto-shell.service \\
        --seconds 8 --interval 0.5 --json-out /tmp/kani-bench-baseline.json

    # Medición rápida sobre un PID concreto:
    python3 scripts/bench-kani.py --pid 12345 --seconds 3

    # A través del wrapper fino:
    scripts/bench-kani.sh --service kabuto-shell.service --seconds 8

Qué se mide por muestra (desde /proc/<PID>):
    * VmRSS, VmHWM, RssAnon, RssFile y Threads de ``status``.
    * PSS y Private (Clean/Dirty o Private) de ``smaps_rollup``.
    * utime+stime de ``stat`` y de cada ``task/<TID>/stat`` (+ ``comm``)
      para calcular el % de un núcleo y el ranking de hilos por delta de CPU.
    * fds abiertos cuyo destino sea vídeo/imagen (mp4/webm/mkv/mov/avi/
      png/jpg/jpeg/webp), contados por ruta (detecta decodificación
      duplicada del mismo medio en varias pantallas).

El % de CPU se calcula con el delta real de ticks entre la primera y la
última muestra, ``CLK_TCK`` (os.sysconf) y el tiempo monotónico real de la
ventana, no con el intervalo nominal.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

MEDIA_EXTENSIONS = {
    ".mp4",
    ".webm",
    ".mkv",
    ".mov",
    ".avi",
    ".png",
    ".jpg",
    ".jpeg",
    ".webp",
}


class BenchError(Exception):
    """Error controlado del arnés (mensaje claro, sin traceback)."""


class ProcessGoneError(BenchError):
    """El PID desapareció durante la medición."""


# --------------------------------------------------------------------------
# Lectura de /proc
# --------------------------------------------------------------------------

def _read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except FileNotFoundError as exc:
        raise ProcessGoneError(f"no existe {path}") from exc
    except PermissionError as exc:
        raise BenchError(f"sin permiso para leer {path}") from exc
    except OSError as exc:
        raise BenchError(f"error leyendo {path}: {exc}") from exc


def read_stat(path: Path) -> dict:
    """Lee un fichero ``stat`` (proceso o hilo).

    Devuelve comm, utime, stime y num_threads. El campo comm va entre
    paréntesis y puede contener espacios/paréntesis, por lo que se parsea
    entre el primer '(' y el último ')'.
    """
    text = _read_text(path).strip()
    lparen = text.find("(")
    rparen = text.rfind(")")
    if lparen < 0 or rparen <= lparen:
        raise BenchError(f"stat mal formado en {path}")
    comm = text[lparen + 1:rparen]
    rest = text[rparen + 2:].split()
    # rest[0] es el campo 3 (state); utime=14 -> rest[11], stime=15 -> rest[12],
    # num_threads=20 -> rest[17].
    try:
        utime = int(rest[11])
        stime = int(rest[12])
        num_threads = int(rest[17]) if len(rest) > 17 else None
    except (IndexError, ValueError) as exc:
        raise BenchError(f"stat mal formado en {path}") from exc
    return {
        "comm": comm,
        "utime": utime,
        "stime": stime,
        "ticks": utime + stime,
        "num_threads": num_threads,
    }


def read_status(path: Path) -> dict:
    """Lee VmRSS, VmHWM, RssAnon, RssFile y Threads de ``status`` (en kB)."""
    wanted = {"VmRSS", "VmHWM", "RssAnon", "RssFile", "Threads"}
    result: dict[str, int | None] = {key: None for key in wanted}
    for line in _read_text(path).splitlines():
        key, sep, value = line.partition(":")
        if sep and key in result:
            parts = value.split()
            if parts:
                try:
                    result[key] = int(parts[0])
                except ValueError:
                    result[key] = None
    return result


def read_smaps_rollup(path: Path) -> dict:
    """Lee Pss y Private de ``smaps_rollup`` (en kB).

    Maneja tanto ``Private_Clean``/``Private_Dirty`` como ``Private`` a secas.
    Si no se puede leer (p. ej. permiso), devuelve valores None y sigue.
    """
    result: dict[str, int | None] = {
        "pss_kb": None,
        "private_kb": None,
        "private_clean_kb": None,
        "private_dirty_kb": None,
    }
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except FileNotFoundError as exc:
        raise ProcessGoneError(f"no existe {path}") from exc
    except PermissionError:
        return result
    except OSError:
        return result
    for line in text.splitlines():
        key, sep, value = line.partition(":")
        if not sep:
            continue
        parts = value.split()
        if not parts:
            continue
        try:
            value_kb = int(parts[0])
        except ValueError:
            continue
        if key == "Pss":
            result["pss_kb"] = value_kb
        elif key == "Private_Clean":
            result["private_clean_kb"] = value_kb
        elif key == "Private_Dirty":
            result["private_dirty_kb"] = value_kb
        elif key == "Private":
            result["private_kb"] = value_kb
    if result["private_kb"] is None:
        clean = result["private_clean_kb"]
        dirty = result["private_dirty_kb"]
        if clean is not None or dirty is not None:
            result["private_kb"] = (clean or 0) + (dirty or 0)
    return result


def scan_thread_ticks(base: Path) -> dict[int, dict]:
    """{tid: {comm, ticks}} de todos los hilos vivos en este instante."""
    threads: dict[int, dict] = {}
    task_dir = base / "task"
    try:
        entries = os.listdir(task_dir)
    except FileNotFoundError as exc:
        raise ProcessGoneError(f"no existe {task_dir}") from exc
    except OSError as exc:
        raise BenchError(f"error leyendo {task_dir}: {exc}") from exc
    for entry in entries:
        try:
            tid = int(entry)
        except ValueError:
            continue
        task_path = task_dir / entry
        try:
            stat = read_stat(task_path / "stat")
        except (ProcessGoneError, BenchError):
            continue  # el hilo pudo morir entre el listdir y la lectura
        comm = stat["comm"]
        try:
            comm_text = (task_path / "comm").read_text(
                encoding="utf-8", errors="replace"
            ).strip()
            if comm_text:
                comm = comm_text
        except OSError:
            pass
        threads[tid] = {"comm": comm, "ticks": stat["ticks"]}
    return threads


def scan_media_fds(base: Path) -> dict[str, int]:
    """Cuenta por ruta los fds abiertos a vídeo/imagen (p. ej. /x/video.mp4)."""
    counts: dict[str, int] = {}
    fd_dir = base / "fd"
    try:
        entries = os.listdir(fd_dir)
    except FileNotFoundError as exc:
        raise ProcessGoneError(f"no existe {fd_dir}") from exc
    except OSError:
        return counts
    for entry in entries:
        try:
            target = os.readlink(fd_dir / entry)
        except OSError:
            continue  # fd cerrado entre el listdir y el readlink
        if target.endswith(" (deleted)"):
            target = target[: -len(" (deleted)")]
        ext = os.path.splitext(target)[1].lower()
        if ext in MEDIA_EXTENSIONS:
            counts[target] = counts.get(target, 0) + 1
    return counts


# --------------------------------------------------------------------------
# Muestreo
# --------------------------------------------------------------------------

def sample_once(pid: int, start: float) -> dict:
    base = Path(f"/proc/{pid}")
    if not base.is_dir():
        raise ProcessGoneError(f"no existe /proc/{pid}")
    status = read_status(base / "status")
    smaps = read_smaps_rollup(base / "smaps_rollup")
    stat = read_stat(base / "stat")
    thread_ticks = scan_thread_ticks(base)
    media_fds = scan_media_fds(base)
    threads = status.get("Threads")
    if threads is None:
        threads = stat.get("num_threads")
    if threads is None:
        threads = len(thread_ticks)
    return {
        "t": time.monotonic() - start,
        "rss_kb": status.get("VmRSS"),
        "hwm_kb": status.get("VmHWM"),
        "rss_anon_kb": status.get("RssAnon"),
        "rss_file_kb": status.get("RssFile"),
        "pss_kb": smaps["pss_kb"],
        "private_kb": smaps["private_kb"],
        "private_clean_kb": smaps["private_clean_kb"],
        "private_dirty_kb": smaps["private_dirty_kb"],
        "threads": threads,
        "cpu_user_ticks": stat["utime"],
        "cpu_system_ticks": stat["stime"],
        "cpu_ticks": stat["ticks"],
        "media_fds": media_fds,
        "_thread_ticks": thread_ticks,
    }


def mean(values) -> float | None:
    vals = [v for v in values if v is not None]
    if not vals:
        return None
    return round(sum(vals) / len(vals), 2)


def maximum(values) -> int | None:
    vals = [v for v in values if v is not None]
    return max(vals) if vals else None


def last_value(values):
    for value in reversed(list(values)):
        if value is not None:
            return value
    return None


def fmt_kb(value) -> str:
    if value is None:
        return "n/a"
    return f"{value} kB ({value / 1024:.1f} MiB)"


# --------------------------------------------------------------------------
# Resolución del servicio
# --------------------------------------------------------------------------

def resolve_service_pid(service: str) -> int:
    name = service if service.endswith(".service") else f"{service}.service"
    try:
        proc = subprocess.run(
            ["systemctl", "--user", "show", "-p", "MainPID", "--value", name],
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )
    except FileNotFoundError as exc:
        raise BenchError(
            "no se encontró 'systemctl' para resolver el servicio"
        ) from exc
    except subprocess.TimeoutExpired as exc:
        raise BenchError(f"tiempo agotado resolviendo MainPID de {name}") from exc
    output = (proc.stdout or "").strip()
    if proc.returncode != 0:
        detail = (proc.stderr or "").strip() or output or "error desconocido"
        raise BenchError(f"systemctl falló para {name}: {detail}")
    try:
        pid = int(output)
    except ValueError as exc:
        raise BenchError(f"MainPID no válido para {name}: {output!r}") from exc
    if pid <= 0:
        raise BenchError(
            f"el servicio {name} no tiene proceso principal en ejecución "
            f"(MainPID={pid})"
        )
    return pid


# --------------------------------------------------------------------------
# Informe
# --------------------------------------------------------------------------

def print_summary(data: dict) -> None:
    out = print
    out("=" * 72)
    out("Kani — benchmark Fase 0 (arnes reproducible, /proc)")
    out("=" * 72)
    service = data["service"] or "-"
    out(f"Servicio: {service}   PID: {data['pid']}")
    out(
        f"Ventana: {data['seconds']:g}s solicitados | "
        f"real (1ª-última muestra): {data['elapsed_s']:.2f}s | "
        f"muestras: {data['sample_count']} | "
        f"intervalo nominal: {data['interval_s']:g}s | CLK_TCK: {data['clk_tck']}"
    )
    out("-" * 72)
    out(f"RSS   media: {fmt_kb(data['rss_kb_mean'])}")
    out(f"      max:   {fmt_kb(data['rss_kb_max'])}")
    out(f"      últ.:  {fmt_kb(data['rss_kb_last'])}")
    out(f"PSS   media: {fmt_kb(data['pss_kb_mean'])}")
    out(f"      max:   {fmt_kb(data['pss_kb_max'])}")
    out(f"      últ.:  {fmt_kb(data['pss_kb_last'])}")
    out(f"Private últ.: {fmt_kb(data['private_kb_last'])} "
        f"(clean {fmt_kb(data['private_clean_kb_last'])}, "
        f"dirty {fmt_kb(data['private_dirty_kb_last'])})")
    out(f"VmHWM (pico): {fmt_kb(data['hwm_kb'])}")
    out(f"RssAnon últ.: {fmt_kb(data['rss_anon_kb_last'])}   "
        f"RssFile últ.: {fmt_kb(data['rss_file_kb_last'])}")
    out(f"Hilos: {data['threads']} (máx. en ventana: {data['threads_max']})")
    out(
        f"CPU: {data['cpu_percent']:.2f}% de un núcleo "
        f"(delta {data['cpu_ticks_delta']} ticks "
        f"user={data['cpu_user_ticks_delta']} sys={data['cpu_system_ticks_delta']} "
        f"sobre {data['elapsed_s']:.2f}s reales)"
    )
    out("-" * 72)
    out("Top hilos por delta de CPU en la ventana:")
    if data["top_threads"]:
        out(f"  {'TID':>8}  {'% 1 núcleo':>10}  {'Δticks':>8}  comm")
        for thread in data["top_threads"]:
            out(
                f"  {thread['tid']:>8}  {thread['cpu_percent']:>10.2f}  "
                f"{thread['delta_ticks']:>8}  {thread['comm']}"
            )
    else:
        out("  (sin datos de hilos)")
    out("-" * 72)
    out("Fds abiertos a vídeo/imagen (por ruta; últ. / máx. en ventana):")
    paths = data["media_fds_paths"]
    if paths:
        width = max(len(p) for p in paths)
        for path in paths:
            out(
                f"  {path:<{width}}  últ.: {data['media_fds'].get(path, 0)}  "
                f"máx.: {data['media_fds_max'].get(path, 0)}"
            )
        out(
            f"  Total: {data['media_fds_total']} "
            f"(máx. {data['media_fds_total_max']})"
        )
    else:
        out("  Ninguno: no hay fds a vídeo/imagen abiertos.")
    out("=" * 72)


# --------------------------------------------------------------------------
# CLI / main
# --------------------------------------------------------------------------

def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="bench-kani.py",
        description=(
            "Benchmark reproducible de Kani (Fase 0): muestrea RSS/PSS/CPU/"
            "hilos/fds de medios de un proceso vivo leyendo /proc."
        ),
    )
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--pid", type=int, help="PID del proceso a medir")
    group.add_argument(
        "--service",
        help="unidad systemd de usuario (p. ej. kabuto-shell.service); "
        "se resuelve su MainPID con systemctl --user",
    )
    parser.add_argument(
        "--seconds", type=float, default=5.0,
        help="duración de la ventana de medición (default: 5)",
    )
    parser.add_argument(
        "--interval", type=float, default=0.5,
        help="intervalo nominal entre muestras en segundos (default: 0.5)",
    )
    parser.add_argument(
        "--json-out", metavar="FILE",
        help="escribir también el resultado en JSON a FILE",
    )
    parser.add_argument(
        "--top-threads", type=int, default=8,
        help="número de hilos del ranking por CPU (default: 8)",
    )
    return parser


def main(argv=None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if args.seconds <= 0:
        parser.error("--seconds debe ser > 0")
    if args.interval <= 0:
        parser.error("--interval debe ser > 0")
    if args.top_threads < 0:
        parser.error("--top-threads debe ser >= 0")
    if args.pid is not None and args.pid <= 0:
        parser.error("--pid debe ser > 0")

    service_name = None
    try:
        clk_tck = int(os.sysconf("SC_CLK_TCK"))
    except (ValueError, OSError, AttributeError):
        clk_tck = 100

    try:
        if args.service is not None:
            service_name = (
                args.service
                if args.service.endswith(".service")
                else f"{args.service}.service"
            )
            pid = resolve_service_pid(args.service)
        else:
            pid = args.pid

        start = time.monotonic()
        raw_samples: list[dict] = []
        while True:
            raw_samples.append(sample_once(pid, start))
            elapsed = time.monotonic() - start
            if elapsed >= args.seconds:
                break
            time.sleep(min(args.interval, args.seconds - elapsed))
    except ProcessGoneError as exc:
        target = service_name or (f"PID {args.pid}" if args.pid else "proceso")
        print(
            f"error: {target} ha desaparecido durante la medición ({exc}); "
            "no se completa el benchmark",
            file=sys.stderr,
        )
        return 1
    except BenchError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("error: medición interrumpida por el usuario", file=sys.stderr)
        return 130

    first = raw_samples[0]
    last = raw_samples[-1]
    real_elapsed = last["t"] - first["t"]
    if real_elapsed <= 0:
        real_elapsed = max(args.seconds, 0.0)

    cpu_ticks_delta = last["cpu_ticks"] - first["cpu_ticks"]
    cpu_user_delta = last["cpu_user_ticks"] - first["cpu_user_ticks"]
    cpu_system_delta = last["cpu_system_ticks"] - first["cpu_system_ticks"]
    cpu_percent = (
        round(cpu_ticks_delta / (real_elapsed * clk_tck) * 100.0, 2)
        if real_elapsed > 0 and clk_tck > 0
        else 0.0
    )

    first_threads: dict = first.get("_thread_ticks") or {}
    last_threads: dict = last.get("_thread_ticks") or {}
    denom = real_elapsed * clk_tck
    ranked = []
    for tid, info in last_threads.items():
        before = first_threads.get(tid)
        if before is None:
            continue
        delta = info["ticks"] - before["ticks"]
        pct = round(delta / denom * 100.0, 2) if denom > 0 else 0.0
        ranked.append(
            {
                "tid": tid,
                "comm": info["comm"],
                "delta_ticks": delta,
                "cpu_percent": pct,
            }
        )
    ranked.sort(key=lambda item: item["delta_ticks"], reverse=True)
    top_threads = ranked[: args.top_threads]

    media_max: dict[str, int] = {}
    media_total_max = 0
    for sample in raw_samples:
        fds = sample.get("media_fds") or {}
        total = sum(fds.values())
        media_total_max = max(media_total_max, total)
        for path, count in fds.items():
            media_max[path] = max(media_max.get(path, 0), count)
    media_last: dict[str, int] = dict(last.get("media_fds") or {})
    media_paths = sorted(set(media_max) | set(media_last))

    rss_values = [s["rss_kb"] for s in raw_samples]
    pss_values = [s["pss_kb"] for s in raw_samples]
    private_values = [s["private_kb"] for s in raw_samples]
    hwm_values = [s["hwm_kb"] for s in raw_samples]
    threads_values = [s["threads"] for s in raw_samples]
    rss_last = last_value(rss_values)
    pss_last = last_value(pss_values)

    samples_out = []
    for sample in raw_samples:
        samples_out.append(
            {
                "elapsed_s": round(sample["t"] - first["t"], 3),
                "rss_kb": sample["rss_kb"],
                "hwm_kb": sample["hwm_kb"],
                "rss_anon_kb": sample["rss_anon_kb"],
                "rss_file_kb": sample["rss_file_kb"],
                "pss_kb": sample["pss_kb"],
                "private_kb": sample["private_kb"],
                "private_clean_kb": sample["private_clean_kb"],
                "private_dirty_kb": sample["private_dirty_kb"],
                "threads": sample["threads"],
                "cpu_ticks": sample["cpu_ticks"],
                "cpu_user_ticks": sample["cpu_user_ticks"],
                "cpu_system_ticks": sample["cpu_system_ticks"],
                "media_fds": dict(sample.get("media_fds") or {}),
            }
        )

    data = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "pid": pid,
        "service": service_name,
        "seconds": args.seconds,
        "interval_s": args.interval,
        "elapsed_s": round(real_elapsed, 3),
        "sample_count": len(raw_samples),
        "clk_tck": clk_tck,
        "rss_kb": rss_last,
        "rss_kb_last": rss_last,
        "rss_kb_mean": mean(rss_values),
        "rss_kb_max": maximum(rss_values),
        "pss_kb": pss_last,
        "pss_kb_last": pss_last,
        "pss_kb_mean": mean(pss_values),
        "pss_kb_max": maximum(pss_values),
        "private_kb": last_value(private_values),
        "private_kb_last": last_value(private_values),
        "private_kb_mean": mean(private_values),
        "private_kb_max": maximum(private_values),
        "private_clean_kb_last": last_value(
            [s["private_clean_kb"] for s in raw_samples]
        ),
        "private_dirty_kb_last": last_value(
            [s["private_dirty_kb"] for s in raw_samples]
        ),
        "hwm_kb": maximum(hwm_values),
        "hwm_kb_max": maximum(hwm_values),
        "rss_anon_kb_last": last_value([s["rss_anon_kb"] for s in raw_samples]),
        "rss_file_kb_last": last_value([s["rss_file_kb"] for s in raw_samples]),
        "rss_anon_kb": last_value([s["rss_anon_kb"] for s in raw_samples]),
        "rss_file_kb": last_value([s["rss_file_kb"] for s in raw_samples]),
        "threads": last_value(threads_values),
        "threads_last": last_value(threads_values),
        "threads_max": maximum(threads_values),
        "cpu_percent": cpu_percent,
        "cpu_ticks_delta": cpu_ticks_delta,
        "cpu_user_ticks_delta": cpu_user_delta,
        "cpu_system_ticks_delta": cpu_system_delta,
        "top_threads": top_threads,
        "media_fds": media_last,
        "media_fds_max": media_max,
        "media_fds_total": sum(media_last.values()),
        "media_fds_total_max": media_total_max,
        "media_fds_paths": media_paths,
        "samples": samples_out,
    }

    print_summary(data)

    if args.json_out:
        out_path = Path(args.json_out)
        try:
            if str(out_path.parent) not in ("", "."):
                out_path.parent.mkdir(parents=True, exist_ok=True)
            out_path.write_text(
                json.dumps(data, indent=2, ensure_ascii=False) + "\n",
                encoding="utf-8",
            )
        except OSError as exc:
            print(
                f"error: no se pudo escribir el JSON en {out_path}: {exc}",
                file=sys.stderr,
            )
            return 1
        print(f"JSON escrito en: {out_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
