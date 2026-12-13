#!/usr/bin/env python3
"""Minimal ComfyUI-compatible mock, used to verify the OpenLawyer image client
end to end when the real GPU box has no model installed.

  python3 mock-comfy.py --port 8399 --image /tmp/mock-source.png
"""
import argparse
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STATE = {"image": b"", "calls": 0, "family": "zimage"}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _json(self, payload, status=200):
        body = json.dumps(payload, ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/system_stats":
            return self._json({"system": {"comfyui_version": "0.37.0-mock",
                                          "pytorch_version": "mock"}})
        if path == "/object_info":
            if STATE["family"] == "ernie":
                return self._json({
                    "UnetLoaderGGUF": {"input": {"required": {
                        "unet_name": [["ernie-image-turbo-Q8_0.gguf"]]}}},
                    "CLIPLoader": {"input": {"required": {
                        "clip_name": [["ministral-3-3b.safetensors"]],
                        "type": [["flux2", "default"]]}}},
                    "VAELoader": {"input": {"required": {
                        "vae_name": [["flux2-vae.safetensors"]]}}},
                })
            return self._json({
                "UnetLoaderGGUF": {"input": {"required": {
                    "unet_name": [["mock-zimage-Q4.gguf"]]}}},
                "CLIPLoaderGGUF": {"input": {"required": {
                    "clip_name": [["qwen_mock.safetensors"]],
                    "type": [["lumina2", "qwen_image"]]}}},
                "VAELoader": {"input": {"required": {
                    "vae_name": [["ae.safetensors"]]}}},
            })
        if path == "/api/experiment/models/unet_gguf":
            name = "ernie-image-turbo-Q8_0.gguf" if STATE["family"] == "ernie" else "mock-zimage-Q4.gguf"
            return self._json([{"name": name, "size": 123}])
        if path.startswith("/history/"):
            STATE["calls"] += 1
            prompt_id = path.rsplit("/", 1)[-1]
            return self._json({prompt_id: {
                "status": {"status_str": "success", "completed": True},
                "outputs": {"10": {"images": [{
                    "filename": "mock.png", "subfolder": "", "type": "output"}]}},
            }})
        if path == "/view":
            self.send_response(200)
            self.send_header("Content-Type", "image/png")
            self.send_header("Content-Length", str(len(STATE["image"])))
            self.end_headers()
            self.wfile.write(STATE["image"])
            return
        self.send_response(404)
        self.end_headers()

    def do_POST(self):
        path = self.path.split("?")[0]
        length = int(self.headers.get("Content-Length", 0))
        raw = self.rfile.read(length)
        if path == "/prompt":
            try:
                payload = json.loads(raw)
            except Exception:
                return self._json({"error": "bad json"}, 400)
            graph = payload.get("prompt") or {}
            if "1" not in graph or graph["1"].get("class_type") != "UnetLoaderGGUF":
                return self._json({"error": "graph missing loader"}, 400)
            types = {node.get("class_type") for node in graph.values()}
            if STATE["family"] == "ernie":
                if "CLIPLoader" not in types or "EmptyFlux2LatentImage" not in types:
                    return self._json({"error": "ERNIE graph expected"}, 400)
                if graph["1"]["inputs"]["unet_name"] != "ernie-image-turbo-Q8_0.gguf":
                    return self._json({"error": "wrong unet"}, 400)
            else:
                if "CLIPLoaderGGUF" not in types:
                    return self._json({"error": "z-image graph expected"}, 400)
            return self._json({"prompt_id": "mock-1", "number": 1,
                               "node_errors": {}})
        self.send_response(404)
        self.end_headers()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8399)
    ap.add_argument("--image", required=True)
    ap.add_argument("--family", choices=["zimage", "ernie"], default="zimage")
    args = ap.parse_args()
    STATE["family"] = args.family
    with open(args.image, "rb") as f:
        STATE["image"] = f.read()
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"mock comfy listening on 127.0.0.1:{args.port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
