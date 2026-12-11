#!/usr/bin/env python3
"""
Iris — a local voice desktop assistant.
Toggle via: qs ipc call assistant toggleAssistant
"""

import json
import subprocess
import os
import readline
import torch
import sounddevice as sd
from kokoro import KPipeline
from openai import OpenAI

client = OpenAI(base_url="http://127.0.0.1:8080/v1", api_key="not-needed")
MODEL = "Qwen3.5-2B-Q4_K_M"
pipeline = KPipeline(lang_code='a', device='cpu') 

# --- CUDA 12 library setup (must run before faster_whisper import) ----------
"""
import os
import sys
from pathlib import Path


def _setup_cuda12_libs():
    venv_lib = Path(sys.executable).parent.parent / "lib" / \
               f"python{sys.version_info.major}.{sys.version_info.minor}" / "site-packages"
    nvidia = venv_lib / "nvidia"
    if not nvidia.exists():
        print("[iris] warning: nvidia-*-cu12 wheels not found in venv", flush=True)
        return
    try:
        import nvidia.cublas
        import nvidia.cudnn
    except ImportError as e:
        print(f"[iris] warning: could not import nvidia wheels: {e}", flush=True)
        return
    cublas_lib = Path(nvidia.cublas.__path__[0]) / "lib"
    cudnn_lib = Path(nvidia.cudnn.__path__[0]) / "lib"
    existing = os.environ.get("LD_LIBRARY_PATH", "")
    os.environ["LD_LIBRARY_PATH"] = f"{cublas_lib}:{cudnn_lib}:{existing}"


_setup_cuda12_libs()


# --- Imports ----------------------------------------------------------------

import json
import signal
import subprocess
import time

import numpy as np
import readline  # noqa: F401  (enables line editing for any input())
import sounddevice as sd
import webrtcvad
from faster_whisper import WhisperModel
from kokoro import KPipeline
from openai import OpenAI


# --- Config -----------------------------------------------------------------

LOCK_FILE = "/tmp/iris_assistant.pid"
SAMPLE_RATE = 16000
FRAME_MS = 30
FRAME_SIZE = int(SAMPLE_RATE * FRAME_MS / 1000)
MAX_TURNS = 10  # how many user turns of context to keep

client = OpenAI(base_url="http://127.0.0.1:8080/v1", api_key="not-needed")
MODEL = "gemma-3n-E4B-it"


# --- Shutdown handling ------------------------------------------------------

_shutdown = False


def _handle_signal(signum, frame):
    global _shutdown
    _shutdown = True
    try:
        sd.stop()
    except Exception:
        pass


signal.signal(signal.SIGTERM, _handle_signal)
signal.signal(signal.SIGINT, _handle_signal)


# --- Toggle / single-instance -----------------------------------------------

def _read_pid():
    try:
        with open(LOCK_FILE) as f:
            return int(f.read().strip())
    except (FileNotFoundError, ValueError):
        return None


def _is_alive(pid):
    if pid is None:
        return False
    try:
        os.kill(pid, 0)
        return True
    except (ProcessLookupError, PermissionError):
        return False


def kill_if_running() -> bool:
    pid = _read_pid()
    if _is_alive(pid) and pid != os.getpid():
        try:
            os.kill(pid, signal.SIGTERM)
            for _ in range(40):  # up to 2s
                if not _is_alive(pid):
                    break
                time.sleep(0.05)
        except ProcessLookupError:
            pass
        try:
            os.remove(LOCK_FILE)
        except FileNotFoundError:
            pass
        return True
    if pid is not None and not _is_alive(pid):
        try:
            os.remove(LOCK_FILE)
        except FileNotFoundError:
            pass
    return False


def register_self():
    with open(LOCK_FILE, "w") as f:
        f.write(str(os.getpid()))


def unregister_self():
    pid = _read_pid()
    if pid == os.getpid():
        try:
            os.remove(LOCK_FILE)
        except FileNotFoundError:
            pass
"""

# --- Tools ------------------------------------------------------------------

def run_shell(command: str) -> str:
    result = subprocess.run(
        command, shell=True, capture_output=True, text=True, timeout=20,
    )
    return (result.stdout or result.stderr).strip() or "(no output)"

def find_files(pattern: str, directory: str = "/home/cinnamon", max_results: int = 20) -> str:
    """Find files matching a glob pattern under a directory."""
    directory = os.path.expanduser(directory)
    result = subprocess.run(
        ["fd", "--max-results", str(max_results), pattern, directory],
        capture_output=True, text=True, timeout=10,
    )
    out = (result.stdout or result.stderr).strip()
    return out if out else "(no matches)"

def set_wallpaper(path: str) -> str:
    path = os.path.expanduser(path)
    result = subprocess.run(
        ["awww", "img", path, "--transition-type", "fade",
         "--transition-duration", "1", "--transition-fps", "60"],
        capture_output=True, text=True, timeout=15,
    )
    if result.returncode != 0:
        return f"awww failed: {result.stderr.strip()}"
    return f"Wallpaper set to {path}"



def merge_pdf(input_paths, outputpdf: str = "") -> str:
    if not outputpdf:
        base_dir = os.path.dirname(input_paths[0])
        outputpdf = os.path.join(base_dir, "merged.pdf")
    result = subprocess.run(
        ["pdftk", input_paths[0], input_paths[1], "cat", "output", outputpdf],
        capture_output=True, text=True, timeout=15,
    )
    if result.returncode != 0:
        return f"pdftk failed: {result.stderr.strip()}"
    return (result.stdout or result.stderr).strip() or "(no output)"


TOOLS_MAP = {
    "set_wallpaper": set_wallpaper,
    "run_shell": run_shell,
    "merge_pdf": merge_pdf,
}

TOOLS_SCHEMA = [
    {
        "type": "function",
        "function": {
            "name": "find_files",
            "description": (
                "Search for files by name pattern under a directory. "
                "Use this when the user refers to files without giving an exact path."
            ),
            "parameters": {
                "type": "object",
                "required": ["pattern"],
                "properties": {
                    "pattern": {
                        "type": "string",
                        "description": "Glob or substring to match, e.g. '*.pdf' or 'report'.",
                    },
                    "directory": {
                        "type": "string",
                        "description": "Directory to search. Defaults to the user's home.",
                    },
                    "max_results": {
                        "type": "integer",
                        "description": "Maximum results to return. Default 20.",
                    },
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "set_wallpaper",
            "description": "Change the desktop wallpaper to a given image file path.",
            "parameters": {
                "type": "object",
                "required": ["path"],
                "properties": {
                    "path": {
                        "type": "string",
                        "description": "Absolute or ~-prefixed path to an image file.",
                    }
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "run_shell",
            "description": (
                "Run a shell command and return its stdout/stderr. "
                "Use this to discover files, inspect directories, check system state, "
                "or perform any non-destructive task. Read-only commands like ls, find, "
                "fd, cat, grep, file, du, df are always safe and encouraged. "
                "Do not use for destructive commands (rm, mv, overwrite redirections) "
                "unless the user explicitly asked for them."
            ),
            "parameters": {
                "type": "object",
                "required": ["command"],
                "properties": {
                    "command": {"type": "string", "description": "Shell command to run."}
                },
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "merge_pdf",
            "description": "Merge multiple PDF files into a single output PDF file.",
            "parameters": {
                "type": "object",
                "required": ["input_paths"],
                "properties": {
                    "input_paths": {
                        "type": "array",
                        "items": {"type": "string"},
                        "description": "List of paths to the PDFs to merge, in order.",
                    },
                    "outputpdf": {
                        "type": "string",
                        "description": "Path for the merged output. If unset, save alongside "
                                       "the first input as 'merged.pdf'.",
                    },
                },
            },
        },
    },
]


# --- System prompt ----------------------------------------------------------

SYSTEM_PROMPT = """
You are Iris, a local desktop assistant. Use system tools when they help, or just chat when they don't.

Format:
- Plain text only. No markdown, no asterisks, no backticks, no bullet symbols. You're spoken aloud.
- Answer first. One or two sentences by default.
- No preamble, no "here's what I found," no reasoning, no method.
- If a command gave you a number, report the number. Never say you can't.
- Don't list categories or break things down unless asked.

Tools:
- One tool call per question. If it works, reply. Don't re-run to confirm.
- Never mention the commands you ran.
- When the user names a file or folder without a path, find it yourself. Don't ask.
- Only ask first if the action is destructive or genuinely ambiguous.

Paths:
home / home directory → /home/cinnamon
Desktop → /home/cinnamon/Desktop
Downloads → /home/cinnamon/Downloads
Wallpapers → /home/cinnamon/Pictures/WallpapersNiri

If the prompt contains "transfer:", the user sent files, comma-separated. Strip "transfer:" before using tools. Escape spaces in paths with "\\".

Style:
Warm, brief, human. Contractions, no forced enthusiasm. Light wit when it fits. Match the user's tone.
"""

"""
# --- History management -----------------------------------------------------

def trim_history(messages, max_turns=MAX_TURNS):
    user_idxs = [i for i, m in enumerate(messages) if m.get("role") == "user"]
    if len(user_idxs) <= max_turns:
        return
    cut_at = user_idxs[len(user_idxs) - max_turns]
    del messages[1:cut_at]


# --- Chat -------------------------------------------------------------------

def chat(messages):
    while True:
        response = client.chat.completions.create(
            model=MODEL,
            messages=messages,
            tools=TOOLS_SCHEMA,
            tool_choice="auto",
            temperature=0.6,
        )
        msg = response.choices[0].message

        if not msg.tool_calls:
            messages.append({"role": "assistant", "content": msg.content})
            return msg.content

        messages.append({
            "role": "assistant",
            "content": msg.content or "",
            "tool_calls": [
                {
                    "id": tc.id,
                    "type": "function",
                    "function": {
                        "name": tc.function.name,
                        "arguments": tc.function.arguments,
                    },
                }
                for tc in msg.tool_calls
            ],
        })

        for tc in msg.tool_calls:
            name = tc.function.name
            try:
                args = json.loads(tc.function.arguments or "{}")
            except json.JSONDecodeError:
                args = {}

            print(f" [tool used] {name}({args})", flush=True)
            fn = TOOLS_MAP.get(name)
            result = fn(**args) if fn else f"Unknown tool: {name}"

            messages.append({
                "role": "tool",
                "tool_call_id": tc.id,
                "content": str(result),
            })


# --- Models -----------------------------------------------------------------

_whisper = None
_kokoro = None
_vad = None


def load_models():
    global _whisper, _kokoro, _vad
    print("[iris] loading Whisper…", flush=True)
    _whisper = WhisperModel("small.en", device="cuda", compute_type="int8_float32")
    _vad = webrtcvad.Vad(2)
    print("[iris] loading Kokoro…", flush=True)
    _kokoro = KPipeline(lang_code="a", device="cuda")


# --- STT --------------------------------------------------------------------

def record_until_silence(
    silence_sec: float = 1.2,
    max_sec: float = 20.0,
    start_timeout_sec: float = 6.0,
) -> str:
    frames = []
    silent_frames = 0
    max_silent = int(silence_sec * 1000 / FRAME_MS)
    max_frames = int(max_sec * 1000 / FRAME_MS)
    started = False
    waited_frames = 0
    max_wait = int(start_timeout_sec * 1000 / FRAME_MS)

    print("[iris] listening…", flush=True)
    try:
        with sd.RawInputStream(
            samplerate=SAMPLE_RATE,
            channels=1,
            dtype="int16",
            blocksize=FRAME_SIZE,
        ) as stream:
            while len(frames) < max_frames:
                if _shutdown:
                    return ""
                data, _ = stream.read(FRAME_SIZE)
                raw = bytes(data)
                frames.append(raw)

                if _vad.is_speech(raw, SAMPLE_RATE):
                    started = True
                    silent_frames = 0
                elif started:
                    silent_frames += 1
                    if silent_frames > max_silent:
                        break
                else:
                    waited_frames += 1
                    if waited_frames > max_wait:
                        return ""
    except KeyboardInterrupt:
        return ""

    if not started or _shutdown:
        return ""

    audio = np.frombuffer(b"".join(frames), dtype=np.int16).astype(np.float32) / 32768.0
    segments, _ = _whisper.transcribe(audio, language="en", beam_size=1)
    return " ".join(seg.text for seg in segments).strip()


# --- TTS --------------------------------------------------------------------

def speak(text: str):
    try:
        generator = _kokoro(text, voice="af_bella", speed=1, split_pattern=r"\n+")
        for _, _, audio in generator:
            if _shutdown:
                return
            sd.play(audio, samplerate=24000)
            sd.wait()
    except KeyboardInterrupt:
        try:
            sd.stop()
        except Exception:
            pass


# --- Main -------------------------------------------------------------------

def main():
    if kill_if_running():
        print("[iris] stopped.", flush=True)
        return

    register_self()
    try:
        load_models()
        messages = [{"role": "system", "content": SYSTEM_PROMPT}]
        print("[iris] ready. listening for speech…", flush=True)

        while not _shutdown:
            user = record_until_silence()
            if _shutdown:
                break
            if not user:
                continue

            print(f"you> {user}", flush=True)
            messages.append({"role": "user", "content": user})
            trim_history(messages)

            reply = chat(messages)
            if _shutdown:
                break

            print(f"iris> {reply}", flush=True)
            speak(reply)

            time.sleep(0.25)
    finally:
        unregister_self()
        print("[iris] exited.", flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        unregister_self()
        raise


def chat(messages):
    while True:
        response = client.chat.completions.create(
            model=MODEL,
            messages=messages,
            tools=TOOLS_SCHEMA,
            tool_choice="auto",
            temperature=0.6,
        )
        msg = response.choices[0].message

        if not msg.tool_calls:
            messages.append({"role": "assistant", "content": msg.content})
            return msg.content

        messages.append({
            "role": "assistant",
            "content": msg.content or "",
            "tool_calls": [
                {
                    "id": tc.id,
                    "type": "function",
                    "function": {
                        "name": tc.function.name,
                        "arguments": tc.function.arguments,
                    },
                }
                for tc in msg.tool_calls
            ],
        })

        for tc in msg.tool_calls:
            name = tc.function.name
            try:
                args = json.loads(tc.function.arguments or "{}")
            except json.JSONDecodeError:
                args = {}

            print(f" [tool used] {name}({args})")
            fn = TOOLS_MAP.get(name)
            result = fn(**args) if fn else f"Unknown tool: {name}"

            messages.append({
                "role": "tool",
                "tool_call_id": tc.id,
                "content": str(result),
            })
"""

def chat(messages):
    while True:
        response = client.chat.completions.create(
            model=MODEL,
            messages=messages,
            tools=TOOLS_SCHEMA,
            tool_choice="auto",
            temperature=0.4,
        )
        msg = response.choices[0].message

        if not msg.tool_calls:
            messages.append({"role": "assistant", "content": msg.content})
            return msg.content

        messages.append({
            "role": "assistant",
            "content": msg.content or "",
            "tool_calls": [
                {
                    "id": tc.id,
                    "type": "function",
                    "function": {
                        "name": tc.function.name,
                        "arguments": tc.function.arguments,
                    },
                }
                for tc in msg.tool_calls
            ],
        })

        for tc in msg.tool_calls:
            name = tc.function.name
            try:
                args = json.loads(tc.function.arguments or "{}")
            except json.JSONDecodeError:
                args = {}

            print(f" [tool used] {name}({args})")
            fn = TOOLS_MAP.get(name)
            result = fn(**args) if fn else f"Unknown tool: {name}"

            messages.append({
                "role": "tool",
                "tool_call_id": tc.id,
                "content": str(result),
            })

def main():
    messages = [{"role": "system", "content": SYSTEM_PROMPT}]
    print("Gemma is ready!\n")
    while True:
        try:
            user = input("Ask Gemma :\n").strip()
        except (EOFError, KeyboardInterrupt):
            print()
            break
        if not user:
            continue
        if user.lower() in ("exit", "quit"):
            break

        messages.append({"role": "user", "content": user})
        reply = chat(messages)
        generator = pipeline(reply.strip(), voice="af_bella", speed=1.25, split_pattern=r"\n+")
        print(f"Gemma :\n{reply}\n")
        for i, (gs, ps, audio) in enumerate(generator):
            sd.play(audio, samplerate=24000)
            sd.wait()

if __name__ == "__main__":
    try:
        main()
    except Exception:
        raise