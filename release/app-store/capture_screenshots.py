#!/usr/bin/env python3
"""Capture App Store screenshots from the local web game."""
import http.server
import socket
import threading
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2] / "web"
OUT = Path(__file__).resolve().parent / "screenshots"
SIZES = {
    "iphone-6.9": {"width": 440, "height": 956, "scale": 3, "pixels": (1320, 2868)},
    "iphone-6.5": {"width": 428, "height": 926, "scale": 3, "pixels": (1284, 2778)},
}
SCREENS = ("menu", "rush", "hangman", "results")


def serve():
    sock = socket.socket()
    sock.bind(("127.0.0.1", 0))
    port = sock.getsockname()[1]
    sock.close()
    handler = lambda *args, **kwargs: http.server.SimpleHTTPRequestHandler(*args, directory=str(ROOT), **kwargs)
    httpd = http.server.ThreadingHTTPServer(("127.0.0.1", port), handler)
    thread = threading.Thread(target=httpd.serve_forever, daemon=True)
    thread.start()
    return httpd, port


def shoot(page, path, pixels):
    page.screenshot(path=str(path), full_page=False)
    image = Image.open(path)
    if image.size != pixels:
        raise SystemExit(f"{path.name} is {image.size}, expected {pixels}")


def capture(page, name, prefix):
    page.goto(page.url.split("#")[0] if False else page.context.pages[0].url, wait_until="domcontentloaded")


def run():
    OUT.mkdir(parents=True, exist_ok=True)
    httpd, port = serve()
    base = f"http://127.0.0.1:{port}/index.html"
    try:
        with sync_playwright() as playwright:
            browser = playwright.chromium.launch(executable_path="/usr/bin/google-chrome", args=["--no-sandbox"])
            for label, spec in SIZES.items():
                context = browser.new_context(
                    viewport={"width": spec["width"], "height": spec["height"]},
                    device_scale_factor=spec["scale"],
                    color_scheme="dark",
                )
                page = context.new_page()
                page.goto(base, wait_until="networkidle")
                page.evaluate("localStorage.clear()")
                page.reload(wait_until="networkidle")
                shoot(page, OUT / f"{label}-01-menu.png", spec["pixels"])

                page.click('button[data-mode="rush"]')
                page.wait_for_selector("#clue")
                page.wait_for_timeout(400)
                shoot(page, OUT / f"{label}-02-rush.png", spec["pixels"])

                page.click("#home")
                page.wait_for_selector('button[data-mode="hang"]')
                page.click('button[data-mode="hang"]')
                page.wait_for_selector("#keys button")
                page.wait_for_timeout(300)
                shoot(page, OUT / f"{label}-03-hangman.png", spec["pixels"])

                page.evaluate(
                    """() => {
                      const clue = document.getElementById('clue').textContent;
                      const song = (window.SONGS || []).find(item => item.clue === clue);
                      if (song) guess(song.answer);
                      finish();
                    }"""
                )
                page.wait_for_selector("#resultText")
                shoot(page, OUT / f"{label}-04-results.png", spec["pixels"])
                context.close()
            browser.close()
    finally:
        httpd.shutdown()
    for path in sorted(OUT.glob("*.png")):
        print(path.name, Image.open(path).size)


if __name__ == "__main__":
    run()
