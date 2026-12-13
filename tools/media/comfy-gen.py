#!/usr/bin/env python3
"""ComfyUI text-to-image helper for OpenLawyer.

Talks to a ComfyUI instance (local or LAN/Tailscale) and renders an image
with whatever GGUF diffusion model is available.

  python3 comfy-gen.py --check
  python3 comfy-gen.py --prompt "..." --out /tmp/a.png
  python3 comfy-gen.py --prompt "..." --width 1080 --height 1920 --out /tmp/b.png

Environment:
  OPENLAWYER_IMAGE_ENDPOINT   full base url, e.g. http://100.118.184.70:8189
  OPENLAWYER_IMAGE_HOST/PORT  used when endpoint is not set
  OPENLAWYER_IMAGE_UNET       preferred diffusion model file name
  OPENLAWER_IMAGE_CLIP        preferred text encoder file name
  OPENLAWYER_IMAGE_VAE        preferred vae file name
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

DEFAULT_ENDPOINT = "http://100.118.184.70:8189"


def endpoint() -> str:
    explicit = (os.environ.get("OPENLAWYER_IMAGE_ENDPOINT") or "").strip()
    if explicit:
        return explicit.rstrip("/")
    host = os.environ.get("OPENLAWYER_IMAGE_HOST", "100.118.184.70")
    port = os.environ.get("OPENLAWYER_IMAGE_PORT", "8189")
    return f"http://{host}:{port}"


def _get(base, path, timeout=30):
    with urllib.request.urlopen(base + path, timeout=timeout) as r:
        return json.loads(r.read())


def _post(base, path, payload, timeout=60):
    req = urllib.request.Request(
        base + path,
        data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read())


def _node_options(info, node, field):
    try:
        return info[node]["input"]["required"][field][0]
    except Exception:
        return []


def probe(base=None):
    """Return dict with server info and the model files that actually exist."""
    base = base or endpoint()
    out = {"endpoint": base, "reachable": False, "error": None,
           "unet": [], "clip": [], "vae": [], "comfyui": None}
    try:
        stats = _get(base, "/system_stats", timeout=15)
        out["reachable"] = True
        out["comfyui"] = stats.get("system", {}).get("comfyui_version")
    except Exception as exc:  # noqa: BLE001
        out["error"] = f"{type(exc).__name__}: {exc}"
        return out

    try:
        info = _get(base, "/object_info", timeout=120)
    except Exception as exc:  # noqa: BLE001
        out["error"] = f"object_info failed: {exc}"
        return out

    out["unet"] = _node_options(info, "UnetLoaderGGUF", "unet_name") or \
        _node_options(info, "UnetLoaderGGUFAdvanced", "unet_name")
    out["clip"] = _node_options(info, "CLIPLoaderGGUF", "clip_name") or \
        _node_options(info, "CLIPLoader", "clip_name")
    out["vae"] = _node_options(info, "VAELoader", "vae_name")
    out["clip_types"] = _node_options(info, "CLIPLoaderGGUF", "type") or \
        _node_options(info, "CLIPLoader", "type")

    # The live file index only wins when it actually reports something: some
    # deployments answer it from a different process and return empty lists.
    try:
        live = _get(base, "/api/experiment/models/unet_gguf", timeout=20)
        if isinstance(live, list) and live:
            out["unet_on_disk"] = [entry.get("name") for entry in live]
    except Exception:  # noqa: BLE001
        pass
    try:
        live = _get(base, "/api/experiment/models/diffusion_models", timeout=20)
        if isinstance(live, list) and live:
            out["unet_safetensors_on_disk"] = [entry.get("name") for entry in live]
    except Exception:  # noqa: BLE001
        pass
    return out


def pick_models(info, preferred_unet=None, preferred_clip=None, preferred_vae=None):
    """Pick a model set and the workflow family that matches it.

    Returns dict with unet/clip/vae/family. ERNIE-Image uses Ministral +
    flux2 VAE + 4 steps; Z-Image uses Qwen3 + ae VAE + 8 steps.
    """
    unets = [u for u in (info.get("unet_on_disk") or info.get("unet") or []) if u]
    clips = info.get("clip") or []
    vaes = info.get("vae") or []
    if not unets:
        raise RuntimeError(
            "服务端没有可用的扩散模型（unet 目录为空），端口网关却要求固定模型。"
            "请在后端启动对应的 ComfyUI 后重试。"
        )

    unet = preferred_unet if preferred_unet in unets else unets[0]
    is_ernie = "ernie" in unet.lower() or any("ministral" in c.lower() for c in clips)

    if is_ernie:
        clip_candidates = [c for c in clips if "ministral" in c.lower()] or clips
        vae_candidates = [v for v in vaes if "flux2" in v.lower() or "flux" in v.lower()] or vaes
        clip = preferred_clip if preferred_clip in clip_candidates else (clip_candidates[0] if clip_candidates else None)
        vae = preferred_vae if preferred_vae in vae_candidates else (vae_candidates[0] if vae_candidates else None)
        if not clip or not vae:
            raise RuntimeError("ERNIE-Image 缺少 Ministral 文本编码器或 flux2 VAE")
        return {"unet": unet, "clip": clip, "vae": vae, "family": "ernie"}

    clip = preferred_clip if preferred_clip in clips else (clips[0] if clips else None)
    vae = preferred_vae if preferred_vae in vaes else (vaes[0] if vaes else None)
    if not clip:
        raise RuntimeError("服务端没有可用的文本编码器")
    if not vae:
        raise RuntimeError("服务端没有可用的 VAE")
    return {"unet": unet, "clip": clip, "vae": vae, "family": "zimage"}


def build_workflow(prompt, negative, width, height, steps, cfg, seed, models):
    """Build an API prompt for ERNIE-Image or Z-Image families."""
    unet, clip, vae = models["unet"], models["clip"], models["vae"]

    if models["family"] == "ernie":
        # Matches user/default/workflows/ERNIE-Image-Turbo-GGUF.json
        return {
            "1": {"class_type": "UnetLoaderGGUF", "inputs": {"unet_name": unet}},
            "2": {"class_type": "CLIPLoader",
                  "inputs": {"clip_name": clip, "type": "flux2", "device": "default"}},
            "3": {"class_type": "VAELoader", "inputs": {"vae_name": vae}},
            "4": {"class_type": "CLIPTextEncode",
                  "inputs": {"clip": ["2", 0], "text": prompt}},
            "5": {"class_type": "EmptyFlux2LatentImage",
                  "inputs": {"width": width, "height": height, "batch_size": 1}},
            "6": {"class_type": "KSampler",
                  "inputs": {
                      "model": ["1", 0], "positive": ["4", 0], "negative": ["4", 0],
                      "latent_image": ["5", 0], "seed": seed,
                      "steps": steps, "cfg": cfg,
                      "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0,
                  }},
            "7": {"class_type": "VAEDecode",
                  "inputs": {"samples": ["6", 0], "vae": ["3", 0]}},
            "8": {"class_type": "SaveImage",
                  "inputs": {"images": ["7", 0], "filename_prefix": "openlawyer"}},
        }

    # Official Z-Image graph: CLIPLoader(lumina2), AuraFlow shift 3, zeroed
    # negative (cfg=1 ignores it), euler/simple, 8 steps.
    return {
        "1": {"class_type": "UnetLoaderGGUF", "inputs": {"unet_name": unet}},
        "2": {"class_type": "CLIPLoader",
              "inputs": {"clip_name": clip, "type": "lumina2", "device": "default"}},
        "3": {"class_type": "VAELoader", "inputs": {"vae_name": vae}},
        "4": {"class_type": "ModelSamplingAuraFlow",
              "inputs": {"model": ["1", 0], "shift": 3.0}},
        "5": {"class_type": "CLIPTextEncode",
              "inputs": {"clip": ["2", 0], "text": prompt}},
        "6": {"class_type": "ConditioningZeroOut",
              "inputs": {"conditioning": ["5", 0]}},
        "7": {"class_type": "EmptySD3LatentImage",
              "inputs": {"width": width, "height": height, "batch_size": 1}},
        "8": {"class_type": "KSampler",
              "inputs": {
                  "model": ["4", 0], "positive": ["5", 0], "negative": ["6", 0],
                  "latent_image": ["7", 0], "seed": seed,
                  "steps": steps, "cfg": cfg,
                  "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0,
              }},
        "9": {"class_type": "VAEDecode",
              "inputs": {"samples": ["8", 0], "vae": ["3", 0]}},
        "10": {"class_type": "SaveImage",
               "inputs": {"images": ["9", 0], "filename_prefix": "openlawyer"}},
    }


def generate(prompt, negative="", width=1024, height=1024, steps=8, cfg=1.0,
             seed=None, out=None, timeout=600, base=None, models=None):
    base = base or endpoint()
    info = models or probe(base)
    if not info.get("reachable"):
        raise RuntimeError(f"连接失败：{info.get('error')}")
    models = pick_models(
        info,
        os.environ.get("OPENLAWYER_IMAGE_UNET") or None,
        os.environ.get("OPENLAWYER_IMAGE_CLIP") or None,
        os.environ.get("OPENLAWYER_IMAGE_VAE") or None,
    )
    models["clip_types"] = info.get("clip_types") or []
    if models["family"] == "ernie" and steps > 8:
        steps = 4
    seed = int(time.time() * 1000) % 2**32 if seed is None else int(seed)
    workflow = build_workflow(prompt, negative, width, height, steps, cfg, seed, models)
    try:
        res = _post(base, "/api/prompt", {"prompt": workflow, "client_id": "openlawyer"})
    except urllib.error.HTTPError as exc:
        if exc.code in (404, 405):
            res = _post(base, "/prompt", {"prompt": workflow, "client_id": "openlawyer"})
        else:
            raise
    prompt_id = res.get("prompt_id")
    if not prompt_id:
        raise RuntimeError(f"提交失败：{res}")
    started = time.time()
    while time.time() - started < timeout:
        hist = _get(base, f"/history/{prompt_id}", timeout=30)
        entry = hist.get(prompt_id)
        if entry:
            status = entry.get("status", {})
            if status.get("status_str") == "error":
                raise RuntimeError(f"生成失败：{status.get('messages')}")
            for node in entry.get("outputs", {}).values():
                for img in node.get("images", []):
                    query = urllib.parse.urlencode({
                        "filename": img["filename"],
                        "subfolder": img.get("subfolder", ""),
                        "type": img.get("type", "output"),
                    })
                    with urllib.request.urlopen(f"{base}/view?{query}", timeout=120) as r:
                        data = r.read()
                    if out:
                        os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
                        with open(out, "wb") as f:
                            f.write(data)
                    return out, data
        time.sleep(1.2)
    raise TimeoutError(f"等待超时（{timeout}s, prompt_id={prompt_id}）")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--prompt", default="")
    ap.add_argument("--negative", default="")
    ap.add_argument("--width", type=int, default=1024)
    ap.add_argument("--height", type=int, default=1024)
    ap.add_argument("--steps", type=int, default=8)
    ap.add_argument("--cfg", type=float, default=1.0)
    ap.add_argument("--seed", type=int, default=None)
    ap.add_argument("--out", default="")
    ap.add_argument("--timeout", type=int, default=600)
    ap.add_argument("--endpoint", default="")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()

    if args.endpoint:
        os.environ["OPENLAWYER_IMAGE_ENDPOINT"] = args.endpoint

    if args.check:
        info = probe()
        print(json.dumps(info, ensure_ascii=False, indent=2))
        ready = bool(info.get("unet_on_disk")) if "unet_on_disk" in info else bool(info.get("unet"))
        sys.exit(0 if (info.get("reachable") and ready) else 1)

    if not args.prompt:
        print("missing --prompt", file=sys.stderr)
        sys.exit(2)

    started = time.time()
    path, _ = generate(args.prompt, args.negative, args.width, args.height,
                       args.steps, args.cfg, args.seed, args.out or None,
                       args.timeout)
    print(json.dumps({"ok": True, "path": path,
                      "seconds": round(time.time() - started, 1)}, ensure_ascii=False))


if __name__ == "__main__":
    main()
