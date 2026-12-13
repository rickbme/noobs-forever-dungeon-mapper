"""Queue Flux-dev (all-in-one fp8 checkpoint) text-to-image jobs on the local ComfyUI and download the results.
usage: python comfy_gen.py <out dir> <seed> [<seed> ...]   (prompt read from prompt.txt beside this script)"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request

URL = "http://127.0.0.1:8188"
HERE = os.path.dirname(os.path.abspath(__file__))


def post(path, data):
    req = urllib.request.Request(URL + path, json.dumps(data).encode(), {"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req).read())


def workflow(prompt, seed, size=1024, steps=28):
    return {
        "1": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": "flux1-dev-fp8.safetensors"}},
        "2": {"class_type": "CLIPTextEncode", "inputs": {"text": prompt, "clip": ["1", 1]}},
        "3": {"class_type": "FluxGuidance", "inputs": {"conditioning": ["2", 0], "guidance": 3.5}},
        "4": {"class_type": "CLIPTextEncode", "inputs": {"text": "", "clip": ["1", 1]}},
        "5": {"class_type": "EmptySD3LatentImage", "inputs": {"width": size, "height": size, "batch_size": 1}},
        "6": {"class_type": "KSampler", "inputs": {"model": ["1", 0], "positive": ["3", 0], "negative": ["4", 0],
              "latent_image": ["5", 0], "seed": seed, "steps": steps, "cfg": 1.0, "sampler_name": "euler",
              "scheduler": "simple", "denoise": 1.0}},
        "7": {"class_type": "VAEDecode", "inputs": {"samples": ["6", 0], "vae": ["1", 2]}},
        "8": {"class_type": "SaveImage", "inputs": {"images": ["7", 0], "filename_prefix": "nfdm_logo"}},
    }


def main():
    out, seeds = sys.argv[1], [int(s) for s in sys.argv[2:]]
    os.makedirs(out, exist_ok=True)
    prompt = open(os.path.join(HERE, "prompt.txt")).read().strip()
    ids = {post("/prompt", {"prompt": workflow(prompt, s)})["prompt_id"]: s for s in seeds}
    while ids:
        time.sleep(3)
        for pid in list(ids):
            h = json.loads(urllib.request.urlopen(URL + "/history/" + pid).read())
            if pid not in h:
                continue
            for node in h[pid]["outputs"].values():
                for im in node.get("images", []):
                    q = urllib.parse.urlencode({"filename": im["filename"], "subfolder": im["subfolder"], "type": im["type"]})
                    data = urllib.request.urlopen(URL + "/view?" + q).read()
                    open(os.path.join(out, "seed%d.png" % ids[pid]), "wb").write(data)
            print("done seed", ids.pop(pid), flush=True)


main()
